import 'dart:async';
import 'dart:typed_data';

import 'frame.dart';
import 'transport.dart';

/// One conversation with one companion radio.
///
/// The radio answers a command with a response frame and may also push frames
/// at any time — an acknowledgement arrives as a push while the app is busy
/// elsewhere. Pushes are therefore routed to [pushes] and never mistaken for a
/// reply; a request resolves with the next *response* frame.
///
/// **Provisional.** Firmware source names the response range (0x00–0x1D) and the
/// push range (0x80–0x90), but whether more than one command may be outstanding
/// at a time has not been confirmed against hardware. This session assumes one
/// at a time and serialises callers behind [request]; ticket #8 resolves that
/// question and, if the assumption is wrong, this class changes rather than the
/// callers.
final class MeshcoreSession {
  MeshcoreSession(this.transport) {
    _subscription = transport.inbound.listen(
      _onBytes,
      onDone: _onClosed,
      onError: _errors.add,
    );
  }

  /// The link this session drives.
  final MeshcoreTransport transport;

  final _buffered = <Frame>[];
  final _waiting = <Completer<Frame>>[];
  final _pushes = StreamController<Frame>.broadcast();
  final _errors = StreamController<Object>.broadcast();
  late final StreamSubscription<Uint8List> _subscription;
  bool _closed = false;

  /// Unsolicited frames: acknowledgements, inbound messages, adverts.
  Stream<Frame> get pushes => _pushes.stream;

  /// Frames that arrived malformed. They never vanish silently.
  Stream<Object> get errors => _errors.stream;

  /// Sends [frame] and resolves with the next response frame.
  ///
  /// Throws [StateError] when the session is closed, and rethrows whatever
  /// [MeshcoreTransport.send] throws.
  Future<Frame> request(Frame frame) async {
    if (_closed) {
      throw StateError('cannot send on a closed MeshcoreSession');
    }
    final completer = _registerWaiter();
    try {
      await transport.send(frame.encode());
    } on Object catch (error, stackTrace) {
      _waiting.remove(completer);
      if (!completer.isCompleted) {
        completer.completeError(error, stackTrace);
      }
      rethrow;
    }
    return completer.future;
  }

  /// Sends [frame] without waiting for a response.
  ///
  /// For commands that answer with an asynchronous push only (the self
  /// telemetry request) or that never answer (reboot, factory reset).
  Future<void> sendOnly(Frame frame) async {
    if (_closed) {
      throw StateError('cannot send on a closed MeshcoreSession');
    }
    await transport.send(frame.encode());
  }

  /// Resolves with the next response frame without sending anything.
  ///
  /// Used for responses that arrive as a sequence after one command — the
  /// contact iterator (`CONTACTS_START`, `CONTACT`…, `END_OF_CONTACTS`).
  Future<Frame> nextResponse() {
    if (_closed) {
      throw StateError('cannot read from a closed MeshcoreSession');
    }
    return _registerWaiter().future;
  }

  Completer<Frame> _registerWaiter() {
    final completer = Completer<Frame>();
    if (_buffered.isNotEmpty) {
      completer.complete(_buffered.removeAt(0));
    } else {
      _waiting.add(completer);
    }
    return completer;
  }

  /// Closes the session and the transport beneath it.
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    await _subscription.cancel();
    for (final waiter in _waiting) {
      if (!waiter.isCompleted) {
        waiter.completeError(
          StateError('session closed before a reply arrived'),
        );
      }
    }
    _waiting.clear();
    _buffered.clear();
    await _pushes.close();
    await _errors.close();
    await transport.close();
  }

  void _onBytes(Uint8List bytes) {
    final Frame frame;
    try {
      frame = Frame.decode(bytes);
    } on FormatException catch (error) {
      _errors.add(error);
      return;
    }

    if (FrameKind.isPush(frame.type)) {
      _pushes.add(frame);
      return;
    }

    if (_waiting.isNotEmpty) {
      _waiting.removeAt(0).complete(frame);
    } else {
      _buffered.add(frame);
    }
  }

  void _onClosed() {
    if (_closed) return;
    for (final waiter in _waiting) {
      if (!waiter.isCompleted) {
        waiter.completeError(
          StateError('transport closed before a reply arrived'),
        );
      }
    }
    _waiting.clear();
  }
}
