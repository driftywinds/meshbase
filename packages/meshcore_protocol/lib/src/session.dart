import 'dart:async';
import 'dart:typed_data';

import 'frame.dart';
import 'transport.dart';

/// The radio did not answer a command within the protocol's response window.
///
/// The upstream companion protocol asks clients to allow about five seconds per
/// response and to move on when it expires
/// (`docs/companion_protocol.md` "Command-Response Matching").
final class MeshcoreTimeoutException implements Exception {
  const MeshcoreTimeoutException(this.command, this.timeout);

  /// The command opcode that went unanswered.
  final int command;
  final Duration timeout;

  @override
  String toString() =>
      'MeshcoreTimeoutException: no response to command 0x'
      '${command.toRadixString(16)} within ${timeout.inMilliseconds} ms';
}

/// One conversation with one companion radio.
///
/// The radio answers a command with a response frame and may also push frames
/// at any time — an acknowledgement arrives as a push while the app is busy
/// elsewhere. Pushes are therefore routed to [pushes] and never mistaken for a
/// reply; a request resolves with the next *response* frame.
///
/// Commands are queued and sent **one at a time**: the protocol document
/// ("Command Queue Management") requires it, and the firmware keeps only one
/// pending slot per request type and emits contact iterator frames between
/// commands. Each command waits at most [responseTimeout] for its response.
/// A timeout fails the caller and the queue moves on. The protocol has no
/// request ids, so a late response cannot be told apart from the next command's
/// reply; callers must surface the timeout (and the owner should treat the link
/// as unhealthy) rather than silently retrying the same command.
final class MeshcoreSession {
  MeshcoreSession(
    this.transport, {
    this.responseTimeout = const Duration(seconds: 5),
  }) {
    _subscription = transport.inbound.listen(
      _onBytes,
      onDone: _onTransportDone,
      onError: _errors.add,
    );
  }

  /// The link this session drives.
  final MeshcoreTransport transport;

  /// How long one command may wait for its response. Confirmed by
  /// `docs/companion_protocol.md` ("Command-Response Matching"): typically
  /// 5 seconds.
  final Duration responseTimeout;

  final _buffered = <Frame>[];
  final _waiting = <Completer<Frame>>[];
  final _pushes = StreamController<Frame>.broadcast();
  final _errors = StreamController<Object>.broadcast();
  final _done = Completer<void>();
  late final StreamSubscription<Uint8List> _subscription;
  final _queue = <Future<void> Function()>[];
  bool _active = false;
  bool _running = false;
  bool _closed = false;
  bool _transportGone = false;

  /// Unsolicited frames: acknowledgements, inbound messages, adverts.
  Stream<Frame> get pushes => _pushes.stream;

  /// Frames that arrived malformed. They never vanish silently.
  Stream<Object> get errors => _errors.stream;

  /// Completes when the transport goes away or [close] is called, so the
  /// owner of the link can report a dropped radio.
  Future<void> get done => _done.future;

  bool get isClosed => _closed;

  /// Runs [action] with exclusive use of the link: no other command is sent
  /// until it completes. Used for request/response sequences such as the
  /// contact iterator (`CONTACTS_START` … `END_OF_CONTACTS`), which must not
  /// be interleaved with another command.
  Future<T> runExclusive<T>(Future<T> Function() action) {
    if (_closed || _transportGone) {
      return Future<T>.error(StateError('cannot use a closed MeshcoreSession'));
    }
    final completer = Completer<T>();
    _queue.add(() async {
      if (_closed || _transportGone) {
        completer.completeError(
          StateError('cannot use a closed MeshcoreSession'),
        );
        return;
      }
      try {
        completer.complete(await action());
      } on Object catch (error, stackTrace) {
        completer.completeError(error, stackTrace);
      }
    });
    _pumpQueue();
    return completer.future;
  }

  void _pumpQueue() {
    if (_running || _queue.isEmpty) return;
    _running = true;
    _active = true;
    final task = _queue.removeAt(0);
    Future<void>.sync(task).whenComplete(() {
      _active = false;
      _running = false;
      _pumpQueue();
    });
  }

  /// Sends [frame] and resolves with the next response frame.
  ///
  /// Commands are serialised behind [runExclusive]; the call fails with
  /// [MeshcoreTimeoutException] when no response arrives within
  /// [responseTimeout]. Throws [StateError] when the session is closed, and
  /// rethrows whatever [MeshcoreTransport.send] throws.
  Future<Frame> request(Frame frame) =>
      runExclusive(() => requestWithinExclusive(frame));

  /// Like [request], but for use inside [runExclusive] — the caller already
  /// holds the link. Calling it outside an exclusive section is an error.
  Future<Frame> requestWithinExclusive(Frame frame) {
    if (!_active) {
      throw StateError(
        'requestWithinExclusive() must run inside runExclusive()',
      );
    }
    return _sendRequest(frame);
  }

  Future<Frame> _sendRequest(Frame frame) async {
    if (_closed || _transportGone) {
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
    return _awaitResponse(completer, frame.type);
  }

  Future<Frame> _awaitResponse(Completer<Frame> completer, int command) {
    return completer.future.timeout(
      responseTimeout,
      onTimeout: () {
        _waiting.remove(completer);
        throw MeshcoreTimeoutException(command, responseTimeout);
      },
    );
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
  /// contact iterator (`CONTACTS_START`, `CONTACT`…, `END_OF_CONTACTS`) —
  /// inside [runExclusive]. It waits at most [responseTimeout].
  Future<Frame> nextResponse() {
    if (_closed) {
      throw StateError('cannot read from a closed MeshcoreSession');
    }
    final completer = _registerWaiter();
    return _awaitResponse(completer, -1);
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
    _failWaiters('session closed before a reply arrived');
    _buffered.clear();
    if (!_done.isCompleted) _done.complete();
    await _pushes.close();
    await _errors.close();
    await transport.close();
  }

  void _failWaiters(String message) {
    for (final waiter in _waiting) {
      if (!waiter.isCompleted) waiter.completeError(StateError(message));
    }
    _waiting.clear();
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

  void _onTransportDone() {
    _transportGone = true;
    _failWaiters('transport closed before a reply arrived');
    if (!_done.isCompleted) _done.complete();
  }
}
