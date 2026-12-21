import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:meshcore_protocol/meshcore_protocol.dart';

import '../strings.dart';

/// companion-v1.19.0 examples/companion_radio/main.cpp, TCP_PORT override.
const defaultCompanionPort = 5000;

Future<FramedTransport> connectTcp(String host, int port) async {
  if (host.trim().isEmpty || port < 1 || port > 65535) {
    throw ArgumentError(strings.framedTransportEnterAHostAndAValid);
  }
  // Bound the initial dial by the same app policy as session requests.
  final socket = await Socket.connect(
    host.trim(),
    port,
    timeout: const Duration(seconds: 5),
  );
  return FramedTransport(
    socket,
    (bytes) async {
      socket.add(bytes);
      await socket.flush();
    },
    () async => socket.destroy(),
    'TCP',
  );
}

/// Stream protocol from companion-v1.19.0 src/helpers/ArduinoSerialInterface.cpp
/// and src/helpers/wifi/SerialWifiInterface.cpp. Chunks are arbitrary, including
/// partial headers and multiple frames. Memory is bounded by maxFrameSize.
final class FramedTransport implements MeshcoreTransport {
  FramedTransport(
    Stream<Uint8List> source,
    this._write,
    this._release,
    this.description, {
    this.usb = false,
  }) {
    _subscription = source.listen(
      _read,
      onDone: () => unawaited(close()),
      onError: (Object e, StackTrace st) {
        if (!_closed) _inbound.addError(e, st);
        unawaited(close());
      },
    );
  }

  final Future<void> Function(Uint8List) _write;
  final Future<void> Function() _release;
  final _inbound = StreamController<Uint8List>();
  late final StreamSubscription<Uint8List> _subscription;
  bool _closed = false;
  final _buffer = Uint8List(maxFrameSize + 3);
  int _used = 0;
  int _size = 0;

  @override
  final String description;
  final bool usb;
  @override
  Stream<Uint8List> get inbound => _inbound.stream;

  void _read(Uint8List chunk) {
    if (_closed) return;
    for (final byte in chunk) {
      if (_used == 0 && byte != 0x3e) continue;
      _buffer[_used++] = byte;
      if (_used == 3) {
        _size = _buffer[1] | (_buffer[2] << 8);
        if (_size == 0 || _size > maxFrameSize) {
          _inbound.addError(
            const FormatException('Invalid companion frame length'),
          );
          unawaited(close());
          return;
        }
      }
      if (_used >= 3 && _used == 3 + _size) {
        _inbound.add(_buffer.sublist(3, _used));
        _used = 0;
      }
    }
  }

  @override
  Future<void> send(Uint8List frame) async {
    if (_closed) throw StateError('Companion transport closed');
    if (frame.isEmpty || frame.length > maxFrameSize)
      throw ArgumentError('Invalid frame size');
    final packet = Uint8List.fromList([
      0x3c,
      frame.length & 255,
      frame.length >> 8,
      ...frame,
    ]);
    try {
      // Same write window as BLE, matching MeshcoreSession.responseTimeout.
      await _write(packet).timeout(const Duration(seconds: 5));
    } on Object {
      await close();
      rethrow;
    }
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    unawaited(_inbound.close());
    try {
      await _subscription.cancel();
    } on Object {
      // The OS may already have removed this link.
    }
    try {
      await _release();
    } on Object {
      // The device may have disappeared before native cleanup.
    }
  }
}
