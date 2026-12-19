import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:meshcore_protocol/meshcore_protocol.dart';
import 'package:test/test.dart';

List<int> _hexBytes(String hex) => hex
    .trim()
    .split(RegExp(r'\s+'))
    .where((String part) => part.isNotEmpty)
    .map((String part) => int.parse(part, radix: 16))
    .toList();

List<int> _le32(int value) => <int>[
  value & 0xFF,
  (value >> 8) & 0xFF,
  (value >> 16) & 0xFF,
  (value >> 24) & 0xFF,
];

Map<String, dynamic> _vector(String name) =>
    jsonDecode(File('test/vectors/$name.json').readAsStringSync())
        as Map<String, dynamic>;

Uint8List _replyPayload({
  int flags = 0x92,
  int snrByte = 0x06,
  int tag = 0x12345678,
  List<int> pubkey = const <int>[1, 2, 3, 4, 5, 6, 7, 8],
}) => Uint8List.fromList(<int>[flags, snrByte, ..._le32(tag), ...pubkey]);

void main() {
  group('DISCOVER_REQ', () {
    test('is the 10-byte flags/filter/tag/since control payload', () {
      expect(buildDiscoveryRequest(tag: 0x12345678), <int>[
        0x80,
        0x1C,
        0x78,
        0x56,
        0x34,
        0x12,
        0,
        0,
        0,
        0,
      ]);
      expect(discoveryTypeFilter, 0x1C);
      expect(discoveryRequestFlags, 0x80);
      expect(AdvertType.chat, 1);
      expect(AdvertType.repeater, 2);
      expect(AdvertType.room, 3);
      expect(AdvertType.sensor, 4);
      expect(discoveryRepeaterBit, 1 << AdvertType.repeater);
      expect(discoveryRoomBit, 1 << AdvertType.room);
      expect(discoverySensorBit, 1 << AdvertType.sensor);
    });

    test('encodes tag, since and a custom filter little-endian', () {
      expect(
        buildDiscoveryRequest(
          tag: 0xFFFFFFFF,
          typeFilter: discoverySensorBit,
          since: 0x01020304,
        ),
        <int>[0x80, 0x10, 0xFF, 0xFF, 0xFF, 0xFF, 0x04, 0x03, 0x02, 0x01],
      );
    });

    test('rejects values that do not fit their wire fields', () {
      expect(() => buildDiscoveryRequest(tag: -1), throwsArgumentError);
      expect(
        () => buildDiscoveryRequest(tag: 0x100000000),
        throwsArgumentError,
      );
      expect(
        () => buildDiscoveryRequest(tag: 0, since: -1),
        throwsArgumentError,
      );
      expect(
        () => buildDiscoveryRequest(tag: 0, since: 0x100000000),
        throwsArgumentError,
      );
      expect(
        () => buildDiscoveryRequest(tag: 0, typeFilter: -1),
        throwsArgumentError,
      );
      expect(
        () => buildDiscoveryRequest(tag: 0, typeFilter: 0x100),
        throwsArgumentError,
      );
    });

    test('the command frame matches the golden vector', () {
      final vector = _vector('discovery_request');
      final expected = _hexBytes(vector['frame_hex'] as String);
      final frame = Commands.sendDiscoveryRequest(tag: 0x12345678).encode();

      expect(frame, expected);
      expect(frame, <int>[
        Command.sendControlData,
        ...buildDiscoveryRequest(tag: 0x12345678),
      ]);
      expect(Frame.decode(frame).type, Command.sendControlData);
      expect(vector['source'], contains('simple_repeater/MyMesh.cpp'));
    });

    test('a changed tag changes only the tag bytes', () {
      final a = buildDiscoveryRequest(tag: 0x12345678);
      final b = buildDiscoveryRequest(tag: 0x12345679);
      expect(a.sublist(0, 2), b.sublist(0, 2));
      expect(a.sublist(2, 6), isNot(b.sublist(2, 6)));
      expect(a.sublist(6), b.sublist(6));
    });
  });

  group('DISCOVER_RESP', () {
    test('parses a full 32-byte pubkey reply', () {
      final pubkey = List<int>.generate(32, (int i) => i + 1);
      final reply = parseDiscoveryReplyData(
        _replyPayload(pubkey: pubkey, snrByte: 0x06, tag: 0xA1B2C3D4),
      );

      expect(reply.nodeType, AdvertType.repeater);
      expect(reply.remoteSnr, 1.5);
      expect(reply.tag, 0xA1B2C3D4);
      expect(reply.pubkey, pubkey);
      expect(reply.hasFullKey, isTrue);
      expect(reply.isPrefixOnly, isFalse);
    });

    test('parses a prefix-only 8-byte pubkey reply', () {
      final reply = parseDiscoveryReplyData(
        _replyPayload(
          flags: discoveryResponseFlags | AdvertType.sensor,
          snrByte: 0xFB,
          tag: 0x11223344,
          pubkey: const <int>[0xAA, 0xBB, 0xCC, 0xDD, 0xEE, 0xFF, 0x00, 0x11],
        ),
      );

      expect(reply.nodeType, AdvertType.sensor);
      expect(reply.remoteSnr, -1.25);
      expect(reply.tag, 0x11223344);
      expect(reply.pubkey, <int>[
        0xAA,
        0xBB,
        0xCC,
        0xDD,
        0xEE,
        0xFF,
        0x00,
        0x11,
      ]);
      expect(reply.isPrefixOnly, isTrue);
      expect(reply.hasFullKey, isFalse);
    });

    test('decodes the quarter-dB SNR boundaries', () {
      expect(
        parseDiscoveryReplyData(_replyPayload(snrByte: 0x00)).remoteSnr,
        0.0,
      );
      expect(
        parseDiscoveryReplyData(_replyPayload(snrByte: 0x7F)).remoteSnr,
        31.75,
      );
      expect(
        parseDiscoveryReplyData(_replyPayload(snrByte: 0x80)).remoteSnr,
        -32.0,
      );
      expect(
        parseDiscoveryReplyData(_replyPayload(snrByte: 0xFF)).remoteSnr,
        -0.25,
      );
    });

    test('accepts every known AdvertType and an all-ones tag', () {
      for (var type = AdvertType.none; type <= AdvertType.sensor; type++) {
        final reply = parseDiscoveryReplyData(
          _replyPayload(
            flags: discoveryResponseFlags | type,
            tag: 0xFFFFFFFF,
            pubkey: const <int>[9, 8, 7, 6, 5, 4, 3, 2],
          ),
        );
        expect(reply.nodeType, type);
        expect(reply.tag, 0xFFFFFFFF);
        expect(reply.pubkey, hasLength(8));
      }
    });

    test('rejects node types above AdvertType.sensor (5..15)', () {
      // `src/helpers/AdvertDataHelpers.h:7-12`: known types are 0..4 only.
      for (var type = AdvertType.sensor + 1; type <= 0x0F; type++) {
        final data = _replyPayload(flags: discoveryResponseFlags | type);
        expect(
          () => parseDiscoveryReplyData(data),
          throwsFormatException,
          reason: 'node type $type',
        );
        expect(tryParseDiscoveryReplyData(data), isNull);
      }
    });

    test('rejects an all-zero public key of either length', () {
      for (final keyLength in <int>[8, 32]) {
        final data = _replyPayload(pubkey: List<int>.filled(keyLength, 0));
        expect(
          () => parseDiscoveryReplyData(data),
          throwsFormatException,
          reason: '$keyLength zero bytes',
        );
        expect(tryParseDiscoveryReplyData(data), isNull);
      }
    });

    test('keeps a single non-zero key byte at any position', () {
      for (final keyLength in <int>[8, 32]) {
        for (var at = 0; at < keyLength; at++) {
          final key = List<int>.filled(keyLength, 0)..[at] = 0x01;
          final reply = parseDiscoveryReplyData(_replyPayload(pubkey: key));
          expect(reply.pubkey, key);
          expect(reply.pubkey[at], 0x01);
        }
      }
    });

    test('rejects non-discovery flags', () {
      expect(
        () => parseDiscoveryReplyData(
          _replyPayload(flags: discoveryRequestFlags),
        ),
        throwsFormatException,
      );
      expect(
        () => parseDiscoveryReplyData(_replyPayload(flags: 0x70)),
        throwsFormatException,
      );
      expect(
        () => parseDiscoveryReplyData(_replyPayload(flags: 0xA0)),
        throwsFormatException,
      );
      expect(
        () => parseDiscoveryReplyData(_replyPayload(flags: 0x00)),
        throwsFormatException,
      );
      expect(
        () => parseDiscoveryReplyData(const <int>[]),
        throwsFormatException,
      );
    });

    test('rejects every length except 14 and 38 bytes', () {
      final full = _replyPayload(pubkey: List<int>.generate(32, (int i) => i));
      for (final length in <int>[1, 6, 13, 15, 16, 37, 39]) {
        final data = length < full.length
            ? full.sublist(0, length)
            : <int>[...full, ...List<int>.filled(length - full.length, 0)];
        expect(
          () => parseDiscoveryReplyData(data),
          throwsFormatException,
          reason: 'length $length',
        );
        expect(
          tryParseDiscoveryReplyData(data),
          isNull,
          reason: 'length $length',
        );
      }
    });

    test('tryParse returns null for non-discovery control payloads', () {
      final other = Uint8List.fromList(<int>[
        0x80,
        0x1C,
        ..._le32(0x12345678),
        ...List<int>.filled(4, 0),
      ]);
      expect(tryParseDiscoveryReplyData(other), isNull);
      expect(
        tryParseDiscoveryReplyData(_replyPayload())!.nodeType,
        AdvertType.repeater,
      );
    });
  });

  group('control data push', () {
    test('the reply frame matches the golden vector and its header', () {
      final vector = _vector('discovery_reply');
      final frame = Frame.decode(_hexBytes(vector['frame_hex'] as String));
      expect(frame.type, PushCode.controlData);

      final push = parseControlDataPush(frame);
      expect(push.snr, 2.75);
      expect(push.rssi, -60);
      expect(push.pathLength, 0);

      final reply = tryParseDiscoveryReplyData(push.data)!;
      expect(reply.nodeType, AdvertType.repeater);
      expect(reply.remoteSnr, 1.5);
      expect(reply.tag, 0x12345678);
      expect(reply.pubkey, List<int>.generate(32, (int i) => i + 1));
      expect(vector['source'], contains('PUSH_CODE_CONTROL_DATA'));
    });

    test('the push header keeps signed quarter-dB SNR and signed RSSI', () {
      final push = parseControlDataPush(
        Frame(PushCode.controlData, <int>[
          0xFF,
          0x80,
          0x01,
          ..._replyPayload(),
        ]),
      );
      expect(push.snr, -0.25);
      expect(push.rssi, -128);
      expect(push.pathLength, 1);
      expect(tryParseDiscoveryReplyData(push.data)!.nodeType, 2);
    });

    test('a control push without a discovery payload parses as raw data', () {
      final push = parseControlDataPush(
        Frame(PushCode.controlData, <int>[0x04, 0xC4, 0, 0x80, 0x01]),
      );
      expect(push.data, <int>[0x80, 0x01]);
      expect(tryParseDiscoveryReplyData(push.data), isNull);
    });
  });
}
