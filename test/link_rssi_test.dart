import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meshbase/core/app_model.dart';
import 'package:meshbase/core/radio/ble_transport.dart';
import 'package:meshbase/core/radio/link_rssi.dart';
import 'package:meshbase/core/radio/radio_controller.dart';
import 'package:meshbase/core/strings.dart';
import 'package:meshbase/features/tools/signal_info.dart';

import 'fake_rssi_transport.dart';
import 'radio_controller_test.dart' show scriptedTransport;

/// Compile-time proof that the real BLE transport advertises the RSSI seam.
LinkRssiSource _bleAsRssiSource(BleMeshcoreTransport transport) => transport;

void main() {
  test('the BLE transport implements the phone-side RSSI capability', () {
    expect(
      _bleAsRssiSource,
      isA<LinkRssiSource Function(BleMeshcoreTransport)>(),
    );
  });

  group('readConnectedBleRssi', () {
    test('returns the measured dBm from the connected peripheral', () async {
      var calls = 0;
      final reading = await readConnectedBleRssi(
        isConnected: true,
        readRssi: () async {
          calls++;
          return -62;
        },
      );

      expect(reading.status, LinkRssiStatus.available);
      expect(reading.isAvailable, isTrue);
      expect(reading.dbm, -62);
      expect(calls, 1);
    });

    test('does not ask a disconnected device and invents no value', () async {
      var calls = 0;
      final reading = await readConnectedBleRssi(
        isConnected: false,
        readRssi: () async {
          calls++;
          return -40;
        },
      );

      expect(reading.status, LinkRssiStatus.disconnected);
      expect(reading.dbm, isNull);
      expect(calls, 0);
    });

    test('maps FlutterBluePlus deviceIsDisconnected to disconnected', () async {
      final reading = await readConnectedBleRssi(
        isConnected: true,
        readRssi: () => Future<int>.error(
          FlutterBluePlusException(
            ErrorPlatform.fbp,
            'readRssi',
            FbpErrorCode.deviceIsDisconnected.index,
            'device is not connected',
          ),
        ),
      );

      expect(reading.status, LinkRssiStatus.disconnected);
      expect(reading.dbm, isNull);
    });

    test('maps stack failures and timeouts to error, never a value', () async {
      final failures = <Object>[
        TimeoutException('readRssi timed out'),
        FlutterBluePlusException(
          ErrorPlatform.fbp,
          'readRssi',
          FbpErrorCode.timeout.index,
          'timeout',
        ),
        FlutterBluePlusException(
          ErrorPlatform.fbp,
          'readRssi',
          FbpErrorCode.adapterIsOff.index,
          'adapter is off',
        ),
        StateError('GATT busy'),
      ];
      for (final failure in failures) {
        final reading = await readConnectedBleRssi(
          isConnected: true,
          readRssi: () => Future<int>.error(failure),
        );

        expect(
          reading.status,
          LinkRssiStatus.error,
          reason: 'failure: $failure',
        );
        expect(reading.dbm, isNull);
      }
    });

    test('maps a missing platform API to unsupported', () async {
      final failures = <Object>[
        MissingPluginException('no Bluetooth plugin'),
        UnimplementedError('readRssi is not implemented'),
        UnsupportedError('readRssi is not supported'),
      ];
      for (final failure in failures) {
        final reading = await readConnectedBleRssi(
          isConnected: true,
          readRssi: () => Future<int>.error(failure),
        );

        expect(
          reading.status,
          LinkRssiStatus.unsupported,
          reason: 'failure: $failure',
        );
        expect(reading.dbm, isNull);
      }
    });
  });

  group('RadioController.readLinkRssi', () {
    test(
      'reports unsupported for a transport without the capability',
      () async {
        final controller = RadioController(AppModel());
        final transport = scriptedTransport();
        await controller.attach(transport);

        final reading = await controller.readLinkRssi();

        expect(reading.status, LinkRssiStatus.unsupported);
        expect(reading.isAvailable, isFalse);
        expect(reading.dbm, isNull);
        await controller.disconnect();
      },
    );

    test('reports disconnected before a radio is attached', () async {
      final reading = await RadioController(AppModel()).readLinkRssi();

      expect(reading.status, LinkRssiStatus.disconnected);
      expect(reading.dbm, isNull);
    });

    test('returns the connected fake provider measurement', () async {
      final controller = RadioController(AppModel());
      final inner = scriptedTransport();
      final transport = FakeRssiTransport(
        inner,
        onReadLinkRssi: () async => const LinkRssiReading.available(-52),
      );
      await controller.attach(transport);

      final reading = await controller.readLinkRssi();

      expect(reading.status, LinkRssiStatus.available);
      expect(reading.dbm, -52);
      expect(transport.reads, 1);
      await controller.disconnect();
    });

    test('maps a throwing provider to error instead of propagating', () async {
      final controller = RadioController(AppModel());
      final inner = scriptedTransport();
      final transport = FakeRssiTransport(
        inner,
        onReadLinkRssi: () async => throw StateError('GATT busy'),
      );
      await controller.attach(transport);

      final reading = await controller.readLinkRssi();

      expect(reading.status, LinkRssiStatus.error);
      expect(reading.dbm, isNull);
      expect(transport.reads, 1);
      await controller.disconnect();
    });

    test('passes an explicit unavailable reading through unchanged', () async {
      final controller = RadioController(AppModel());
      final inner = scriptedTransport();
      final transport = FakeRssiTransport(
        inner,
        onReadLinkRssi: () async =>
            const LinkRssiReading.unavailable(LinkRssiStatus.unsupported),
      );
      await controller.attach(transport);

      final reading = await controller.readLinkRssi();

      expect(reading.status, LinkRssiStatus.unsupported);
      expect(reading.dbm, isNull);
      await controller.disconnect();
    });

    test(
      'disconnect stops reads and discards a late in-flight answer',
      () async {
        final controller = RadioController(AppModel());
        final inner = scriptedTransport();
        final pending = Completer<LinkRssiReading>();
        final transport = FakeRssiTransport(
          inner,
          onReadLinkRssi: () => pending.future,
        );
        await controller.attach(transport);

        final reading = controller.readLinkRssi();
        await Future<void>.delayed(Duration.zero);
        expect(transport.reads, 1);

        await controller.disconnect();
        expect(
          (await controller.readLinkRssi()).status,
          LinkRssiStatus.disconnected,
        );
        expect(transport.reads, 1);

        pending.complete(const LinkRssiReading.available(-45));
        final stale = await reading;
        expect(stale.status, LinkRssiStatus.disconnected);
        expect(stale.dbm, isNull);
      },
    );
  });

  group('qualitative BLE RSSI bars', () {
    test('maps dBm thresholds to four bars', () {
      expect(bleRssiBars(-60), 4);
      expect(bleRssiBars(-61), 3);
      expect(bleRssiBars(-70), 3);
      expect(bleRssiBars(-71), 2);
      expect(bleRssiBars(-80), 2);
      expect(bleRssiBars(-81), 1);
      expect(bleRssiBars(-100), 1);
    });

    test('names the bars qualitatively', () {
      expect(
        <String>[
          for (var bars = 1; bars <= 4; bars++) strings.signalBleQuality(bars),
        ],
        <String>['Weak', 'Fair', 'Good', 'Strong'],
      );
    });
  });
}
