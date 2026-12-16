import 'dart:typed_data';

import 'package:meshcore_protocol/meshcore_protocol.dart';
import 'package:test/test.dart';

/// Expected bytes come from the examples and layouts in
/// `docs/companion_protocol.md` at upstream tag `companion-v1.19.0`.
void main() {
  group('Commands', () {
    test('app start matches the documented example', () {
      // 01 00 00 00 00 00 00 00 6d 63 63 6c 69  ("mccli")
      expect(Commands.appStart(appName: 'mccli').encode(), <int>[
        0x01,
        0x00,
        0x00,
        0x00,
        0x00,
        0x00,
        0x00,
        0x00,
        0x6d,
        0x63,
        0x63,
        0x6c,
        0x69,
      ]);
    });

    test('device query is 16 03 for protocol v3', () {
      expect(Commands.deviceQuery().encode(), <int>[0x16, 0x03]);
      expect(Commands.deviceQuery(protocolVersion: 4).encode(), <int>[
        0x16,
        0x04,
      ]);
      expect(
        () => Commands.deviceQuery(protocolVersion: 256),
        throwsArgumentError,
      );
    });

    test('get channel 1 is 1F 01', () {
      expect(Commands.getChannel(1).encode(), <int>[0x1F, 0x01]);
      expect(() => Commands.getChannel(-1), throwsArgumentError);
    });

    test('set channel is exactly 50 bytes with a null-padded 32-byte name', () {
      final secret = List<int>.filled(16, 0xAB);
      final frame = Commands.setChannel(
        index: 1,
        name: 'YourChannelName',
        secret: secret,
      );
      final bytes = frame.encode();
      expect(bytes.length, 50);
      expect(bytes[0], 0x20);
      expect(bytes[1], 0x01);
      expect(bytes.sublist(2, 17), 'YourChannelName'.codeUnits);
      expect(bytes.sublist(18, 34), List<int>.filled(16, 0));
      expect(bytes.sublist(34, 50), secret);
    });

    test('set channel clears a slot with an empty name and zero secret', () {
      // docs/companion_protocol.md "Channel Lifecycle" step 3.
      final frame = Commands.setChannel(
        index: 2,
        name: '',
        secret: List<int>.filled(16, 0),
      );
      final bytes = frame.encode();
      expect(bytes.length, 50);
      expect(bytes[0], Command.setChannel);
      expect(bytes[1], 2);
      expect(bytes.sublist(2, 34), List<int>.filled(32, 0));
      expect(bytes.sublist(34, 50), List<int>.filled(16, 0));
    });

    test('set channel refuses a long name, wrong secret size, zero secret', () {
      expect(
        () => Commands.setChannel(
          index: 0,
          name: 'x' * 33,
          secret: List<int>.filled(16, 1),
        ),
        throwsArgumentError,
      );
      expect(
        () => Commands.setChannel(
          index: 0,
          name: 'ok',
          secret: List<int>.filled(15, 1),
        ),
        throwsArgumentError,
      );
      expect(
        () => Commands.setChannel(
          index: 0,
          name: 'ok',
          secret: List<int>.filled(16, 0),
        ),
        throwsArgumentError,
      );
    });

    test('send channel message matches the documented example', () {
      // 03 00 01 D2 02 96 49 48 65 6C 6C 6F
      expect(
        Commands.sendChannelTextMessage(
          channelIndex: 1,
          timestamp: 1234567890,
          text: 'Hello',
        ).encode(),
        <int>[0x03, 0x00, 0x01, 0xD2, 0x02, 0x96, 0x49, ...'Hello'.codeUnits],
      );
    });

    test('channel message refuses text over 160 UTF-8 bytes', () {
      final ascii = 'a' * 160;
      expect(
        Commands.sendChannelTextMessage(
          channelIndex: 0,
          timestamp: 0,
          text: ascii,
        ).encode().length,
        greaterThan(0),
      );
      expect(
        () => Commands.sendChannelTextMessage(
          channelIndex: 0,
          timestamp: 0,
          text: 'a' * 161,
        ),
        throwsArgumentError,
      );
    });

    test('sync next message is 0A', () {
      expect(Commands.syncNextMessage().encode(), <int>[0x0A]);
    });

    test('get battery is 14 and get device time is 05', () {
      expect(Commands.getBattery().encode(), <int>[0x14]);
      expect(Commands.getDeviceTime().encode(), <int>[0x05]);
    });

    test('contact names are limited to the 31 bytes the firmware keeps', () {
      Contact contact(String name) => Contact(
        pubkey: Uint8List(32),
        type: 1,
        flags: 0,
        outPathLen: 0xFF,
        outPath: Uint8List(64),
        name: name,
        lastAdvertTimestamp: 0,
        latE6: 0,
        lonE6: 0,
        lastmod: 0,
      );
      expect(Commands.addUpdateContact(contact('a' * 31)).payload.length, 147);
      expect(
        Commands.addUpdateContact(
          contact('a' * 31),
          includeLastmod: false,
        ).payload.length,
        143,
      );
      expect(
        () => Commands.addUpdateContact(contact('a' * 32)),
        throwsArgumentError,
      );
    });
  });
}
