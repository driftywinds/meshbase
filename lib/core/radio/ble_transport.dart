import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:meshcore_protocol/meshcore_protocol.dart';
import 'package:permission_handler/permission_handler.dart';

import 'link_rssi.dart';

/// The BLE service and characteristics a MeshCore companion radio exposes.
///
/// Source: `docs/companion_protocol.md` "BLE Connection" in
/// `meshcore-dev/MeshCore` at `companion-v1.19.0`. One host frame per write
/// and per notification: there is no length prefix, so the transport hands
/// each notification through unchanged.
final Guid meshcoreServiceUuid = Guid('6E400001-B5A3-F393-E0A9-E50E24DCCA9E');
final Guid meshcoreRxUuid = Guid('6E400002-B5A3-F393-E0A9-E50E24DCCA9E');
final Guid meshcoreTxUuid = Guid('6E400003-B5A3-F393-E0A9-E50E24DCCA9E');

/// A radio found while scanning.
class DiscoveredRadio {
  const DiscoveredRadio({
    required this.id,
    required this.name,
    required this.device,
  });

  final String id;
  final String name;
  final BluetoothDevice device;
}

/// Discovery and connection, behind an interface so the onboarding UI can be
/// tested without Bluetooth hardware.
abstract interface class RadioScanner {
  /// Asks for the Bluetooth permissions the platform needs. Returns false
  /// when the user refuses them.
  Future<bool> requestPermissions();

  /// Turns the phone's Bluetooth adapter on when it is off. Android shows
  /// its own confirmation; returns false when the user refuses or the
  /// adapter cannot be enabled.
  Future<bool> ensureBluetoothOn();

  /// Devices found by the current scan.
  Stream<List<DiscoveredRadio>> get results;

  /// Starts a scan filtered to the MeshCore service.
  Future<void> start();

  /// Stops the scan.
  Future<void> stop();

  /// Connects, discovers the characteristics and enables notifications.
  Future<MeshcoreTransport> connect(DiscoveredRadio radio);
}

class BleRadioScanner implements RadioScanner {
  static const MethodChannel _linkChannel = MethodChannel(
    'com.dw.meshbase/link',
  );

  Future<bool> _needsLegacyLocation() async {
    try {
      final sdk = await _linkChannel.invokeMethod<int>('androidSdk');
      return sdk != null && sdk <= 30;
    } on Object {
      return false;
    }
  }

  @override
  Future<bool> requestPermissions() async {
    final scan = await Permission.bluetoothScan.request();
    final connect = await Permission.bluetoothConnect.request();
    // The keepalive service's ongoing notification needs this on Android 13+;
    // scanning works without it, so a denial is not fatal.
    await Permission.notification.request();
    if (scan.isGranted && connect.isGranted) return true;
    // Android 11 and below have no BLUETOOTH_SCAN/CONNECT permissions; a
    // scan needs location instead. On Android 12+ a denied Bluetooth grant
    // is final: asking for location there was unrelated and reported success
    // when the scan could never work.
    if (!await _needsLegacyLocation()) return false;
    final location = await Permission.locationWhenInUse.request();
    return location.isGranted;
  }

  @override
  Future<bool> ensureBluetoothOn() async {
    try {
      if (FlutterBluePlus.adapterStateNow != BluetoothAdapterState.on) {
        await FlutterBluePlus.turnOn(timeout: 30);
      }
      if (FlutterBluePlus.adapterStateNow != BluetoothAdapterState.on) {
        await FlutterBluePlus.adapterState
            .where(
              (BluetoothAdapterState state) =>
                  state == BluetoothAdapterState.on,
            )
            .first
            .timeout(const Duration(seconds: 10));
      }
      return FlutterBluePlus.adapterStateNow == BluetoothAdapterState.on;
    } on Object {
      return false;
    }
  }

  @override
  Stream<List<DiscoveredRadio>> get results =>
      FlutterBluePlus.scanResults.map((List<ScanResult> results) {
        final out = <DiscoveredRadio>[];
        for (final result in results) {
          final device = result.device;
          final name = device.platformName.isNotEmpty
              ? device.platformName
              : device.advName;
          out.add(
            DiscoveredRadio(
              id: device.remoteId.toString(),
              name: name.isEmpty ? 'MeshCore radio' : name,
              device: device,
            ),
          );
        }
        return out;
      });

  @override
  Future<void> start() async {
    await FlutterBluePlus.startScan(
      withServices: <Guid>[meshcoreServiceUuid],
      timeout: const Duration(seconds: 10),
    );
  }

  @override
  Future<void> stop() => FlutterBluePlus.stopScan();

  @override
  Future<MeshcoreTransport> connect(DiscoveredRadio radio) =>
      BleMeshcoreTransport.connect(radio.device);
}

/// Reads the connected device's RSSI through an already-granted Bluetooth
/// connection and maps every outcome to an explicit [LinkRssiReading].
///
/// [readRssi] is FlutterBluePlus `BluetoothDevice.readRssi` in production.
/// That API needs no permission beyond the Bluetooth connect grant the app
/// already asks for. A disconnected link is not asked at all; a stack error
/// or timeout is [LinkRssiStatus.error], and a platform without the API is
/// [LinkRssiStatus.unsupported]. No value is substituted on failure.
Future<LinkRssiReading> readConnectedBleRssi({
  required bool isConnected,
  required Future<int> Function() readRssi,
}) async {
  if (!isConnected) {
    return const LinkRssiReading.unavailable(LinkRssiStatus.disconnected);
  }
  try {
    return LinkRssiReading.available(await readRssi());
  } on FlutterBluePlusException catch (error) {
    if (error.code == FbpErrorCode.deviceIsDisconnected.index) {
      return const LinkRssiReading.unavailable(LinkRssiStatus.disconnected);
    }
    return const LinkRssiReading.unavailable(LinkRssiStatus.error);
  } on MissingPluginException {
    return const LinkRssiReading.unavailable(LinkRssiStatus.unsupported);
  } on UnimplementedError {
    return const LinkRssiReading.unavailable(LinkRssiStatus.unsupported);
  } on UnsupportedError {
    return const LinkRssiReading.unavailable(LinkRssiStatus.unsupported);
  } on Object {
    return const LinkRssiReading.unavailable(LinkRssiStatus.error);
  }
}

/// [MeshcoreTransport] over the BLE GATT link.
///
/// Connect sequence: GATT connect with MTU 512, discover the MeshCore
/// service, find RX/TX, subscribe to TX notifications, then write to RX with
/// response (the protocol document recommends write-with-response).
final class BleMeshcoreTransport implements MeshcoreTransport, LinkRssiSource {
  BleMeshcoreTransport._(this._device, this._rx);

  final BluetoothDevice _device;
  final BluetoothCharacteristic _rx;
  final StreamController<Uint8List> _inbound =
      StreamController<Uint8List>.broadcast(sync: true);
  StreamSubscription<List<int>>? _notifications;
  StreamSubscription<BluetoothConnectionState>? _connection;
  bool _closed = false;

  static Future<BleMeshcoreTransport> connect(BluetoothDevice device) async {
    await device.connect(
      license: License.nonprofit,
      // A first-time connection waits for Android's pairing dialog; the
      // default timeout is too short for someone typing the radio's PIN.
      timeout: const Duration(seconds: 60),
      mtu: 512,
    );

    BleMeshcoreTransport? transport;
    try {
      final services = await device.discoverServices();
      BluetoothService? service;
      for (final candidate in services) {
        if (candidate.serviceUuid == meshcoreServiceUuid) service = candidate;
      }
      if (service == null) {
        throw StateError(
          'This device does not offer the MeshCore service '
          '${meshcoreServiceUuid.toString()}; is it running companion firmware?',
        );
      }

      BluetoothCharacteristic? rx;
      BluetoothCharacteristic? tx;
      for (final characteristic in service.characteristics) {
        if (characteristic.characteristicUuid == meshcoreRxUuid) {
          rx = characteristic;
        }
        if (characteristic.characteristicUuid == meshcoreTxUuid) {
          tx = characteristic;
        }
      }
      if (rx == null || tx == null) {
        throw StateError(
          'MeshCore service found but RX/TX characteristics are missing',
        );
      }

      final opened = BleMeshcoreTransport._(device, rx);
      transport = opened;
      opened._notifications = tx.onValueReceived.listen((List<int> value) {
        if (!opened._inbound.isClosed) {
          opened._inbound.add(Uint8List.fromList(value));
        }
      });
      opened._connection = device.connectionState.listen((
        BluetoothConnectionState state,
      ) {
        if (state == BluetoothConnectionState.disconnected &&
            !opened._inbound.isClosed) {
          opened._inbound.close();
        }
      });
      await tx.setNotifyValue(true);
      return opened;
    } on Object {
      // A failure after the GATT connect must not leave the device connected
      // or its two stream subscriptions alive.
      if (transport != null) {
        await transport.close();
      } else if (device.isConnected) {
        await device.disconnect();
      }
      rethrow;
    }
  }

  @override
  Stream<Uint8List> get inbound => _inbound.stream;

  @override
  Future<void> send(Uint8List frame) async {
    await _rx.write(frame, withoutResponse: false);
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    await _notifications?.cancel();
    await _connection?.cancel();
    if (_device.isConnected) {
      await _device.disconnect();
    }
    if (!_inbound.isClosed) await _inbound.close();
  }

  @override
  String get description => 'BLE ${_device.remoteId}';

  /// FlutterBluePlus reads the RSSI of the connected peripheral. The result
  /// is a phone↔radio Bluetooth measurement only; there is no LoRa RF claim
  /// in it. This never asks for another permission.
  @override
  Future<LinkRssiReading> readLinkRssi() => readConnectedBleRssi(
    isConnected: !_closed && _device.isConnected,
    readRssi: () => _device.readRssi(timeout: 5),
  );
}
