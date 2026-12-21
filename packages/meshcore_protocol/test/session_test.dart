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
      transport.emit(<int>[0x0D, 0x13]);
      final reply = await pending;
      expect(session.lastReply, isNotNull);

      expect(transport.sent.single, <int>[0x16, 0x03]);
      expect(reply, Frame(0x0D, <int>[0x13]));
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
        transport.emit(<int>[0x06]);

        expect(await push, Frame(0x87));
        expect(await pending, Frame(0x06));
        await session.close();
      },
    );

    test('discards a late reply to an earlier command while waiting', () async {
      final transport = FakeTransport();
      final session = MeshcoreSession(transport);

      final pending = session.request(Frame(Command.deviceQuery, <int>[3]));
      // A CONTACT frame left over from an earlier contact fetch.
      transport.emit(<int>[0x03, 0x01]);
      transport.emit(<int>[0x0D, 0x13]);

      expect(await pending, Frame(0x0D, <int>[0x13]));
      await session.close();
    });

    test('drops a reply that arrived before anyone asked', () async {
      final transport = FakeTransport();
      final session = MeshcoreSession(transport);

      transport.emit(<int>[0x01, 0x09]);
      await Future<void>.delayed(Duration.zero);

      transport.onSend = (List<int> frame) {
        transport.emit(<int>[0x05, 0x01]);
      };
      final reply = await session.request(Frame(Command.appStart, <int>[3]));
      expect(reply, Frame(0x05, <int>[0x01]));
      await session.close();
    });

    test('sendOnly waits for the command in flight to finish', () async {
      final transport = FakeTransport();
      final session = MeshcoreSession(transport);

      final pending = session.request(Frame(Command.getDeviceTime));
      final sendOnly = session.sendOnly(Frame(Command.reboot));
      await Future<void>.delayed(Duration.zero);
      expect(transport.sent, hasLength(1));

      transport.emit(<int>[0x09, 5, 0, 0, 0]);
      expect(await pending, Frame(0x09, <int>[5, 0, 0, 0]));
      await sendOnly;
      expect(transport.sent, hasLength(2));
      expect(transport.sent.last, <int>[Command.reboot]);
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

    test('a malformed notification reports only its type and length', () async {
      final transport = FakeTransport();
      final session = MeshcoreSession(transport);
      final error = session.errors.first;

      // A 177-byte notification: one over the host-frame limit (176 bytes
      // including the type byte).
      transport.emit(<int>[0x8B, ...List<int>.filled(176, 0x5A)]);

      final reported = await error;
      expect(reported, isA<MalformedFrameException>());
      final malformed = reported as MalformedFrameException;
      expect(malformed.type, 0x8B);
      expect(malformed.length, 177);
      expect(malformed.message, contains('0x8b'));
      expect(malformed.message, contains('177 bytes'));
      expect(malformed.message, isNot(contains('5a')));
      await session.close();
    });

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

    test('completes done when the transport goes away', () async {
      final transport = FakeTransport();
      final session = MeshcoreSession(transport);

      await transport.close();
      await session.done;

      await session.close();
    });

    test('sends concurrent commands one at a time', () async {
      final transport = FakeTransport();
      final session = MeshcoreSession(transport);

      final first = session.request(Frame(Command.appStart, <int>[3]));
      final second = session.request(Frame(Command.getDeviceTime));
      await Future<void>.delayed(Duration.zero);
      expect(transport.sent, hasLength(1));
      expect(transport.sent.single[0], Command.appStart);

      transport.emit(<int>[0x05, 0x01]);
      expect(await first, Frame(0x05, <int>[0x01]));

      await Future<void>.delayed(Duration.zero);
      expect(transport.sent, hasLength(2));
      expect(transport.sent.last[0], Command.getDeviceTime);
      transport.emit(<int>[0x09, 5, 0, 0, 0]);
      expect(await second, Frame(0x09, <int>[5, 0, 0, 0]));
      await session.close();
    });

    test('times out an unanswered command and moves on', () async {
      final transport = FakeTransport();
      final session = MeshcoreSession(
        transport,
        responseTimeout: const Duration(milliseconds: 20),
      );

      final unanswered = session.request(Frame(Command.appStart, <int>[3]));
      await expectLater(unanswered, throwsA(isA<MeshcoreTimeoutException>()));

      final next = session.request(Frame(Command.getDeviceTime));
      await Future<void>.delayed(Duration.zero);
      expect(transport.sent, hasLength(2));
      transport.emit(<int>[0x09, 7, 0, 0, 0]);
      expect(await next, Frame(0x09, <int>[7, 0, 0, 0]));
      await session.close();
    });

    test('the contact iterator holds the link until its end frame', () async {
      final transport = FakeTransport();
      final session = MeshcoreSession(transport);
      final client = MeshcoreClient(session);
      transport.onSend = (List<int> frame) {
        if (frame[0] == Command.getContacts) {
          transport.emit(<int>[0x02, 0, 0, 0, 0]);
        }
      };

      final contacts = client.getContacts();
      await Future<void>.delayed(Duration.zero);
      expect(transport.sent, hasLength(1));
      expect(transport.sent.single[0], Command.getContacts);

      final other = session.request(Frame(Command.getDeviceTime));
      await Future<void>.delayed(Duration.zero);
      expect(transport.sent, hasLength(1));

      transport.emit(<int>[0x04, 0, 0, 0, 0]);
      expect(await contacts, isEmpty);

      await Future<void>.delayed(Duration.zero);
      expect(transport.sent, hasLength(2));
      transport.emit(<int>[0x09, 1, 0, 0, 0]);
      expect(await other, Frame(0x09, <int>[1, 0, 0, 0]));
      await session.close();
    });

    test('requestWithinExclusive refuses to run outside the link lock', () {
      final session = MeshcoreSession(FakeTransport());
      expect(
        () => session.requestWithinExclusive(Frame(Command.appStart)),
        throwsStateError,
      );
    });
  });
}
