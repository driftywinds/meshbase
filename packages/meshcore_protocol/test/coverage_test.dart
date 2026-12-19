import 'dart:typed_data';

import 'package:meshcore_protocol/meshcore_protocol.dart';
import 'package:meshcore_protocol/testing.dart';
import 'package:test/test.dart';

/// Layouts and byte positions are transcribed from
/// `_research/meshcore-capabilities.md` (§1–§3) and the firmware source it
/// cites. This file is the coverage net for the whole command/push surface.
List<int> le16(int value) => <int>[value & 0xFF, (value >> 8) & 0xFF];

List<int> le32(int value) => <int>[
  value & 0xFF,
  (value >> 8) & 0xFF,
  (value >> 16) & 0xFF,
  (value >> 24) & 0xFF,
];

List<int> pubkey(int seed) => List<int>.generate(32, (int i) => seed + i);

void main() {
  group('new command builders', () {
    test('send raw data', () {
      final frame = Commands.sendRawData(
        pathLenEncoded: 0x01,
        path: <int>[0xAA],
        payload: <int>[1, 2, 3, 4],
      );
      expect(frame.encode(), <int>[0x19, 0x01, 0xAA, 1, 2, 3, 4]);
      expect(
        () => Commands.sendRawData(
          pathLenEncoded: 0xFF,
          path: const <int>[],
          payload: <int>[1, 2, 3, 4],
        ),
        throwsArgumentError,
      );
      expect(
        () => Commands.sendRawData(
          pathLenEncoded: 0x01,
          path: const <int>[],
          payload: <int>[1, 2, 3, 4],
        ),
        throwsArgumentError,
      );
      expect(
        () => Commands.sendRawData(
          pathLenEncoded: 0x01,
          path: <int>[0xAA],
          payload: <int>[1, 2, 3],
        ),
        throwsArgumentError,
      );
    });

    test('trace path', () {
      final frame = Commands.sendTracePath(
        tag: 0x01020304,
        authCode: 0x05060708,
        flags: 0,
        path: <int>[0xAA, 0xBB],
      );
      expect(frame.encode(), <int>[
        0x24,
        ...le32(0x01020304),
        ...le32(0x05060708),
        0x00,
        0xAA,
        0xBB,
      ]);
      expect(
        () => Commands.sendTracePath(
          tag: 1,
          authCode: 2,
          flags: 0,
          path: const <int>[],
        ),
        throwsArgumentError,
      );
      // Hash size 2 (flags bit 0 set) needs an even path length.
      expect(
        () => Commands.sendTracePath(
          tag: 1,
          authCode: 2,
          flags: 1,
          path: <int>[0xAA],
        ),
        throwsArgumentError,
      );
    });

    test('binary, path discovery and anon requests carry the full pubkey', () {
      final key = pubkey(1);
      expect(
        Commands.sendBinaryReq(pubkey: key, data: <int>[9]).encode(),
        <int>[0x32, ...key, 9],
      );
      expect(Commands.sendPathDiscoveryReq(key).encode(), <int>[
        0x34,
        0,
        ...key,
      ]);
      expect(
        Commands.sendAnonReq(pubkey: key, data: <int>[1, 2]).encode(),
        <int>[0x39, ...key, 1, 2],
      );
      expect(
        () => Commands.sendAnonReq(pubkey: key, data: const <int>[]),
        throwsArgumentError,
      );
      expect(
        () => Commands.sendAnonReq(pubkey: key, data: List<int>.filled(133, 0)),
        throwsArgumentError,
      );
    });

    test('flood scope key forms', () {
      final key = List<int>.generate(16, (int i) => i);
      expect(Commands.setFloodScopeKey(key: key).encode(), <int>[
        0x36,
        0,
        ...key,
      ]);
      expect(Commands.setFloodScopeKey().encode(), <int>[0x36, 0]);
      expect(Commands.setFloodScopeKey(unscoped: true).encode(), <int>[
        0x36,
        1,
      ]);
      expect(
        () => Commands.setFloodScopeKey(key: <int>[1, 2]),
        throwsArgumentError,
      );
    });

    test('control data requires bit 7 in the first payload byte', () {
      expect(Commands.sendControlData(<int>[0x80, 1, 2]).encode(), <int>[
        0x37,
        0x80,
        1,
        2,
      ]);
      expect(() => Commands.sendControlData(<int>[0x7F]), throwsArgumentError);
      expect(
        () => Commands.sendControlData(const <int>[]),
        throwsArgumentError,
      );
    });

    test('channel data with a flood and direct path', () {
      expect(
        Commands.sendChannelData(
          channelIndex: 3,
          pathLenEncoded: 0xFF,
          dataType: 0x1234,
          payload: <int>[0xDE, 0xAD],
        ).encode(),
        <int>[0x3E, 3, 0xFF, 0x34, 0x12, 0xDE, 0xAD],
      );
      expect(
        Commands.sendChannelData(
          channelIndex: 1,
          pathLenEncoded: 0x01,
          path: <int>[0xAA],
          dataType: 1,
          payload: const <int>[],
        ).encode(),
        <int>[0x3E, 1, 0x01, 0xAA, 0x01, 0x00],
      );
      expect(
        () => Commands.sendChannelData(
          channelIndex: 0,
          pathLenEncoded: 0xFF,
          dataType: 0,
          payload: const <int>[],
        ),
        throwsArgumentError,
      );
      expect(
        () => Commands.sendChannelData(
          channelIndex: 0,
          pathLenEncoded: 0xFF,
          dataType: 1,
          payload: List<int>.filled(166, 0),
        ),
        throwsArgumentError,
      );
    });

    test('raw packet, sign start/data/finish', () {
      expect(
        Commands.sendRawPacket(priority: 1, packet: <int>[0xA, 0xB]).encode(),
        <int>[0x41, 1, 0xA, 0xB],
      );
      expect(
        () => Commands.sendRawPacket(priority: 1, packet: <int>[0]),
        throwsArgumentError,
      );
      expect(Commands.signStart().encode(), <int>[0x21]);
      expect(Commands.signData(<int>[1, 2]).encode(), <int>[0x22, 1, 2]);
      expect(() => Commands.signData(const <int>[]), throwsArgumentError);
      expect(Commands.signFinish().encode(), <int>[0x23]);
    });
  });

  group('response and push parsers', () {
    test('core stats', () {
      final frame = Frame(0x18, <int>[
        0,
        ...le16(4100),
        ...le32(3600),
        ...le16(2),
        3,
      ]);
      final stats = parseStats(frame) as CoreStats;
      expect(stats.batteryMv, 4100);
      expect(stats.uptimeSeconds, 3600);
      expect(stats.errFlags, 2);
      expect(stats.outboundQueueLength, 3);
    });

    test('link stats with negative noise floor and scaled SNR', () {
      final frame = Frame(0x18, <int>[
        1,
        ...le16(0xFFF0), // -16 dBm
        0xBE, // -66 dBm
        0xF4, // -12 / 4 = -3.0 dB
        ...le32(10),
        ...le32(20),
      ]);
      final stats = parseStats(frame) as LinkStats;
      expect(stats.noiseFloor, -16);
      expect(stats.lastRssi, -66);
      expect(stats.lastSnr, -3.0);
      expect(stats.txAirSeconds, 10);
      expect(stats.rxAirSeconds, 20);
    });

    test('packet stats', () {
      final frame = Frame(0x18, <int>[
        2,
        for (var i = 1; i <= 7; i++) ...le32(i * 10),
      ]);
      final stats = parseStats(frame) as PacketStats;
      expect(stats.recv, 10);
      expect(stats.sent, 20);
      expect(stats.sentFlood, 30);
      expect(stats.sentDirect, 40);
      expect(stats.recvFlood, 50);
      expect(stats.recvDirect, 60);
      expect(stats.recvErrors, 70);
    });

    test('custom vars', () {
      final frame = Frame(0x15, 'gps:1,gps_interval:30'.codeUnits);
      expect(parseCustomVars(frame), <String, String>{
        'gps': '1',
        'gps_interval': '30',
      });
      expect(parseCustomVars(Frame(0x15)), isEmpty);
    });

    test('auto add config, repeat ranges, flood scope', () {
      final auto = parseAutoAddConfig(Frame(0x19, <int>[0x1F, 3]));
      expect(auto.configMask, 0x1F);
      expect(auto.maxHops, 3);

      final ranges = parseAllowedRepeatFreq(
        Frame(0x1A, <int>[
          ...le32(433000),
          ...le32(433000),
          ...le32(869495),
          ...le32(869495),
        ]),
      );
      expect(ranges.length, 2);
      expect(ranges.first.lowerKhz, 433000);
      expect(ranges.last.upperKhz, 869495);

      expect(parseDefaultFloodScope(Frame(0x1C)).name, isNull);
      final key = List<int>.generate(16, (int i) => i);
      final scope = parseDefaultFloodScope(
        Frame(0x1C, <int>[
          ...'mesh'.codeUnits,
          ...List<int>.filled(31 - 4, 0),
          ...key,
        ]),
      );
      expect(scope.name, 'mesh');
      expect(scope.key, Uint8List.fromList(key));
    });

    test('advert path, tuning params, sign start, signature, private key', () {
      final path = parseAdvertPath(
        Frame(0x16, <int>[
          ...le32(1234),
          0x01, // one 1-byte hash
          0xAA,
        ]),
      );
      expect(path.receivedAt, 1234);
      expect(path.pathLength, 0x01);
      expect(path.path, <int>[0xAA]);

      final tuning = parseTuningParams(
        Frame(0x17, <int>[...le32(500), ...le32(1500)]),
      );
      expect(tuning.rxDelayMilli, 500);
      expect(tuning.airtimeFactorMilli, 1500);

      expect(parseSignStart(Frame(0x13, <int>[0, ...le32(8192)])), 8192);
      final sig = parseSignature(
        Frame(0x14, List<int>.generate(64, (int i) => i)),
      );
      expect(sig.length, 64);
      expect(sig.first, 0);
      expect(sig.last, 63);
      final privateKey = parsePrivateKey(
        Frame(0x0E, List<int>.generate(64, (int i) => i)),
      );
      expect(privateKey.length, 64);
      expect(parseCliReply(Frame(0x1D, 'ok'.codeUnits)), 'ok');
      expect(parseExportContact(Frame(0x0B, <int>[1, 2, 3])), <int>[1, 2, 3]);
    });

    test('login success new and legacy, login fail, status, telemetry', () {
      final pref = pubkey(1).sublist(0, 6);
      final modern = parseLoginSuccess(
        Frame(0x85, <int>[1, ...pref, ...le32(0x55667788), 0x06, 14]),
      );
      expect(modern.legacy, isFalse);
      expect(modern.isAdmin, isTrue);
      expect(modern.serverTimestamp, 0x55667788);
      expect(modern.roomAccess, isTrue);
      expect(modern.cliAccess, isTrue);
      expect(modern.firmwareLevel, 14);

      final legacy = parseLoginSuccess(Frame(0x85, <int>[0, ...pref]));
      expect(legacy.legacy, isTrue);
      expect(legacy.isAdmin, isFalse);
      expect(legacy.aclPermissions, isNull);

      final fail = parseLoginFail(Frame(0x86, <int>[0, ...pref]));
      expect(fail.pubkeyPrefix, <int>[...pref]);

      final status = parseStatusResponse(
        Frame(0x87, <int>[0, ...pref, 0x4F, 0x4B]),
      );
      expect(status.data, <int>[0x4F, 0x4B]);

      final telemetry = parseTelemetryResponse(
        Frame(0x8B, <int>[0, ...pref, 0x01, 0x02]),
      );
      expect(telemetry.data, <int>[0x01, 0x02]);
    });

    test('binary response, trace, path discovery', () {
      final binary = parseBinaryResponse(
        Frame(0x8C, <int>[0, ...le32(0x11223344), 1, 2]),
      );
      expect(binary.tag, 0x11223344);
      expect(binary.data, <int>[1, 2]);

      final trace = parseTraceData(
        Frame(0x89, <int>[
          0,
          2, // two 1-byte hashes
          0, // flags: hash size 1
          ...le32(0xCAFE),
          ...le32(0xBEEF),
          0xAA,
          0xBB,
          0x02, // 0.5 dB
          0x08, // 2.0 dB
          0x0C, // 3.0 dB to this node
        ]),
      );
      expect(trace.hopCount, 2);
      expect(trace.hashSize, 1);
      expect(trace.tag, 0xCAFE);
      expect(trace.authCode, 0xBEEF);
      expect(trace.pathHashes, <int>[0xAA, 0xBB]);
      expect(trace.hopSnrs, <double>[0.5, 2.0]);
      expect(trace.snrToNode, 3.0);

      final discovery = parsePathDiscoveryResponse(
        Frame(0x8D, <int>[
          0,
          ...pubkey(1).sublist(0, 6),
          0x01,
          0xA1,
          0x41,
          0xB1,
          0xB2,
        ]),
      );
      expect(discovery.outPath, <int>[0xA1]);
      expect(discovery.inPath, <int>[0xB1, 0xB2]);
    });

    group('trace data', () {
      // `PUSH_CODE_TRACE_DATA` (0x89) payload
      // (`examples/companion_radio/MyMesh.cpp:846-866` at companion-v1.19.0):
      // reserved, path_len, flags, tag u32, auth u32, path_len hash bytes,
      // `path_len >> (flags & 3)` SNR bytes (SNR x 4), final SNR byte.
      // `flags` is forwarded as the originator sent it; `flags & 3` is a
      // bit shift (`MyMesh.cpp:844-862`), not the packed path_len encoding.
      List<int> traceFrame({
        int reserved = 0,
        required int pathLength,
        required int flags,
      }) {
        final bytes = <int>[
          reserved,
          pathLength,
          flags,
          ...le32(0xCAFE),
          ...le32(0xBEEF),
        ];
        for (var i = 0; i < pathLength; i++) {
          bytes.add(0xAA);
        }
        for (var i = 0; i < pathLength >> (flags & 0x03); i++) {
          bytes.add(0x08);
        }
        bytes.add(0x0C);
        return bytes;
      }

      test('follows the firmware shift for every flags & 3 value', () {
        // All four low-bit values are valid trace shifts; 2 is not the
        // reserved packed path_len code (`src/Packet.cpp:13-17`).
        for (final flags in <int>[0x00, 0x01, 0x02, 0x03]) {
          final trace = parseTraceData(
            Frame(0x89, traceFrame(pathLength: 8, flags: flags)),
          );
          // `hashSize` and `hopCount` are the package's names for the
          // shift, `1 << (flags & 3)` and `pathLength >> (flags & 3)`.
          expect(trace.flags, flags);
          expect(trace.pathLength, 8);
          expect(trace.hopCount, 8 >> flags);
          expect(trace.pathHashes, hasLength(8));
          expect(trace.hopSnrs, hasLength(8 >> flags));
          expect(trace.snrToNode, 3.0);
        }
      });

      test('accepts a flags 0x66 trace returned by the tracer', () {
        // `flags` is whatever the originator's trace packet carried
        // (`src/Mesh.cpp:49-57`): 0x66 & 3 == 2, so the firmware shifts
        // path_len by 2 (`MyMesh.cpp:844,862`). 8 hashes + 2 SNR bytes.
        final trace = parseTraceData(
          Frame(0x89, traceFrame(reserved: 0x5A, pathLength: 8, flags: 0x66)),
        );
        expect(trace.flags, 0x66);
        expect(trace.hashSize, 4);
        expect(trace.hopCount, 2);
        expect(trace.pathHashes, hasLength(8));
        expect(trace.hopSnrs, hasLength(2));
        expect(trace.hopSnrs.first, 2.0);
        expect(trace.snrToNode, 3.0);
        expect(trace.tag, 0xCAFE);
        expect(trace.authCode, 0xBEEF);
      });

      test('parses the 175-byte payload the firmware can emit', () {
        // `onTraceRecv` drops layouts over `sizeof(out_frame)` = MAX_FRAME_SIZE
        // + 1 = 177 bytes including the type byte, i.e. 176 payload bytes
        // (`MyMesh.cpp:845-848`, `MyMesh.h:244`,
        // `src/helpers/BaseSerialInterface.h:5`). flags 0, path 162:
        // 12 + 162 + 162 + 1 = 337 overflows the frame, so it never leaves
        // the radio. flags 2, path 130: 12 + 130 + 32 + 1 = 175 payload
        // bytes, 176 with the type byte: the largest path flags 2 can use.
        final trace = parseTraceData(
          Frame(0x89, traceFrame(pathLength: 130, flags: 0x02)),
        );
        expect(trace.pathLength, 130);
        expect(trace.flags, 0x02);
        expect(trace.hopCount, 32);
        expect(trace.pathHashes, hasLength(130));
        expect(trace.hopSnrs, hasLength(32));
      });

      test('rejects a trace whose layout runs past its payload', () {
        // Type 0x89, flags 2, path_len 12: 12 header bytes, 12 hashes and
        // floor(12 / 4) = 3 SNR bytes plus the final SNR = 28 bytes with the
        // type byte (`MyMesh.cpp:850-866`). Only 24 payload bytes are given.
        // `parseTraceData` throws before reading 12 bytes past the hashes.
        final full = traceFrame(pathLength: 12, flags: 0x02);
        expect(full, hasLength(27));
        final truncated = Frame(0x89, full.sublist(0, 24));
        expect(
          () => parseTraceData(truncated),
          throwsA(
            isA<FormatException>().having(
              (e) => e.message,
              'message',
              contains('layout needs 28'),
            ),
          ),
        );
      });
    });

    test('raw data, control data, log-rx and channel data pushes', () {
      final raw = parseRawDataPush(
        Frame(0x84, <int>[0x04, 0xBE, 0xFF, 0xDE, 0xAD]),
      );
      expect(raw.snr, 1.0);
      expect(raw.rssi, -66);
      expect(raw.data, <int>[0xDE, 0xAD]);

      final control = parseControlDataPush(
        Frame(0x8E, <int>[0x04, 0xBE, 2, 0x80, 0x01]),
      );
      expect(control.pathLength, 2);
      expect(control.data, <int>[0x80, 0x01]);

      final log = parseLogRxData(Frame(0x88, <int>[0x0C, 0xBE, 0x11, 0x22]));
      expect(log.snr, 3.0);
      expect(log.data, <int>[0x11, 0x22]);

      final channelData = parseChannelData(
        Frame(0x1B, <int>[0x08, 0, 0, 3, 0xFF, ...le16(0x1234), 2, 0xDE, 0xAD]),
      );
      expect(channelData.snr, 2.0);
      expect(channelData.channelIndex, 3);
      expect(channelData.dataType, 0x1234);
      expect(channelData.data, <int>[0xDE, 0xAD]);
    });

    test('a drained channel data frame is a ReceivedMessage', () {
      final message = parseReceivedMessage(
        Frame(0x1B, <int>[0x08, 0, 0, 3, 0xFF, ...le16(0x1234), 2, 0xDE, 0xAD]),
      );
      expect(message, isA<ChannelDataMessage>());
      final data = message! as ChannelDataMessage;
      expect(data.channelIndex, 3);
      expect(data.data, <int>[0xDE, 0xAD]);
    });

    test('pubkey pushes carry 32 bytes after the code', () {
      expect(parsePubkeyPush(Frame(0x8F, pubkey(5))), pubkey(5));
    });
  });

  group('client typed methods', () {
    test('stats, disabled key export, hasConnection false', () async {
      final transport = FakeTransport();
      final client = MeshcoreClient(MeshcoreSession(transport));
      transport.onSend = (Uint8List frame) {
        if (frame[0] == Command.getStats) {
          transport.emit(<int>[
            0x18,
            0,
            ...le16(4100),
            ...le32(10),
            ...le16(0),
            0,
          ]);
        } else if (frame[0] == Command.exportPrivateKey) {
          transport.emit(<int>[0x0F]);
        } else if (frame[0] == Command.hasConnection) {
          transport.emit(<int>[0x01, 0x02]);
        }
      };
      expect(await client.getStats(0), isA<CoreStats>());
      expect(await client.exportPrivateKey(), isNull);
      expect(await client.hasConnection(pubkey(1)), isFalse);
    });

    test(
      'self telemetry and reboot send without waiting for a reply',
      () async {
        final transport = FakeTransport();
        final client = MeshcoreClient(MeshcoreSession(transport));
        await client.requestSelfTelemetry();
        expect(transport.lastSent, <int>[0x27, 0, 0, 0]);
        await client.reboot();
        expect(transport.lastSent, <int>[0x13, ...'reboot'.codeUnits]);
      },
    );

    test('typed request wrapper parses the answer', () async {
      final transport = FakeTransport();
      final client = MeshcoreClient(MeshcoreSession(transport));
      transport.onSend = (Uint8List frame) {
        if (frame[0] == Command.getTuningParams) {
          transport.emit(<int>[0x17, ...le32(500), ...le32(1500)]);
        } else if (frame[0] == Command.getAutoAddConfig) {
          transport.emit(<int>[0x19, 0x1F, 3]);
        }
      };
      final tuning = await client.getTuningParams();
      expect(tuning.airtimeFactorMilli, 1500);
      final auto = await client.getAutoAddConfig();
      expect(auto.configMask, 0x1F);
      expect(auto.maxHops, 3);
    });

    test('a command-level callback returns SENT details', () async {
      final transport = FakeTransport();
      final client = MeshcoreClient(MeshcoreSession(transport));
      transport.onSend = (Uint8List frame) {
        if (frame[0] == Command.sendStatusReq) {
          transport.emit(<int>[0x06, 0, ...le32(0x11223344), ...le32(10000)]);
        }
      };
      final sent = await client.sendStatusReq(pubkey(1));
      expect(sent.expectedAck, 0x11223344);
      expect(sent.estimatedTimeoutMs, 10000);
    });
  });
}
