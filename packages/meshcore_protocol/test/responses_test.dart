import 'dart:typed_data';

import 'package:meshcore_protocol/meshcore_protocol.dart';
import 'package:test/test.dart';

/// Byte layouts come from the capability catalogue (§2) at
/// `companion-v1.19.0`.
void main() {
  group('parseContact', () {
    test('reads the 148-byte contact frame', () {
      final pubkey = List<int>.generate(32, (int i) => i + 1);
      final frame = Frame(PacketCode.contact, <int>[
        ...pubkey,
        1, // chat
        0x1F, // favourite + all telemetry + remote CLI
        0xFF, // unknown path
        ...List<int>.filled(64, 0),
        ...'drifty'.codeUnits,
        ...List<int>.filled(32 - 6, 0),
        ...le32(0x12345678), // last advert
        ...le32(0xFFFFFC18), // latE6 = -1000
        ...le32(0x00003039), // lonE6 = 12345
        ...le32(0x0BADF00D), // lastmod
      ]);
      final contact = parseContact(frame);
      expect(contact.pubkey, Uint8List.fromList(pubkey));
      expect(contact.type, 1);
      expect(contact.flags, 0x1F);
      expect(contact.favourite, isTrue);
      expect(contact.telemetryBaseAllowed, isTrue);
      expect(contact.telemetryLocationAllowed, isTrue);
      expect(contact.telemetryEnvironmentAllowed, isTrue);
      expect(contact.remoteCliAllowed, isTrue);
      expect(contact.pathUnknown, isTrue);
      expect(contact.name, 'drifty');
      expect(contact.lastAdvertTimestamp, 0x12345678);
      expect(contact.latE6, -1000);
      expect(contact.lonE6, 12345);
      expect(contact.lastmod, 0x0BADF00D);
      expect(contact.prefix, Uint8List.fromList(<int>[1, 2, 3, 4, 5, 6]));
    });

    test('a short contact frame throws', () {
      expect(
        () => parseContact(Frame(PacketCode.contact, List<int>.filled(146, 0))),
        throwsFormatException,
      );
    });
  });

  group('parseSelfInfo', () {
    test('reads every field and the node name', () {
      final pubkey = List<int>.generate(32, (int i) => 0x10 + i);
      final frame = Frame(PacketCode.selfInfo, <int>[
        1, // advert type
        20, // tx power dBm
        22, // max tx power
        ...pubkey,
        ...le32(0xFFFE7961), // latE6 negative
        ...le32(0x00001E24), // lonE6
        1, // multi acks
        2, // advert location policy
        0x09, // telemetry: base=1, env=2
        0, // manual add
        ...le32(867200),
        ...le32(62500),
        7, // sf
        5, // cr
        ...'drifty'.codeUnits,
      ]);
      final info = parseSelfInfo(frame);
      expect(info.advertType, 1);
      expect(info.txPowerDbm, 20);
      expect(info.maxTxPowerDbm, 22);
      expect(info.pubkey, Uint8List.fromList(pubkey));
      expect(info.latE6, isNegative);
      expect(info.lonE6, 0x1E24);
      expect(info.multiAcks, 1);
      expect(info.advertLocationPolicy, 2);
      expect(info.telemetryMode, 0x09);
      expect(info.manualAddContacts, 0);
      expect(info.freqKhz, 867200);
      expect(info.bandwidthHz, 62500);
      expect(info.spreadingFactor, 7);
      expect(info.codingRate, 5);
      expect(info.nodeName, 'drifty');
      expect(info.publicKeyHex.length, 64);
      expect(info.publicKeyPrefix.length, 12);
    });

    test('a short SELF_INFO throws', () {
      expect(
        () =>
            parseSelfInfo(Frame(PacketCode.selfInfo, List<int>.filled(56, 0))),
        throwsFormatException,
      );
    });
  });

  group('other responses', () {
    test('parseSentInfo reads route, ack tag and timeout', () {
      final info = parseSentInfo(
        Frame(PacketCode.msgSent, <int>[
          0, // direct
          ...le32(0xAABBCCDD),
          ...le32(5000),
        ]),
      );
      expect(info.flood, isFalse);
      expect(info.expectedAck, 0xAABBCCDD);
      expect(info.estimatedTimeoutMs, 5000);
    });

    test('parseChannelInfo reads index, name and 16-byte secret', () {
      final secret = List<int>.generate(16, (int i) => i);
      final frame = Frame(PacketCode.channelInfo, <int>[
        1,
        ...'Public'.codeUnits,
        ...List<int>.filled(32 - 6, 0),
        ...secret,
      ]);
      final info = parseChannelInfo(frame);
      expect(info.index, 1);
      expect(info.name, 'Public');
      expect(info.secret, Uint8List.fromList(secret));
    });

    test('parseCurrentTime, parseErrorCode and parseSendConfirmed', () {
      expect(
        parseCurrentTime(Frame(PacketCode.currentTime, le32(1700000000))),
        1700000000,
      );
      expect(
        parseErrorCode(Frame(PacketCode.error, <int>[ErrorCode.notFound])),
        ErrorCode.notFound,
      );
      final confirmed = parseSendConfirmed(
        Frame(PushCode.sendConfirmed, <int>[...le32(0x01020304), ...le32(321)]),
      );
      expect(confirmed.ack, 0x01020304);
      expect(confirmed.tripTimeMs, 321);
    });
  });
}

List<int> le32(int value) => <int>[
  value & 0xFF,
  (value >> 8) & 0xFF,
  (value >> 16) & 0xFF,
  (value >> 24) & 0xFF,
];
