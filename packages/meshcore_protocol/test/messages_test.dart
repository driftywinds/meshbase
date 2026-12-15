import 'dart:typed_data';

import 'package:meshcore_protocol/meshcore_protocol.dart';
import 'package:test/test.dart';

/// Byte layouts here are copied from `docs/companion_protocol.md`
/// ("Message Handling", "Packet Types") in upstream at `companion-v1.19.0`.
void main() {
  group('PacketCode', () {
    test('matches the upstream table', () {
      expect(PacketCode.ok, 0x00);
      expect(PacketCode.error, 0x01);
      expect(PacketCode.contactMsgRecv, 0x07);
      expect(PacketCode.channelMsgRecv, 0x08);
      expect(PacketCode.noMoreMsgs, 0x0A);
      expect(PacketCode.deviceInfo, 0x0D);
      expect(PacketCode.contactMsgRecvV3, 0x10);
      expect(PacketCode.channelMsgRecvV3, 0x11);
      expect(PushCode.messagesWaiting, 0x83);
    });
  });

  group('contact messages', () {
    test('standard frame (0x07): prefix, path, type, timestamp, text', () {
      final frame = Frame(PacketCode.contactMsgRecv, <int>[
        0x01, 0x02, 0x03, 0x04, 0x05, 0x06, // public-key prefix
        0x02, // path length
        0x00, // text type
        0x78, 0x56, 0x34, 0x12, // 0x12345678 LE
        ...'hi'.codeUnits,
      ]);

      final message = parseReceivedMessage(frame) as ContactMessage;
      expect(message.pubkeyPrefix, Uint8List.fromList(<int>[1, 2, 3, 4, 5, 6]));
      expect(message.pathLength, 2);
      expect(message.textType, 0);
      expect(message.timestamp, 0x12345678);
      expect(message.text, 'hi');
      expect(message.senderPrefix, isNull);
      expect(message.snr, isNull);
    });

    test('V3 frame (0x10): SNR is a signed byte divided by four', () {
      final frame = Frame(PacketCode.contactMsgRecvV3, <int>[
        0x10, // 16 / 4 = 4.0
        0x00, 0x00, // reserved
        0x01, 0x02, 0x03, 0x04, 0x05, 0x06,
        0x01, // path length
        0x00, // text type
        0x01, 0x00, 0x00, 0x00,
        ...'v3'.codeUnits,
      ]);
      final message = parseReceivedMessage(frame) as ContactMessage;
      expect(message.snr, 4.0);
      expect(message.text, 'v3');
    });

    test('negative SNR is read as two\'s complement', () {
      final frame = Frame(PacketCode.contactMsgRecvV3, <int>[
        0xFC, // -4 / 4 = -1.0
        0x00, 0x00,
        0x01, 0x02, 0x03, 0x04, 0x05, 0x06,
        0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
      ]);
      final message = parseReceivedMessage(frame) as ContactMessage;
      expect(message.snr, -1.0);
      expect(message.text, '');
    });

    test('text type 2 carries the four-byte sender prefix', () {
      final frame = Frame(PacketCode.contactMsgRecv, <int>[
        0x01, 0x02, 0x03, 0x04, 0x05, 0x06,
        0x00, 0x02, // text type 2
        0x00, 0x00, 0x00, 0x00,
        0xAA, 0xBB, 0xCC, 0xDD, // sender prefix
        ...'signed'.codeUnits,
      ]);
      final message = parseReceivedMessage(frame) as ContactMessage;
      expect(
        message.senderPrefix,
        Uint8List.fromList(<int>[0xAA, 0xBB, 0xCC, 0xDD]),
      );
      expect(message.text, 'signed');
    });
  });

  group('channel messages', () {
    test('standard frame (0x08)', () {
      final frame = Frame(PacketCode.channelMsgRecv, <int>[
        0x01, // channel index
        0x02, // path length
        0x00, // text type
        0xD2, 0x02, 0x96, 0x49, // 1234567890 LE
        ...'Hello'.codeUnits,
      ]);
      final message = parseReceivedMessage(frame) as ChannelMessage;
      expect(message.channelIndex, 1);
      expect(message.pathLength, 2);
      expect(message.timestamp, 1234567890);
      expect(message.text, 'Hello');
      expect(message.snr, isNull);
    });

    test('V3 frame (0x11) carries SNR before the channel index', () {
      final frame = Frame(PacketCode.channelMsgRecvV3, <int>[
        0x08, // 2.0
        0x00, 0x00,
        0x00, // channel index
        0x01, 0x00,
        0x0A, 0x00, 0x00, 0x00,
        ...'ch'.codeUnits,
      ]);
      final message = parseReceivedMessage(frame) as ChannelMessage;
      expect(message.snr, 2.0);
      expect(message.channelIndex, 0);
      expect(message.text, 'ch');
    });
  });

  group('other packets', () {
    test('a non-message packet returns null', () {
      expect(parseReceivedMessage(Frame(PacketCode.ok)), isNull);
    });

    test('a truncated message throws FormatException', () {
      expect(
        () =>
            parseReceivedMessage(Frame(PacketCode.contactMsgRecv, <int>[1, 2])),
        throwsFormatException,
      );
    });

    test('device info for firmware v3+', () {
      final payload = <int>[
        14, // firmware version
        50, // max contacts raw -> 100
        8, // max channels
        0x40, 0xE2, 0x01, 0x00, // BLE PIN 123456 LE
        ..._padded('3 Dec 2026', 12),
        ..._padded('Heltec V3', 40),
        ..._padded('v1.19.0', 20),
        0x00, // client repeat
        0x01, // path hash mode
      ];
      final info = parseDeviceInfo(Frame(PacketCode.deviceInfo, payload));
      expect(info.firmwareVersion, 14);
      expect(info.maxContacts, 100);
      expect(info.maxChannels, 8);
      expect(info.blePin, 123456);
      expect(info.firmwareBuild, '3 Dec 2026');
      expect(info.model, 'Heltec V3');
      expect(info.version, 'v1.19.0');
      expect(info.clientRepeat, isFalse);
      expect(info.pathHashMode, 1);
    });

    test(
      'device info for firmware older than v3 has no layout beyond version',
      () {
        final info = parseDeviceInfo(Frame(PacketCode.deviceInfo, <int>[2]));
        expect(info.firmwareVersion, 2);
        expect(info.maxContacts, isNull);
        expect(info.maxChannels, isNull);
      },
    );

    test('a short v3 device info throws rather than guessing', () {
      expect(
        () => parseDeviceInfo(Frame(PacketCode.deviceInfo, <int>[14, 50, 8])),
        throwsFormatException,
      );
    });

    test('battery packet', () {
      final frame = Frame(PacketCode.battery, <int>[
        0x04, 0x10, // 4100 mV
        0x64, 0x00, 0x00, 0x00, // 100 KB used
        0xD0, 0x07, 0x00, 0x00, // 2000 KB total
      ]);
      final battery = parseBattery(frame);
      expect(battery.millivolts, 4100);
      expect(battery.usedStorageKb, 100);
      expect(battery.totalStorageKb, 2000);
    });
  });
}

List<int> _padded(String text, int length) {
  final bytes = text.codeUnits;
  return <int>[...bytes, ...List<int>.filled(length - bytes.length, 0)];
}
