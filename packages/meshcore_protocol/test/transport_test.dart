import 'dart:async';
import 'dart:typed_data';

import 'package:meshcore_protocol/meshcore_protocol.dart';
import 'package:meshcore_protocol/testing.dart';
import 'package:test/test.dart';

void main() {
  group('FakeTransport', () {
    test('records every frame the app writes, in order', () async {
      final transport = FakeTransport();
      await transport.send(Uint8List.fromList(<int>[0x16, 0x03]));
      await transport.send(Uint8List.fromList(<int>[0x04]));

      expect(transport.sent, <List<int>>[
        <int>[0x16, 0x03],
        <int>[0x04],
      ]);
      expect(transport.lastSent, <int>[0x04]);
    });

    test('hands an emitted frame back through inbound', () async {
      final transport = FakeTransport();
      final received = <List<int>>[];
      final subscription = transport.inbound.listen(received.add);

      transport.emit(<int>[0x00, 0x01, 0x02]);
      await Future<void>.delayed(Duration.zero);

      expect(received, <List<int>>[
        <int>[0x00, 0x01, 0x02],
      ]);
      await subscription.cancel();
      await transport.close();
    });

    test('refuses to emit once closed', () async {
      final transport = FakeTransport();
      await transport.close();
      expect(() => transport.emit(<int>[0x00]), throwsStateError);
    });

    test('is safe to close twice', () async {
      final transport = FakeTransport();
      await transport.close();
      await transport.close();
    });
  });

  group('FrameKind', () {
    test('recognises the firmware response and push ranges', () {
      // Source: examples/companion_radio/MyMesh.cpp, RESP_CODE_* 0x00-0x1D
      // and PUSH_CODE_* 0x80-0x90.
      expect(FrameKind.isResponse(0x00), isTrue);
      expect(FrameKind.isResponse(0x1D), isTrue);
      expect(FrameKind.isPush(0x80), isTrue);
      expect(FrameKind.isPush(0x90), isTrue);
      expect(FrameKind.isPush(0x91), isTrue);
      expect(FrameKind.isPush(0xFF), isTrue);
      expect(FrameKind.isPush(0x00), isFalse);
      expect(FrameKind.isResponse(0x90), isFalse);
    });
  });
}
