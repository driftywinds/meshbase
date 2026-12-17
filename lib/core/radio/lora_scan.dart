import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:meshcore_protocol/meshcore_protocol.dart';

import '../error_text.dart';

/// How long one on-demand LoRa nearby-scan session listens for answers.
///
/// This is the product window fixed by issue #120 (12 seconds), not a firmware
/// constant: the firmware has no completion push for discovery, and each
/// responder sends its `DISCOVER_RESP` as a separate
/// `PUSH_CODE_CONTROL_DATA` (`examples/simple_repeater/MyMesh.cpp:940-953`).
const Duration loraScanSessionDuration = Duration(seconds: 12);

enum LoraScanPhase { idle, scanning, finished, cancelled, failed }

/// One live answer from the current scan session.
///
/// The local SNR/RSSI/path come from the `PUSH_CODE_CONTROL_DATA` header of
/// the reply push (`examples/companion_radio/MyMesh.cpp:797-817`): the
/// companion radio's reception of the reply. [remoteSnr] comes from byte 1 of
/// the `DISCOVER_RESP` payload: the responder's reported SNR of the request
/// (`examples/simple_repeater/MyMesh.cpp:940-953`). The official UI makes the
/// same split (`src/helpers/ui/companion-new/UITask.cpp:288-303`).
@immutable
final class LoraScanAnswer {
  const LoraScanAnswer({
    required this.reply,
    required this.localSnr,
    required this.rssi,
    required this.pathLength,
    required this.heardAt,
  });

  final DiscoveryReply reply;

  /// SNR at which this radio heard the reply, in dB.
  final double localSnr;

  /// RSSI at which this radio heard the reply, in dBm.
  final int rssi;

  /// Raw encoded reply path length from the control-data push. The firmware
  /// only delivers direct zero-hop control packets here
  /// (`src/Mesh.cpp:70-76`), so this is 0 for a live answer.
  final int pathLength;

  final DateTime heardAt;

  int get nodeType => reply.nodeType;
  double get remoteSnr => reply.remoteSnr;
  bool get hasFullKey => reply.hasFullKey;
  bool get isPrefixOnly => reply.isPrefixOnly;
  Uint8List get pubkey => reply.pubkey;

  String get keyHex => _hex(pubkey);

  /// The 8-byte prefix MeshCore uses to identify a node
  /// (`examples/simple_repeater/MyMesh.cpp:975-978`). Both an 8-byte
  /// prefix reply and a full 32-byte reply map to the same identity, so this
  /// is the dedupe and self-exclusion key.
  String get identityHex =>
      _hex(pubkey.length > 8 ? pubkey.sublist(0, 8) : pubkey);

  /// Six bytes for display, matching [ContactView.publicKeyPrefix].
  String get publicKeyPrefix =>
      _hex(pubkey.length > 6 ? pubkey.sublist(0, 6) : pubkey);
}

/// The state and one-session lifecycle of a LoRa nearby scan.
///
/// It listens only for `DISCOVER_RESP` payloads whose tag equals the current
/// session's tag (`docs/payloads.md` "DISCOVER_RESP"; the official UI checks
/// the same field at `src/helpers/ui/companion-new/UITask.cpp:288-290`). It
/// never retries: one user-initiated [start] sends one request, and the
/// timeout only closes the receiving window.
class LoraScanSession extends ChangeNotifier {
  LoraScanSession({
    required this.request,
    Random? random,
    this.duration = loraScanSessionDuration,
    DateTime Function()? now,
  }) : _random = random ?? Random.secure(),
       _now = now ?? DateTime.now;

  /// Sends the discovery frame for one freshly generated [tag].
  final Future<void> Function(int tag) request;
  final Random _random;
  final Duration duration;
  final DateTime Function() _now;

  LoraScanPhase _phase = LoraScanPhase.idle;
  int? _tag;
  final List<LoraScanAnswer> _answers = <LoraScanAnswer>[];
  DateTime? _startedAt;
  DateTime? _endedAt;
  String? _error;
  Timer? _timer;
  int _run = 0;
  bool _disposed = false;

  LoraScanPhase get phase => _phase;

  bool get isScanning => _phase == LoraScanPhase.scanning;

  /// The tag of the current or last session; null before the first scan.
  int? get tag => _tag;

  /// Answers for the current or last session, in arrival order.
  List<LoraScanAnswer> get answers =>
      List<LoraScanAnswer>.unmodifiable(_answers);

  DateTime? get startedAt => _startedAt;

  DateTime? get endedAt => _endedAt;

  /// A sentence for the failed state; null otherwise.
  String? get error => _error;

  int get durationSeconds => duration.inSeconds;

  /// Starts one session. Returns false without sending when a session is
  /// already in flight; callers cannot stack requests or create retry traffic.
  Future<bool> start() async {
    if (_phase == LoraScanPhase.scanning) return false;
    _timer?.cancel();
    final tag = _random.nextInt(0x100000000);
    final run = ++_run;
    _phase = LoraScanPhase.scanning;
    _tag = tag;
    _answers.clear();
    _startedAt = _now();
    _endedAt = null;
    _error = null;
    _notify();
    _timer = Timer(duration, () {
      if (_disposed || run != _run || _phase != LoraScanPhase.scanning) {
        return;
      }
      _timer = null;
      _phase = LoraScanPhase.finished;
      _endedAt = _now();
      _notify();
    });
    try {
      await request(tag);
    } on Object catch (error) {
      if (_disposed || run != _run || _phase != LoraScanPhase.scanning) {
        return false;
      }
      _timer?.cancel();
      _timer = null;
      _phase = LoraScanPhase.failed;
      _endedAt = _now();
      _error = describeError(error);
      _notify();
      return false;
    }
    return !_disposed && run == _run && _phase == LoraScanPhase.scanning;
  }

  /// Ends the listening window now, keeping answers already received. A later
  /// reply is ignored even if it carries the old tag.
  void cancel() {
    if (_phase != LoraScanPhase.scanning) return;
    _run++;
    _timer?.cancel();
    _timer = null;
    _phase = LoraScanPhase.cancelled;
    _endedAt = _now();
    _notify();
  }

  /// Stops an in-flight scan because the radio link went away.
  void abort(String message) {
    if (_phase != LoraScanPhase.scanning) return;
    _run++;
    _timer?.cancel();
    _timer = null;
    _phase = LoraScanPhase.failed;
    _endedAt = _now();
    _error = message;
    _notify();
  }

  /// Clears a previous result (used when a different radio link is attached).
  void reset() {
    _run++;
    _timer?.cancel();
    _timer = null;
    _phase = LoraScanPhase.idle;
    _tag = null;
    _answers.clear();
    _startedAt = null;
    _endedAt = null;
    _error = null;
    _notify();
  }

  /// Consumes one `PUSH_CODE_CONTROL_DATA` frame. Non-discovery payloads,
  /// replies for another tag, this radio's own node and duplicate identities
  /// are ignored. [selfPublicKey] is the companion radio's full public key.
  void handleControlData(ControlDataPush push, {List<int>? selfPublicKey}) {
    if (_phase != LoraScanPhase.scanning) return;
    final reply = tryParseDiscoveryReplyData(push.data);
    if (reply == null || reply.tag != _tag) return;
    if (_isSelf(reply.pubkey, selfPublicKey)) return;
    final identity = _hex(
      reply.pubkey.length > 8 ? reply.pubkey.sublist(0, 8) : reply.pubkey,
    );
    for (final answer in _answers) {
      if (answer.identityHex == identity) return;
    }
    _answers.add(
      LoraScanAnswer(
        reply: reply,
        localSnr: push.snr,
        rssi: push.rssi,
        pathLength: push.pathLength,
        heardAt: _now(),
      ),
    );
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _run++;
    _timer?.cancel();
    _timer = null;
    super.dispose();
  }
}

bool _isSelf(List<int> pubkey, List<int>? selfPublicKey) {
  if (selfPublicKey == null || selfPublicKey.isEmpty || pubkey.isEmpty) {
    return false;
  }
  final length = min(pubkey.length, selfPublicKey.length);
  for (var i = 0; i < length; i++) {
    if (pubkey[i] != selfPublicKey[i]) return false;
  }
  return true;
}

String _hex(List<int> bytes) {
  final buffer = StringBuffer();
  for (final byte in bytes) {
    buffer.write(byte.toRadixString(16).padLeft(2, '0'));
  }
  return buffer.toString();
}
