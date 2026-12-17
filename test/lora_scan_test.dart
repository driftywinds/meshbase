import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:meshbase/core/app_model.dart';
import 'package:meshbase/core/radio/lora_scan.dart';
import 'package:meshbase/core/radio/radio_controller.dart';
import 'package:meshbase/core/strings.dart';
import 'package:meshcore_protocol/meshcore_protocol.dart';
import 'package:meshcore_protocol/testing.dart';

import 'radio_controller_test.dart' show scriptedTransport;

List<int> _le32(int value) => <int>[
  value & 0xFF,
  (value >> 8) & 0xFF,
  (value >> 16) & 0xFF,
  (value >> 24) & 0xFF,
];

List<int> _key(int start, {int length = 32}) =>
    List<int>.generate(length, (int i) => (start + i) & 0xFF);

FakeTransport _scanTransport({int firmwareCode = 14, bool ok = true}) {
  final transport = scriptedTransport(firmwareCode: firmwareCode);
  final base = transport.onSend!;
  transport.onSend = (Uint8List frame) {
    if (frame[0] == Command.sendControlData) {
      transport.emit(
        ok
            ? <int>[PacketCode.ok]
            : <int>[PacketCode.error, ErrorCode.tableFull],
      );
    } else {
      base(frame);
    }
  };
  return transport;
}

Future<(RadioController, FakeTransport)> _connected({
  int firmwareCode = 14,
  bool ok = true,
  int seed = 42,
  Duration duration = loraScanSessionDuration,
}) async {
  final controller = RadioController(
    AppModel(),
    loraScanRandom: Random(seed),
    loraScanDuration: duration,
  );
  final transport = _scanTransport(firmwareCode: firmwareCode, ok: ok);
  await controller.attach(transport);
  return (controller, transport);
}

List<int> _discoveryPayload({
  required int tag,
  required List<int> pubkey,
  int nodeType = AdvertType.repeater,
  double remoteSnr = 1.5,
}) => <int>[
  discoveryResponseFlags | nodeType,
  (remoteSnr * 4).round() & 0xFF,
  ..._le32(tag),
  ...pubkey,
];

List<int> _pushFrame({
  required List<int> payload,
  double localSnr = 2.75,
  int rssi = -60,
  int pathLength = 0,
}) => <int>[
  PushCode.controlData,
  (localSnr * 4).round() & 0xFF,
  rssi & 0xFF,
  pathLength,
  ...payload,
];

Future<void> _settle() =>
    Future<void>.delayed(const Duration(milliseconds: 10));

int _controlFrames(FakeTransport transport) => transport.sent
    .where((Uint8List frame) => frame[0] == Command.sendControlData)
    .length;

void main() {
  group('LoRa nearby scan', () {
    test('sends one zero-hop discovery request with a random tag and listens for 12 s', () async {
      final controller = RadioController(
        AppModel(),
        loraScanRandom: Random(1234),
      );
      final transport = _scanTransport();
      await controller.attach(transport);
      final session = controller.loraScan;

      expect(controller.canStartLoraScan, isTrue);
      expect(session.phase, LoraScanPhase.idle);
      expect(session.tag, isNull);
      expect(session.durationSeconds, 12);

      expect(await controller.startLoraScan(), isTrue);
      final tag = Random(1234).nextInt(0x100000000);
      expect(session.tag, tag);
      expect(session.phase, LoraScanPhase.scanning);
      expect(_controlFrames(transport), 1);

      final frame = transport.sent.lastWhere(
        (Uint8List f) => f[0] == Command.sendControlData,
      );
      expect(frame, Commands.sendDiscoveryRequest(tag: tag).encode());
      expect(frame, <int>[0x37, ...buildDiscoveryRequest(tag: tag)]);
      expect(frame, hasLength(11));
      expect(frame.sublist(1, 3), <int>[0x80, 0x1C]);
      expect(frame.sublist(3, 7), _le32(tag));
      expect(frame.sublist(7, 11), <int>[0, 0, 0, 0]);

      // A second press while the window is open must not stack requests.
      expect(await controller.startLoraScan(), isFalse);
      expect(_controlFrames(transport), 1);

      controller.cancelLoraScan();
      expect(session.phase, LoraScanPhase.cancelled);
      await controller.disconnect();
    });

    test('only matching-tag, well-formed discovery replies become answers with both SNRs, RSSI and path', () async {
      final (controller, transport) = await _connected();
      final session = controller.loraScan;
      await controller.startLoraScan();
      final tag = session.tag!;
      final keyA = _key(1);
      final keyB = _key(64);

      transport.emit(
        _pushFrame(
          payload: _discoveryPayload(tag: tag ^ 1, pubkey: keyA),
        ),
      );
      await _settle();
      expect(session.answers, isEmpty);

      transport.emit(
        _pushFrame(payload: <int>[0x80, 0x1C, ..._le32(tag), 0, 0, 0, 0]),
      );
      await _settle();
      expect(session.answers, isEmpty);

      transport.emit(
        _pushFrame(
          payload: _discoveryPayload(tag: tag, pubkey: keyA).sublist(0, 13),
        ),
      );
      await _settle();
      expect(session.answers, isEmpty);

      transport.emit(
        _pushFrame(
          payload: _discoveryPayload(
            tag: tag,
            pubkey: keyA,
            nodeType: AdvertType.repeater,
            remoteSnr: 1.5,
          ),
          localSnr: 2.75,
          rssi: -60,
          pathLength: 0,
        ),
      );
      await _settle();
      expect(session.answers, hasLength(1));
      final first = session.answers.single;
      expect(first.nodeType, AdvertType.repeater);
      expect(first.pubkey, keyA);
      expect(first.keyHex, hexOf(keyA));
      expect(first.identityHex, hexOf(keyA.sublist(0, 8)));
      expect(first.localSnr, 2.75);
      expect(first.remoteSnr, 1.5);
      expect(first.rssi, -60);
      expect(first.pathLength, 0);
      expect(first.hasFullKey, isTrue);
      expect(first.heardAt, isNotNull);

      transport.emit(
        _pushFrame(
          payload: _discoveryPayload(
            tag: tag,
            pubkey: keyB,
            nodeType: AdvertType.sensor,
            remoteSnr: -1.25,
          ),
          localSnr: -0.25,
          rssi: -128,
          pathLength: 0,
        ),
      );
      await _settle();
      expect(session.answers, hasLength(2));
      final second = session.answers[1];
      expect(second.nodeType, AdvertType.sensor);
      expect(second.localSnr, -0.25);
      expect(second.remoteSnr, -1.25);
      expect(second.rssi, -128);

      controller.cancelLoraScan();
      await controller.disconnect();
    });

    test(
      'excludes this radio and dedupes a node by its 8-byte key prefix',
      () async {
        final (controller, transport) = await _connected();
        final session = controller.loraScan;
        final selfKey = bytesFromHex(controller.model.device!.publicKeyHex);
        final keyA = _key(1);
        final keyB = _key(100);
        await controller.startLoraScan();
        final tag = session.tag!;

        transport.emit(
          _pushFrame(
            payload: _discoveryPayload(tag: tag, pubkey: selfKey),
          ),
        );
        transport.emit(
          _pushFrame(
            payload: _discoveryPayload(tag: tag, pubkey: selfKey.sublist(0, 8)),
          ),
        );
        await _settle();
        expect(session.answers, isEmpty);

        transport.emit(
          _pushFrame(
            payload: _discoveryPayload(tag: tag, pubkey: keyA, remoteSnr: 1.5),
            localSnr: 2.75,
          ),
        );
        await _settle();
        expect(session.answers, hasLength(1));

        transport.emit(
          _pushFrame(
            payload: _discoveryPayload(tag: tag, pubkey: keyA, remoteSnr: 5.0),
            localSnr: 9.0,
          ),
        );
        transport.emit(
          _pushFrame(
            payload: _discoveryPayload(
              tag: tag,
              pubkey: keyA.sublist(0, 8),
              remoteSnr: 5.0,
            ),
            localSnr: 9.0,
          ),
        );
        await _settle();
        expect(session.answers, hasLength(1));
        expect(session.answers.single.localSnr, 2.75);
        expect(session.answers.single.remoteSnr, 1.5);

        // A prefix-only answer is one node too: a later full-key reply for the
        // same first eight bytes must not add a duplicate.
        transport.emit(
          _pushFrame(
            payload: _discoveryPayload(
              tag: tag,
              pubkey: keyB.sublist(0, 8),
              nodeType: AdvertType.sensor,
            ),
          ),
        );
        await _settle();
        expect(session.answers, hasLength(2));
        transport.emit(
          _pushFrame(
            payload: _discoveryPayload(
              tag: tag,
              pubkey: keyB,
              nodeType: AdvertType.sensor,
            ),
          ),
        );
        await _settle();
        expect(session.answers, hasLength(2));
        expect(session.answers[1].isPrefixOnly, isTrue);

        controller.cancelLoraScan();
        await controller.disconnect();
      },
    );

    test(
      'timeout closes the window without retrying and keeps answers',
      () async {
        final (controller, transport) = await _connected(
          duration: const Duration(milliseconds: 50),
        );
        final session = controller.loraScan;
        await controller.startLoraScan();
        final tag = session.tag!;
        final keyA = _key(1);

        transport.emit(
          _pushFrame(
            payload: _discoveryPayload(tag: tag, pubkey: keyA),
          ),
        );
        await _settle();
        expect(session.answers, hasLength(1));
        expect(session.phase, LoraScanPhase.scanning);

        await Future<void>.delayed(const Duration(milliseconds: 150));
        expect(session.phase, LoraScanPhase.finished);
        expect(session.endedAt, isNotNull);
        expect(session.answers, hasLength(1));
        expect(_controlFrames(transport), 1);

        transport.emit(
          _pushFrame(
            payload: _discoveryPayload(tag: tag, pubkey: _key(80)),
          ),
        );
        await _settle();
        expect(session.answers, hasLength(1));
        await Future<void>.delayed(const Duration(milliseconds: 80));
        expect(session.phase, LoraScanPhase.finished);
        expect(_controlFrames(transport), 1);

        await controller.disconnect();
      },
    );

    test('cancel keeps answers, ignores late replies and scan-again uses a new tag', () async {
      final (controller, transport) = await _connected();
      final session = controller.loraScan;
      final keyA = _key(1);
      final keyB = _key(100);
      final keyC = _key(180);

      await controller.startLoraScan();
      final tag1 = session.tag!;
      transport.emit(
        _pushFrame(
          payload: _discoveryPayload(tag: tag1, pubkey: keyA),
        ),
      );
      await _settle();
      expect(session.answers, hasLength(1));

      controller.cancelLoraScan();
      expect(session.phase, LoraScanPhase.cancelled);
      expect(session.answers, hasLength(1));

      transport.emit(
        _pushFrame(
          payload: _discoveryPayload(tag: tag1, pubkey: keyB),
        ),
      );
      await _settle();
      expect(session.answers, hasLength(1));
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(session.phase, LoraScanPhase.cancelled);

      expect(await controller.startLoraScan(), isTrue);
      final tag2 = session.tag!;
      expect(tag2, isNot(tag1));
      expect(session.answers, isEmpty);
      expect(session.phase, LoraScanPhase.scanning);
      expect(_controlFrames(transport), 2);

      transport.emit(
        _pushFrame(
          payload: _discoveryPayload(tag: tag1, pubkey: keyA),
        ),
      );
      await _settle();
      expect(session.answers, isEmpty);

      transport.emit(
        _pushFrame(
          payload: _discoveryPayload(tag: tag2, pubkey: keyC),
        ),
      );
      await _settle();
      expect(session.answers, hasLength(1));
      expect(session.answers.single.pubkey, keyC);

      controller.cancelLoraScan();
      await controller.disconnect();
    });

    test(
      'a radio error marks the scan failed and nothing retries automatically',
      () async {
        final (controller, transport) = await _connected(ok: false);
        final session = controller.loraScan;

        expect(await controller.startLoraScan(), isFalse);
        expect(session.phase, LoraScanPhase.failed);
        expect(session.error, isNotNull);
        expect(session.endedAt, isNotNull);
        expect(_controlFrames(transport), 1);

        await Future<void>.delayed(const Duration(milliseconds: 120));
        expect(session.phase, LoraScanPhase.failed);
        expect(_controlFrames(transport), 1);

        // Scan again is user-initiated only; nothing sent a second frame above.
        expect(controller.canStartLoraScan, isTrue);
        await controller.disconnect();
      },
    );

    test(
      'requires a connected radio and firmware code 8, and resets on attach',
      () async {
        final detached = RadioController(AppModel());
        expect(detached.canStartLoraScan, isFalse);
        expect(await detached.startLoraScan(), isFalse);
        expect(detached.loraScan.phase, LoraScanPhase.idle);
        expect(detached.loraScan.tag, isNull);

        final oldController = RadioController(AppModel());
        final oldTransport = _scanTransport(firmwareCode: 7);
        await oldController.attach(oldTransport);
        expect(oldController.model.device!.firmwareVersion, 7);
        expect(oldController.canStartLoraScan, isFalse);
        expect(await oldController.startLoraScan(), isFalse);
        expect(oldController.loraScan.phase, LoraScanPhase.idle);
        expect(_controlFrames(oldTransport), 0);
        await oldController.disconnect();
        oldController.loraScan.dispose();

        final controller = RadioController(
          AppModel(),
          loraScanRandom: Random(5),
        );
        final transport = _scanTransport(firmwareCode: 8);
        await controller.attach(transport);
        expect(controller.model.device!.firmwareVersion, 8);
        expect(controller.canStartLoraScan, isTrue);
        expect(await controller.startLoraScan(), isTrue);
        final tag = controller.loraScan.tag!;
        transport.emit(
          _pushFrame(
            payload: _discoveryPayload(tag: tag, pubkey: _key(20)),
          ),
        );
        await _settle();
        expect(controller.loraScan.answers, hasLength(1));

        final secondTransport = _scanTransport(firmwareCode: 14);
        await controller.attach(secondTransport);
        expect(controller.loraScan.phase, LoraScanPhase.idle);
        expect(controller.loraScan.answers, isEmpty);
        expect(controller.loraScan.tag, isNull);
        await controller.disconnect();
        controller.loraScan.dispose();
      },
    );

    test(
      'losing the link aborts an in-flight scan and keeps earlier answers',
      () async {
        final (controller, transport) = await _connected();
        final session = controller.loraScan;
        await controller.startLoraScan();
        final tag = session.tag!;
        transport.emit(
          _pushFrame(
            payload: _discoveryPayload(tag: tag, pubkey: _key(1)),
          ),
        );
        await _settle();
        expect(session.answers, hasLength(1));

        await controller.disconnect();
        expect(session.phase, LoraScanPhase.failed);
        expect(session.error, Strings.loraScanInterrupted);
        expect(session.answers, hasLength(1));
        expect(controller.canStartLoraScan, isFalse);
      },
    );
  });
}
