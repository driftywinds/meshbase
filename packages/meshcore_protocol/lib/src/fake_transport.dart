import 'dart:async';
import 'dart:typed_data';

import 'frame.dart';
import 'transport.dart';

/// A transport that never touches hardware.
///
/// It records everything written to the radio and lets a test inject what the
/// radio would have sent, so the whole protocol suite runs on the Dart VM and in
/// CI with no Bluetooth, no radio and no emulator.
final class FakeTransport implements MeshcoreTransport {
  final _sent = <Uint8List>[];
  final _inbound = StreamController<Uint8List>.broadcast(sync: true);

  /// Everything written so far, in order, as immutable copies.
  List<Uint8List> get sent => List<Uint8List>.unmodifiable(_sent);

  /// The last frame written, or null when nothing has been sent.
  Uint8List? get lastSent => _sent.isEmpty ? null : _sent.last;

  @override
  Stream<Uint8List> get inbound => _inbound.stream;

  @override
  String get description => 'fake transport';

  /// Called synchronously after a frame is recorded, so a test can script
  /// the radio's answers: `transport.onSend = (frame) { ... }`.
  void Function(Uint8List frame)? onSend;

  @override
  Future<void> send(Uint8List frame) async {
    _sent.add(Uint8List.fromList(frame));
    onSend?.call(frame);
  }

  /// Injects one raw frame as if the radio had sent it.
  void emit(List<int> bytes) {
    if (_inbound.isClosed) {
      throw StateError('cannot emit on a closed FakeTransport');
    }
    _inbound.add(Uint8List.fromList(bytes));
  }

  /// Injects a frame in its already-encoded form.
  void emitFrame(Frame frame) => emit(frame.encode());

  @override
  Future<void> close() async {
    if (!_inbound.isClosed) {
      await _inbound.close();
    }
  }
}
