import 'dart:async';

import 'package:meshcore_protocol/meshcore_protocol.dart';
import 'package:meshcore_protocol/testing.dart';
import 'package:test/test.dart';

void main() {
  group('MeshcoreSession', () {
    test('writes the request and resolves with the reply', () async {
      final transport = FakeTransport();
      final session = MeshcoreSession(transport);

      final pending = session.request(Frame(Command.deviceQuery, <int>[3]));
      transport.emit(<int>[0x00, 0x13]);
      final reply = await pending;

      expect(transport.sent.single, <int>[0x16, 0x03]);
      expect(reply, Frame(0x00, <int>[0x13]));
      await session.close();
    });

    test(
      'routes a push to pushes and keeps waiting for the response',
      () async {
        final transport = FakeTransport();
        final session = MeshcoreSession(transport);
        final push = session.pushes.first;

        final pending = session.request(
          Frame(Command.sendTextMessage, <int>[1]),
        );
        transport.emit(<int>[0x87]);
        transport.emit(<int>[0x00]);

        expect(await push, Frame(0x87));
        expect(await pending, Frame(0x00));
        await session.close();
      },
    );

    test('keeps a reply that arrived before anyone asked', () async {
      final transport = FakeTransport();
      final session = MeshcoreSession(transport);

      transport.emit(<int>[0x01, 0x09]);
      await Future<void>.delayed(Duration.zero);

      final reply = await session.request(Frame(Command.appStart, <int>[3]));
      expect(reply, Frame(0x01, <int>[0x09]));
      await session.close();
    });

    test(
      'reports a malformed frame on errors instead of swallowing it',
      () async {
        final transport = FakeTransport();
        final session = MeshcoreSession(transport);
        final error = session.errors.first;

        // 177 bytes: one over the host-frame limit.
        transport.emit(List<int>.filled(maxFrameSize + 1, 0));

        expect(await error, isA<FormatException>());
        await session.close();
      },
    );

    test('rejects a request after close', () async {
      final transport = FakeTransport();
      final session = MeshcoreSession(transport);
      await session.close();

      await expectLater(
        session.request(Frame(Command.appStart, <int>[3])),
        throwsStateError,
      );
    });

    test('fails a pending request when the transport goes away', () async {
      final transport = FakeTransport();
      final session = MeshcoreSession(transport);

      final pending = session.request(Frame(Command.appStart, <int>[3]));
      // Attach before closing: the completer errors as the stream ends, and an
      // error with no listener yet is an unhandled async error.
      final expectation = expectLater(pending, throwsStateError);
      await transport.close();
      await expectation;

      await session.close();
    });
  });
}
