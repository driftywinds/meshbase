import 'dart:async';
import 'dart:typed_data';

import 'frame.dart';
import 'packets.dart';
import 'response_match.dart';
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

/// A response frame that did not belong to the command currently waiting.
///
/// The host protocol has no request ids. A late reply to an earlier command
/// can therefore arrive while the next command is waiting; such a frame is
/// reported here and discarded instead of being handed to the wrong caller.
final class MeshcoreUnexpectedResponse implements Exception {
  const MeshcoreUnexpectedResponse({
    required this.command,
    required this.frameType,
  });

  /// The command that was waiting, or -1 for an unsolicited frame found
  /// between commands.
  final int command;

  /// The unexpected response type that was discarded.
  final int frameType;

  @override
  String toString() =>
      'MeshcoreUnexpectedResponse: discarded 0x${frameType.toRadixString(16)}'
      '${command < 0 ? ' between commands' : ' while waiting for command 0x${command.toRadixString(16)}'}';
}

/// A notification that could not be decoded as a frame.
///
/// Carries only the frame's type byte (null for an empty notification) and
/// its byte count, never the payload. Reported on `MeshcoreSession.errors`.
final class MalformedFrameException extends FormatException {
  const MalformedFrameException({required this.type, required this.length});

  /// The leading type byte, or null when the notification had no bytes.
  final int? type;

  /// Length of the notification in bytes.
  final int length;

  @override
  String get message =>
      'dropped malformed frame: type '
      '${type == null ? '(none)' : '0x${type!.toRadixString(16)}'}, '
      '$length bytes';

  @override
  String toString() => 'MalformedFrameException: $message';
}

final class _Waiter {
  _Waiter({required this.command, required this.expected});

  final int command;
  final Set<int>? expected;
  final Completer<Frame> completer = Completer<Frame>();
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
      (Uint8List bytes) => _onBytes(bytes),
      onDone: _onTransportDone,
      onError: (Object error, StackTrace stack) {
        // A transport may report an error with only a message and no frame
        // bytes at all; drop it without inventing a type or length.
        _errors.add(error);
      },
    );
  }

  /// The link this session drives.
  final MeshcoreTransport transport;

  /// How long one command may wait for its response. Confirmed by
  /// `docs/companion_protocol.md` ("Command-Response Matching"): typically
  /// 5 seconds.
  final Duration responseTimeout;

  final _buffered = <Frame>[];
  final _waiting = <_Waiter>[];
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
    // Frames left over from a previous command cannot be a reply to the
    // command that is about to run. Keeping them would shift every later
    // response by one command and turn the mismatch into a cascade.
    if (_buffered.isNotEmpty) {
      for (final frame in _buffered) {
        _errors.add(
          MeshcoreUnexpectedResponse(command: -1, frameType: frame.type),
        );
      }
      _buffered.clear();
    }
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
  ///
  /// [beforeSend] can throw to cancel stale work after waiting for the
  /// exclusive slot, before a response waiter or transport write exists.
  Future<Frame> request(Frame frame, {void Function()? beforeSend}) =>
      runExclusive(() {
        beforeSend?.call();
        return requestWithinExclusive(frame);
      });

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

  DateTime? _lastReply;

  /// Phone time of the last completed request, including error replies.
  DateTime? get lastReply => _lastReply;

  Future<Frame> _sendRequest(Frame frame) async {
    if (_closed || _transportGone) {
      throw StateError('cannot send on a closed MeshcoreSession');
    }
    final waiter = _Waiter(
      command: frame.type,
      expected: expectedResponseTypes(frame.type),
    );
    _waiting.add(waiter);
    final response = _awaitResponse(waiter);
    try {
      // The response clock covers the write too: a transport whose send never
      // completes is a radio that never answered, not a request that may hang
      // forever. A send error still propagates unchanged.
      await transport.send(frame.encode());
    } on Object catch (error, stackTrace) {
      _waiting.remove(waiter);
      if (!waiter.completer.isCompleted) {
        waiter.completer.completeError(error, stackTrace);
      }
      // The response future may already have failed; nobody awaits it now.
      unawaited(response.then((_) {}, onError: (Object _) {}));
      rethrow;
    }
    final reply = await response;
    _lastReply = DateTime.now();
    return reply;
  }

  Future<Frame> _awaitResponse(_Waiter waiter) {
    return waiter.completer.future.timeout(
      responseTimeout,
      onTimeout: () {
        _waiting.remove(waiter);
        throw MeshcoreTimeoutException(waiter.command, responseTimeout);
      },
    );
  }

  /// Sends [frame] without waiting for a response.
  ///
  /// For commands that answer with an asynchronous push only (the self
  /// telemetry request) or that never answer (reboot, factory reset).
  Future<void> sendOnly(Frame frame) => runExclusive(() async {
    if (_closed || _transportGone) {
      throw StateError('cannot send on a closed MeshcoreSession');
    }
    await transport.send(frame.encode());
  });

  /// Resolves with the next response frame without sending anything.
  ///
  /// Used for responses that arrive as a sequence after one command — the
  /// contact iterator (`CONTACTS_START`, `CONTACT`…, `END_OF_CONTACTS`) —
  /// inside [runExclusive]. It waits at most [responseTimeout].
  Future<Frame> nextResponse() {
    if (_closed) {
      throw StateError('cannot read from a closed MeshcoreSession');
    }
    final waiter = _Waiter(command: -1, expected: null);
    if (_buffered.isNotEmpty) {
      waiter.completer.complete(_buffered.removeAt(0));
    } else {
      _waiting.add(waiter);
    }
    return _awaitResponse(waiter);
  }

  bool _accepts(_Waiter waiter, Frame frame) {
    if (frame.type == PacketCode.error) return true;
    final expected = waiter.expected;
    return expected == null || expected.contains(frame.type);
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
      if (!waiter.completer.isCompleted) {
        waiter.completer.completeError(StateError(message));
      }
    }
    _waiting.clear();
  }

  void _onBytes(Uint8List bytes) {
    final Frame frame;
    try {
      frame = Frame.decode(bytes);
    } on FormatException {
      // Only the malformed frame's type byte and byte count leave the
      // session; the payload is never decoded, logged or copied.
      _errors.add(
        MalformedFrameException(
          type: bytes.isEmpty ? null : bytes.first,
          length: bytes.length,
        ),
      );
      return;
    }

    if (FrameKind.isPush(frame.type)) {
      _pushes.add(frame);
      return;
    }

    if (_waiting.isNotEmpty) {
      final waiter = _waiting.first;
      if (!_accepts(waiter, frame)) {
        _errors.add(
          MeshcoreUnexpectedResponse(
            command: waiter.command,
            frameType: frame.type,
          ),
        );
        return;
      }
      _waiting.removeAt(0).completer.complete(frame);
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
