import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meshbase/core/radio/ble_transport.dart';

/// Drives the real [BleMeshcoreTransport] over faked FlutterBluePlus streams
/// so the transport's own listeners and write path are tested without a radio.
class _FakeDevice extends Fake implements BluetoothDevice {
  _FakeDevice(this._services);

  final List<BluetoothService> _services;
  final StreamController<BluetoothConnectionState> connectionStates =
      StreamController<BluetoothConnectionState>.broadcast();

  @override
  Future<List<BluetoothService>> discoverServices({
    bool subscribeToServicesChanged = true,
    int timeout = 15,
  }) async => _services;

  void dispose() {
    unawaited(connectionStates.close());
  }

  @override
  Stream<BluetoothConnectionState> get connectionState =>
      connectionStates.stream;

  @override
  bool get isConnected => true;

  @override
  Future<void> disconnect({
    int timeout = 35,
    bool queue = true,
    int androidDelay = 2000,
  }) async {}

  @override
  Future<void> connect({
    required License license,
    Duration timeout = const Duration(seconds: 35),
    int? mtu = 512,
    bool autoConnect = false,
  }) async {}
}

class _FakeCharacteristic extends Fake implements BluetoothCharacteristic {
  _FakeCharacteristic(this.uuid, this._onWrite);

  @override
  final Guid uuid;
  final Future<void> Function(List<int> value, bool withoutResponse) _onWrite;
  final StreamController<List<int>> received =
      StreamController<List<int>>.broadcast(sync: true);
  bool notifyEnabled = false;

  @override
  Guid get characteristicUuid => uuid;

  @override
  Stream<List<int>> get onValueReceived => received.stream;

  @override
  Future<bool> setNotifyValue(
    bool notify, {
    int timeout = 15,
    bool forceIndications = false,
  }) async {
    notifyEnabled = notify;
    return true;
  }

  @override
  Future<void> write(
    List<int> value, {
    bool withoutResponse = false,
    bool allowLongWrite = false,
    int timeout = 15,
  }) => _onWrite(value, withoutResponse);

  void dispose() {
    unawaited(received.close());
  }
}

class _FakeService extends Fake implements BluetoothService {
  _FakeService(this.characteristics);

  @override
  final List<BluetoothCharacteristic> characteristics;

  @override
  Guid get serviceUuid => meshcoreServiceUuid;
}

class _Opened {
  _Opened(this.transport, this.device, this.rx, this.tx);

  final BleMeshcoreTransport transport;
  final _FakeDevice device;
  final _FakeCharacteristic rx;
  final _FakeCharacteristic tx;
}

Future<_Opened> _open({
  required Future<void> Function(List<int> value, bool withoutResponse) onWrite,
}) async {
  final rx = _FakeCharacteristic(meshcoreRxUuid, onWrite);
  final tx = _FakeCharacteristic(
    meshcoreTxUuid,
    (List<int> value, bool withoutResponse) async {},
  );
  final device = _FakeDevice(<BluetoothService>[
    _FakeService(<BluetoothCharacteristic>[rx, tx]),
  ]);
  // The connector is the test seam; route it to the real connect with this
  // faked device.
  final saved = bleTransportConnector;
  bleTransportConnector = _connect;
  addTearDown(() => bleTransportConnector = saved);
  final transport = await bleTransportConnector(device);
  addTearDown(() {
    rx.dispose();
    tx.dispose();
    device.dispose();
  });
  return _Opened(transport, device, rx, tx);
}

Future<BleMeshcoreTransport> _connect(BluetoothDevice device) =>
    BleMeshcoreTransport.connect(device);

void main() {
  test('the write timeout equals the session response window', () {
    expect(kBleWriteTimeout, const Duration(seconds: 5));
  });

  test('a failed write propagates without requiring a close', () async {
    final opened = await _open(
      onWrite: (List<int> value, bool withoutResponse) async {},
    );
    Object? thrown;
    try {
      await opened.transport.sendWith(
        Uint8List.fromList(<int>[0x01]),
        write: (Uint8List frame) async => throw StateError('gatt write failed'),
      );
    } on Object catch (error) {
      thrown = error;
    }
    expect(thrown, isA<StateError>());
    await opened.transport.close();
  });
  test('a write that never completes times out and closes inbound', () async {
    final opened = await _open(
      onWrite: (List<int> value, bool withoutResponse) async {},
    );
    final done = Completer<void>();
    opened.transport.inbound.listen((_) {}, onDone: done.complete);
    await expectLater(
      opened.transport.sendWith(
        Uint8List.fromList(<int>[0x01]),
        write: (Uint8List frame) => Completer<void>().future,
        timeout: const Duration(milliseconds: 20),
      ),
      throwsA(isA<TimeoutException>()),
    );
    await done.future.timeout(const Duration(seconds: 1));
    await opened.transport.close();
  });
  test(
    'an error on notifications closes inbound and cancels the listen',
    () async {
      final opened = await _open(
        onWrite: (List<int> value, bool withoutResponse) async {},
      );
      final done = Completer<void>();
      opened.transport.inbound.listen((_) {}, onDone: done.complete);
      opened.tx.received.add(List<int>.filled(4, 0x22));
      opened.tx.received.addError(StateError('adapter off'));
      await done.future.timeout(const Duration(seconds: 1));
      expect(opened.tx.received.hasListener, isFalse);
      await opened.transport.close();
    },
  );

  test(
    'an error on connection state closes inbound and cancels the listen',
    () async {
      final opened = await _open(
        onWrite: (List<int> value, bool withoutResponse) async {},
      );
      final done = Completer<void>();
      opened.transport.inbound.listen((_) {}, onDone: done.complete);
      opened.device.connectionStates.addError(StateError('revoked'));
      await done.future.timeout(const Duration(seconds: 1));
      expect(opened.device.connectionStates.hasListener, isFalse);
      await opened.transport.close();
    },
  );
}
