import 'dart:typed_data';

import 'package:meshcore_protocol/meshcore_protocol.dart';
import 'package:meshcore_protocol/testing.dart';
import 'package:test/test.dart';

List<int> le32(int value) => <int>[
  value & 0xFF,
  (value >> 8) & 0xFF,
  (value >> 16) & 0xFF,
  (value >> 24) & 0xFF,
];

List<int> padded(String text, int length) => <int>[
  ...text.codeUnits,
  ...List<int>.filled(length - text.codeUnits.length, 0),
];

List<int> selfInfoFrame() => <int>[
  0x05,
  1,
  20,
  22,
  ...List<int>.generate(32, (int i) => 0x10 + i),
  ...le32(0xFFFE7961),
  ...le32(0x00001E24),
  1,
  2,
  0x09,
  0,
  ...le32(867200),
  ...le32(62500),
  7,
  5,
  ...'drifty'.codeUnits,
];

List<int> deviceInfoFrame({
  required int maxContactsRaw,
  required int maxChannels,
}) => <int>[
  0x0D,
  14,
  maxContactsRaw,
  maxChannels,
  ...le32(123456),
  ...padded('3 Dec 2026', 12),
  ...padded('Heltec V3', 40),
  ...padded('v1.19.0', 20),
  0,
  1,
];

List<int> contactFrame() => <int>[
  0x03,
  ...List<int>.generate(32, (int i) => i + 1),
  1,
  0,
  0xFF,
  ...List<int>.filled(64, 0),
  ...padded('drifty', 32),
  ...le32(5),
  ...le32(0),
  ...le32(0),
  ...le32(5),
];

List<int> channelInfoFrame(int index, String name, List<int> secret) => <int>[
  0x12,
  index,
  ...padded(name, 32),
  ...secret,
];

List<int> channelMessageFrame(String text) => <int>[
  0x08,
  0,
  0,
  0,
  ...le32(1700000000),
  ...text.codeUnits,
];

void main() {
  group('MeshcoreClient', () {
    late FakeTransport transport;
    late MeshcoreSession session;
    late MeshcoreClient client;

    setUp(() {
      transport = FakeTransport();
      session = MeshcoreSession(transport);
      client = MeshcoreClient(session);
    });

    tearDown(() async {
      await session.close();
    });

    test(
      'handshake runs the documented sequence and parses every result',
      () async {
        var drained = false;
        transport.onSend = (Uint8List frame) {
          switch (frame[0]) {
            case Command.appStart:
              transport.emit(selfInfoFrame());
            case Command.deviceQuery:
              transport.emit(
                deviceInfoFrame(maxContactsRaw: 50, maxChannels: 2),
              );
            case Command.setDeviceTime:
              transport.emit(<int>[0x00]);
            case Command.getContacts:
              transport.emit(<int>[0x02, 1, 0, 0, 0]);
              transport.emit(contactFrame());
              transport.emit(<int>[0x04, 5, 0, 0, 0]);
            case Command.getChannel:
              final index = frame[1];
              if (index == 0) {
                transport.emit(
                  channelInfoFrame(0, 'Public', List<int>.filled(16, 0x11)),
                );
              } else {
                transport.emit(<int>[0x01, ErrorCode.notFound]);
              }
            case Command.syncNextMessage:
              if (!drained) {
                drained = true;
                transport.emit(channelMessageFrame('hello'));
              } else {
                transport.emit(<int>[0x0A]);
              }
            default:
              transport.emit(<int>[0x01, ErrorCode.unsupportedCommand]);
          }
        };

        final result = await client.handshake();

        expect(result.self.nodeName, 'drifty');
        expect(result.self.freqKhz, 867200);
        expect(result.device.maxContacts, 100);
        expect(result.device.maxChannels, 2);
        expect(result.contacts.single.name, 'drifty');
        expect(result.channels.single.name, 'Public');
        expect(result.messages.single, isA<ChannelMessage>());
        expect((result.messages.single as ChannelMessage).text, 'hello');

        // The exact order the protocol doc prescribes.
        expect(transport.sent.map((Uint8List f) => f[0]).toList(), <int>[
          Command.appStart,
          Command.deviceQuery,
          Command.setDeviceTime,
          Command.getContacts,
          Command.getChannel,
          Command.getChannel,
          Command.syncNextMessage,
          Command.syncNextMessage,
        ]);
        // A contact fetch without `since` is the one-byte frame.
        expect(transport.sent[3], <int>[Command.getContacts]);
      },
    );

    test(
      'handshake survives a radio clock that is already ahead of the phone',
      () async {
        transport.onSend = (Uint8List frame) {
          switch (frame[0]) {
            case Command.appStart:
              transport.emit(selfInfoFrame());
            case Command.deviceQuery:
              transport.emit(
                deviceInfoFrame(maxContactsRaw: 50, maxChannels: 0),
              );
            case Command.setDeviceTime:
              transport.emit(<int>[0x01, ErrorCode.illegalArgument]);
            case Command.getContacts:
              transport.emit(<int>[0x02, 1, 0, 0, 0]);
              transport.emit(<int>[0x04, 5, 0, 0, 0]);
            case Command.syncNextMessage:
              transport.emit(<int>[0x0A]);
            default:
              transport.emit(<int>[0x01, ErrorCode.unsupportedCommand]);
          }
        };

        final result = await client.handshake();

        expect(result.self.nodeName, 'drifty');
        expect(result.messages, isEmpty);
      },
    );

    test(
      'handshake can request contacts incrementally after self info',
      () async {
        transport.onSend = (Uint8List frame) {
          switch (frame[0]) {
            case Command.appStart:
              transport.emit(selfInfoFrame());
            case Command.deviceQuery:
              transport.emit(
                deviceInfoFrame(maxContactsRaw: 50, maxChannels: 0),
              );
            case Command.setDeviceTime:
              transport.emit(<int>[0x00]);
            case Command.getContacts:
              transport.emit(<int>[0x02, 1, 0, 0, 0]);
              transport.emit(<int>[0x04, 5, 0, 0, 0]);
            case Command.syncNextMessage:
              transport.emit(<int>[0x0A]);
            default:
              transport.emit(<int>[0x01, ErrorCode.unsupportedCommand]);
          }
        };

        await client.handshake(
          contactsSince: (SelfInfo self) =>
              self.nodeName == 'drifty' ? 5 : null,
        );

        final getContacts = transport.sent.firstWhere(
          (Uint8List frame) => frame[0] == Command.getContacts,
        );
        expect(getContacts.length, 5);
        expect(getContacts[1], 5);
      },
    );

    test('sendText builds the direct message and parses SENT', () async {
      transport.onSend = (Uint8List frame) {
        transport.emit(<int>[0x06, 0, ...le32(0xAABBCCDD), ...le32(5000)]);
      };

      final sent = await client.sendText(
        pubkeyPrefix: <int>[1, 2, 3, 4, 5, 6],
        text: 'hi',
        timestamp: 0x12345678,
      );

      expect(sent.expectedAck, 0xAABBCCDD);
      expect(sent.estimatedTimeoutMs, 5000);
      expect(transport.sent.single, <int>[
        0x02,
        0x00,
        0x00,
        0x78,
        0x56,
        0x34,
        0x12,
        1,
        2,
        3,
        4,
        5,
        6,
        ...'hi'.codeUnits,
      ]);
    });

    test('sendChannelText expects OK and needs no acknowledgement', () async {
      transport.onSend = (Uint8List frame) => transport.emit(<int>[0x00]);
      await client.sendChannelText(
        channelIndex: 1,
        text: 'Hello',
        timestamp: 1234567890,
      );
      expect(transport.sent.single, <int>[
        0x03,
        0x00,
        0x01,
        0xD2,
        0x02,
        0x96,
        0x49,
        ...'Hello'.codeUnits,
      ]);
    });

    test(
      'an error frame becomes a typed exception carrying the code',
      () async {
        transport.onSend = (Uint8List frame) =>
            transport.emit(<int>[0x01, ErrorCode.notFound]);

        await expectLater(
          client.sendSelfAdvert(),
          throwsA(
            isA<MeshcoreProtocolException>().having(
              (MeshcoreProtocolException e) => e.errorCode,
              'errorCode',
              ErrorCode.notFound,
            ),
          ),
        );
      },
    );

    test(
      'an unexpected frame type is discarded and reported, not accepted',
      () async {
        final localTransport = FakeTransport();
        final localSession = MeshcoreSession(
          localTransport,
          responseTimeout: const Duration(milliseconds: 20),
        );
        final localClient = MeshcoreClient(localSession);
        localTransport.onSend = (Uint8List frame) =>
            localTransport.emit(<int>[0x09, 1]);
        final reported = localSession.errors.first;

        await expectLater(
          localClient.deviceQuery(),
          throwsA(isA<MeshcoreTimeoutException>()),
        );
        expect(await reported, isA<MeshcoreUnexpectedResponse>());
        await localSession.close();
      },
    );

    test(
      'drainMessages stops at NO_MORE_MESSAGES and keeps the order',
      () async {
        var count = 0;
        transport.onSend = (Uint8List frame) {
          count++;
          if (count == 1) {
            transport.emit(channelMessageFrame('first'));
          } else if (count == 2) {
            transport.emit(<int>[
              0x07,
              0xA1, 0xA2, 0xA3, 0xA4, 0xA5, 0xA6, // prefix
              0, 0,
              ...le32(1700000001),
              ...'second'.codeUnits,
            ]);
          } else {
            transport.emit(<int>[0x0A]);
          }
        };

        final messages = await client.drainMessages();

        expect(messages.length, 2);
        expect((messages[0] as ChannelMessage).text, 'first');
        expect((messages[1] as ContactMessage).text, 'second');
      },
    );

    test('a malformed frame does not abort the rest of the drain', () async {
      var step = 0;
      transport.onSend = (Uint8List frame) {
        step++;
        switch (step) {
          case 1:
            // Too short for a channel message: parseReceivedMessage throws.
            transport.emit(<int>[0x08, 0]);
          case 2:
            // Invalid UTF-8 must decode with replacement characters.
            transport.emit(<int>[
              0x08,
              0,
              0,
              0,
              ...le32(1700000000),
              0xFF,
              0xFE,
            ]);
          default:
            transport.emit(<int>[0x0A]);
        }
      };

      final messages = await client.drainMessages();

      expect(messages, hasLength(1));
      expect((messages.single as ChannelMessage).text.isNotEmpty, isTrue);
    });
  });
}
