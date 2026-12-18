import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:meshbase/core/radio/radio_controller.dart';
import 'package:meshbase/core/radio/radio_presets.dart';
import 'package:meshcore_protocol/meshcore_protocol.dart';
import 'package:meshcore_protocol/testing.dart';

import 'menu_helpers.dart';
import 'radio_controller_test.dart' show batteryFrame, deviceInfoFrame;

int _u32(Uint8List b, int o) =>
    b[o] | (b[o + 1] << 8) | (b[o + 2] << 16) | (b[o + 3] << 24);

List<int> _selfInfoFrame({
  required int freqKhz,
  required int bwHz,
  required int sf,
  required int cr,
  required String nodeName,
}) => <int>[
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
  ...le32(freqKhz),
  ...le32(bwHz),
  sf,
  cr,
  ...utf8.encode(nodeName),
];

/// A scripted radio whose reported self state follows accepted writes, so a
/// read-back can verify (or contradict) what the preset asked for.
class _RadioState {
  int freqKhz = 867200;
  int bwHz = 62500;
  int sf = 7;
  int cr = 5;
  int pathHashMode = 1;
  String nodeName = 'drifty';
  int radioParamFrames = 0;
  int pathHashFrames = 0;
  bool failRadioWrite = false;
  bool failReadback = false;
  bool failPathHashWrite = false;

  void install(FakeTransport transport, {int firmwareCode = 14}) {
    final base = transport.onSend!;
    transport.onSend = (Uint8List frame) {
      switch (frame[0]) {
        case Command.appStart:
          if (failReadback) {
            transport.emit(<int>[0x01, ErrorCode.unsupportedCommand]);
          } else {
            transport.emit(
              _selfInfoFrame(
                freqKhz: freqKhz,
                bwHz: bwHz,
                sf: sf,
                cr: cr,
                nodeName: nodeName,
              ),
            );
          }
        case Command.deviceQuery:
          transport.emit(
            deviceInfoFrame(
              maxContactsRaw: 50,
              maxChannels: 8,
              firmwareCode: firmwareCode,
              pathHashMode: pathHashMode,
            ),
          );
        case Command.getBattery:
          transport.emit(batteryFrame());
        case Command.setRadioParams:
          radioParamFrames++;
          if (failRadioWrite) {
            transport.emit(<int>[0x01, ErrorCode.illegalArgument]);
          } else {
            freqKhz = _u32(frame, 1);
            bwHz = _u32(frame, 5);
            sf = frame[9];
            cr = frame[10];
            transport.emit(<int>[0x00]);
          }
        case Command.setPathHashMode:
          pathHashFrames++;
          if (failPathHashWrite) {
            transport.emit(<int>[0x01, ErrorCode.illegalArgument]);
          } else {
            pathHashMode = frame[2];
            transport.emit(<int>[0x00]);
          }
        default:
          base(frame);
      }
    };
  }
}

void main() {
  const presets = MeshcoreDocsRadioPresetSource.starterPresets;
  final australia = presets[0];
  final newZealand = presets[1];

  test('applies Australia with one frame and verifies the read-back', () async {
    final (controller, transport) = await menuRadio(maxChannels: 8);
    final radio = _RadioState()..install(transport);

    final outcome = await controller.applyRadioPreset(australia);

    expect(outcome, RadioPresetApplyOutcome.applied);
    expect(radio.radioParamFrames, 1);
    expect(radio.pathHashFrames, 0);
    expect(radio.freqKhz, 916575);
    expect(radio.bwHz, 62500);
    expect(radio.sf, 7);
    expect(radio.cr, 7);
    final device = controller.model.device!;
    expect(device.freqKhz, 916575);
    expect(device.bwHz, 62500);
    expect(device.sf, 7);
    expect(device.cr, 7);
    expect(device.pathHashMode, 1);
    expect(
      transport.sent
          .where((Uint8List f) => f[0] == Command.setRadioParams)
          .single,
      Commands.setRadioParams(
        freqKhz: 916575,
        bandwidthHz: 62500,
        spreadingFactor: 7,
        codingRate: 7,
        repeat: false,
      ).encode(),
    );
  });

  test(
    'applies the New Zealand path hash only when firmware supports it',
    () async {
      final (controller, transport) = await menuRadio(maxChannels: 8);
      final radio = _RadioState()
        ..pathHashMode = 0
        ..install(transport);

      final outcome = await controller.applyRadioPreset(newZealand);

      expect(outcome, RadioPresetApplyOutcome.applied);
      expect(radio.radioParamFrames, 1);
      expect(radio.pathHashFrames, 1);
      expect(radio.pathHashMode, 1);
      expect(controller.model.device!.pathHashMode, 1);
      expect(
        transport.sent
            .where((Uint8List f) => f[0] == Command.setPathHashMode)
            .single,
        Commands.setPathHashMode(1).encode(),
      );
    },
  );

  test(
    'leaves path hash alone on firmware that predates the command',
    () async {
      final (controller, transport) = await menuRadio(
        maxChannels: 8,
        firmwareCode: 9,
      );
      final radio = _RadioState()..install(transport, firmwareCode: 9);
      radio.pathHashMode = 0;

      final outcome = await controller.applyRadioPreset(newZealand);

      expect(outcome, RadioPresetApplyOutcome.pathHashUnsupported);
      expect(radio.radioParamFrames, 1);
      expect(radio.pathHashFrames, 0);
      expect(
        transport.sent.where((Uint8List f) => f[0] == Command.setPathHashMode),
        isEmpty,
      );
      expect(controller.model.device!.freqKhz, 917375);
      expect(controller.model.device!.pathHashMode, 0);
    },
  );

  test(
    'an error response is read back, reported as mismatch and not retried',
    () async {
      final (controller, transport) = await menuRadio(maxChannels: 8);
      final radio = _RadioState()
        ..failRadioWrite = true
        ..install(transport);

      final outcome = await controller.applyRadioPreset(australia);

      expect(outcome, RadioPresetApplyOutcome.parametersMismatch);
      expect(radio.radioParamFrames, 1);
      expect(radio.pathHashFrames, 0);
      expect(controller.model.device!.freqKhz, 867200);
      expect(radio.freqKhz, 867200);
    },
  );

  test(
    'a failed read-back is reported as unconfirmed and never retried',
    () async {
      final (controller, transport) = await menuRadio(maxChannels: 8);
      final radio = _RadioState()
        ..failReadback = true
        ..install(transport);

      final outcome = await controller.applyRadioPreset(australia);

      expect(outcome, RadioPresetApplyOutcome.parametersUnconfirmed);
      expect(radio.radioParamFrames, 1);
      // The write was accepted by the scripted radio, but no read-back could
      // confirm it; the outcome says so instead of claiming success.
      expect(radio.freqKhz, 916575);
      expect(radio.pathHashFrames, 0);
    },
  );

  test('a failed path-hash write is partial and never retried', () async {
    final (controller, transport) = await menuRadio(maxChannels: 8);
    final radio = _RadioState()
      ..pathHashMode = 0
      ..failPathHashWrite = true
      ..install(transport);

    final outcome = await controller.applyRadioPreset(newZealand);

    expect(outcome, RadioPresetApplyOutcome.pathHashUnconfirmed);
    expect(radio.radioParamFrames, 1);
    expect(radio.pathHashFrames, 1);
    expect(radio.freqKhz, 917375);
    expect(radio.pathHashMode, 0);
    expect(controller.model.device!.freqKhz, 917375);
    expect(controller.model.device!.pathHashMode, 0);
  });

  test('an already matching path hash is not written again', () async {
    final (controller, transport) = await menuRadio(maxChannels: 8);
    final radio = _RadioState()
      ..pathHashMode = 1
      ..install(transport);

    final outcome = await controller.applyRadioPreset(newZealand);

    expect(outcome, RadioPresetApplyOutcome.applied);
    expect(radio.radioParamFrames, 1);
    expect(radio.pathHashFrames, 0);
  });
}
