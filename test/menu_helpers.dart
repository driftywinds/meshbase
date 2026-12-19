import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meshbase/core/admin_passwords.dart';
import 'package:meshbase/core/app_model.dart';
import 'package:meshbase/core/app_store.dart';
import 'package:meshbase/core/radio/radio_controller.dart';
import 'package:meshbase/core/secure_display.dart';
import 'package:meshcore_protocol/meshcore_protocol.dart';
import 'package:meshcore_protocol/testing.dart';

import 'radio_controller_test.dart' show contactFrame, scriptedTransport;

/// Answers the secure-display channel like a phone with a confirmed screen
/// lock. Returns the calls so a test can assert FLAG_SECURE was requested.
List<MethodCall> mockSecureDisplay({bool authenticated = true}) {
  final calls = <MethodCall>[];
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(SecureDisplay.channel, (
    MethodCall call,
  ) async {
    calls.add(call);
    if (call.method == 'authenticate') return authenticated;
    return null;
  });
  addTearDown(
    () => messenger.setMockMethodCallHandler(SecureDisplay.channel, null),
  );
  return calls;
}

List<int> le32(int value) => <int>[
  value & 0xFF,
  (value >> 8) & 0xFF,
  (value >> 16) & 0xFF,
  (value >> 24) & 0xFF,
];

List<int> le16(int value) => <int>[value & 0xFF, (value >> 8) & 0xFF];

/// Test double for the Keystore-backed store used on Android.
final class MemoryAdminPasswordStore implements AdminPasswordStore {
  final Map<String, String> values = <String, String>{};

  @override
  Future<String?> read(String publicKeyHex) async => values[publicKeyHex];

  @override
  Future<void> write(String publicKeyHex, String password) async {
    values[publicKeyHex] = password;
  }

  @override
  Future<void> delete(String publicKeyHex) async {
    values.remove(publicKeyHex);
  }
}

/// A connected controller whose radio answers every write and read used by
/// the menu actions: the scripted handshake, plus success replies with the
/// small response shapes those actions wait for.
Future<(RadioController, FakeTransport)> menuRadio({
  AdminPasswordStore? passwords,
  AppStore? store,
  int firmwareCode = 14,
  int maxChannels = 1,
  int clockSeconds = 1700000000,
  Future<MeshcoreTransport> Function(String radioId)? reconnect,
}) async {
  final controller = RadioController(
    AppModel(),
    store: store,
    passwords: passwords ?? MemoryAdminPasswordStore(),
    reconnect: reconnect,
  );
  final transport = scriptedTransport(
    firmwareCode: firmwareCode,
    maxChannels: maxChannels,
  );
  final base = transport.onSend!;
  var statsCalls = 0;
  transport.onSend = (Uint8List frame) {
    switch (frame[0]) {
      case Command.setRadioParams:
      case Command.setTxPower:
      case Command.setAdvertName:
      case Command.setAdvertLatLon:
      case Command.sendSelfAdvert:
      case Command.setPathHashMode:
      case Command.setDefaultFloodScope:
      case Command.setFloodScopeKey:
      case Command.setAutoAddConfig:
      case Command.setOtherParams:
      case Command.setTuningParams:
      case Command.setPin:
      case Command.shareContact:
      case Command.importContact:
      case Command.resetPath:
      case Command.removeContact:
      case Command.addUpdateContact:
      case Command.setChannel:
      case Command.logout:
      case Command.setDeviceTime:
      case Command.sendRawData:
      case Command.sendRawPacket:
      case Command.sendControlData:
        transport.emit(<int>[0x00]);
      case Command.getDeviceTime:
        transport.emit(<int>[PacketCode.currentTime, ...le32(clockSeconds)]);
      case Command.getAutoAddConfig:
        transport.emit(<int>[PacketCode.autoAddConfig, 0x1F, 3]);
      case Command.getTuningParams:
        transport.emit(<int>[
          PacketCode.tuningParams,
          ...le32(500),
          ...le32(1500),
        ]);
      case Command.getDefaultFloodScope:
        transport.emit(<int>[PacketCode.defaultFloodScope]);
      case Command.getAllowedRepeatFreq:
        transport.emit(<int>[
          PacketCode.allowedRepeatFreq,
          ...le32(433000),
          ...le32(433000),
        ]);
      case Command.getContactByKey:
        transport.emit(contactFrame());
      case Command.getAdvertPath:
        transport.emit(<int>[PacketCode.advertPath, ...le32(1700000000), 0]);
      case Command.exportContact:
        transport.emit(<int>[PacketCode.exportContact, 1, 2, 3, 4]);
      case Command.exportPrivateKey:
        transport.emit(<int>[PacketCode.disabled]);
      case Command.importPrivateKey:
        transport.emit(<int>[PacketCode.disabled]);
      case Command.sendStatusReq:
        final prefix = frame.sublist(1, 7);
        transport.emit(<int>[0x06, 0, ...le32(0x55), ...le32(1000)]);
        transport.emit(<int>[
          PushCode.statusResponse,
          0,
          ...prefix,
          ...'ok'.codeUnits,
        ]);
      case Command.sendLogin:
        final prefix = frame.sublist(1, 7);
        transport.emit(<int>[0x06, 0, ...le32(0x55), ...le32(1000)]);
        transport.emit(<int>[
          PushCode.loginSuccess,
          1,
          ...prefix,
          ...le32(0),
          1,
          1,
        ]);
      case Command.sendBinaryReq:
      case Command.sendAnonReq:
        transport.emit(<int>[0x06, 0, ...le32(0x55), ...le32(1000)]);
        Future<void>.delayed(const Duration(milliseconds: 10), () {
          transport.emit(<int>[
            PushCode.binaryResponse,
            0,
            ...le32(0x55),
            ...'pong'.codeUnits,
          ]);
        });
      case Command.sendPathDiscoveryReq:
        final prefix = frame.sublist(2, 8);
        transport.emit(<int>[0x06, 0, ...le32(0x55), ...le32(1000)]);
        transport.emit(<int>[
          PushCode.pathDiscoveryResponse,
          0,
          ...prefix,
          0x02,
          0x11,
          0x22,
          0x00,
        ]);
      case Command.sendTelemetryRequest:
        if (frame.length == 4) {
          transport.emit(<int>[
            PushCode.telemetryResponse,
            0,
            ...List<int>.generate(6, (int i) => 0x10 + i),
            1,
            116,
            0x01,
            0xA4,
          ]);
        } else {
          final prefix = frame.sublist(4, 10);
          transport.emit(<int>[0x06, 0, ...le32(0x55), ...le32(1000)]);
          transport.emit(<int>[
            PushCode.telemetryResponse,
            0,
            ...prefix,
            1,
            116,
            0x01,
            0xA4,
          ]);
        }
      case Command.getStats:
        statsCalls++;
        if (frame[1] == 0) {
          transport.emit(<int>[
            PacketCode.stats,
            0,
            ...le16(4100),
            ...le32(3600),
            ...le16(0),
            0,
          ]);
        } else if (frame[1] == 1) {
          transport.emit(<int>[
            PacketCode.stats,
            1,
            ...le16(0xFFF0),
            0xBE,
            0xF4,
            ...le32(10),
            ...le32(20),
          ]);
        } else {
          transport.emit(<int>[
            PacketCode.stats,
            2,
            ...le32(statsCalls),
            ...le32(22),
            ...le32(33),
            ...le32(44),
            ...le32(55),
            ...le32(66),
            ...le32(77),
          ]);
        }
      case Command.getCustomVars:
        transport.emit(<int>[
          PacketCode.customVars,
          ...'gps:1,gps_interval:30'.codeUnits,
        ]);
      case Command.reboot:
      case Command.factoryReset:
        // Send-only: the firmware never answers before restarting.
        break;
      default:
        base(frame);
    }
  };
  await controller.attach(transport);
  return (controller, transport);
}
