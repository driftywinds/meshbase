import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/core/app_model.dart';
import 'package:meshbase/core/radio/radio_controller.dart';
import 'package:meshbase/core/strings.dart';
import 'package:meshbase/features/settings/radio_settings_page.dart';
import 'package:meshcore_protocol/meshcore_protocol.dart';

import 'fake_device_location.dart';
import 'map_helpers.dart';
import 'menu_helpers.dart';

const String _key =
    '0102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f20';

Widget _app(Widget home) =>
    MaterialApp(theme: MeshbaseTheme.dark(), home: home);

void _bigScreen(WidgetTester tester) {
  tester.view.physicalSize = const Size(900, 5600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

RadioDevice _device({required int latE6, required int lonE6}) => RadioDevice(
  name: 'Heltec V3',
  firmware: 'v1.19.0',
  nodeName: 'drifty',
  publicKeyHex: _key,
  channelSlots: 8,
  contactCap: 100,
  freqKhz: 867200,
  bwHz: 62500,
  sf: 7,
  cr: 5,
  txPowerDbm: 22,
  batteryMv: 4150,
  storageUsedKb: 128,
  storageTotalKb: 2048,
  pathHashMode: 0,
  latE6: latE6,
  lonE6: lonE6,
);

Future<void> _pumpSettings(
  WidgetTester tester,
  RadioController controller,
  FakeDeviceLocationService service,
) async {
  await tester.pumpWidget(
    _app(
      RadioSettingsPage(
        controller: controller,
        deviceLocation: service,
        mapTileProvider: FakeMapTileProvider(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('location tile shows five-decimal coordinates or Not set', (
    tester,
  ) async {
    _bigScreen(tester);
    final (controller, transport) = await menuRadio();
    await _pumpSettings(tester, controller, FakeDeviceLocationService());
    expect(find.text(Strings.locationRow), findsOneWidget);

    controller.model.updateDevice(_device(latE6: 0, lonE6: 0));
    await tester.pump();
    expect(find.text(Strings.locationNotSet), findsOneWidget);

    controller.model.updateDevice(_device(latE6: 12345678, lonE6: -77001234));
    await tester.pump();

    expect(find.text('12.34568, -77.00123'), findsOneWidget);
    expect(find.text(Strings.locationNotSet), findsNothing);

    controller.model.updateDevice(_device(latE6: 0, lonE6: 0));
    await tester.pump();

    expect(find.text(Strings.locationNotSet), findsOneWidget);
    expect(find.text('12.34568, -77.00123'), findsNothing);
  });

  testWidgets(
    'returning a value from the picker saves through setAdvertLatLon',
    (tester) async {
      _bigScreen(tester);
      final (controller, transport) = await menuRadio();
      controller.model.updateDevice(_device(latE6: 12000000, lonE6: 77000000));
      final service = FakeDeviceLocationService();
      await _pumpSettings(tester, controller, service);

      expect(find.text('12.00000, 77.00000'), findsOneWidget);
      await tester.tap(find.text(Strings.locationRow));
      await tester.pumpAndSettle();

      expect(find.text(Strings.locationPickerTitle), findsOneWidget);
      expect(find.text('12.00000, 77.00000'), findsOneWidget);
      expect(service.calls, 0);
      expect(
        transport.sent.where((Uint8List f) => f[0] == Command.setAdvertLatLon),
        isEmpty,
      );

      await tester.tap(find.byKey(const ValueKey<String>('location-set')));
      await tester.pumpAndSettle();

      final frames = transport.sent
          .where((Uint8List f) => f[0] == Command.setAdvertLatLon)
          .toList();
      expect(frames, hasLength(1));
      expect(
        frames.single,
        Commands.setAdvertLatLon(latE6: 12000000, lonE6: 77000000).encode(),
      );
      expect(find.text(Strings.locationPickerTitle), findsNothing);
      expect(find.text(Strings.changeApplied), findsOneWidget);
    },
  );

  testWidgets(
    'unset advert location opens typed entry empty and applies only after confirm',
    (tester) async {
      _bigScreen(tester);
      final (controller, transport) = await menuRadio();
      controller.model.updateDevice(_device(latE6: 0, lonE6: 0));
      await _pumpSettings(tester, controller, FakeDeviceLocationService());
      expect(find.text(Strings.locationNotSet), findsOneWidget);
      expect(find.text('0.00000, 0.00000'), findsNothing);

      // SELF_INFO reports the advertised position; keep its scripted reply in
      // sync with setAdvertLatLon the way firmware does.
      var advertisedLatE6 = 0;
      var advertisedLonE6 = 0;
      final base = transport.onSend!;
      transport.onSend = (Uint8List frame) {
        if (frame[0] == Command.setAdvertLatLon) {
          final d = ByteData.sublistView(frame);
          advertisedLatE6 = d.getInt32(1, Endian.little);
          advertisedLonE6 = d.getInt32(5, Endian.little);
        }
        base(frame);
      };
      await _pumpSettings(tester, controller, FakeDeviceLocationService());
      // A refreshed self record uses the new radio position.
      controller.model.updateDevice(
        _device(latE6: advertisedLatE6, lonE6: advertisedLonE6),
      );

      await tester.tap(find.text(Strings.locationRow));
      await tester.pumpAndSettle();
      expect(find.text(Strings.locationPickerTitle), findsOneWidget);
      await tester.tap(
        find.byKey(const ValueKey<String>('location-enter-manually')),
      );
      await tester.pumpAndSettle();

      final latitude = tester.widget<TextField>(
        find.byKey(const ValueKey<String>('location-coordinates-latitude')),
      );
      final longitude = tester.widget<TextField>(
        find.byKey(const ValueKey<String>('location-coordinates-longitude')),
      );
      expect(latitude.controller!.text, isEmpty);
      expect(longitude.controller!.text, isEmpty);
      expect(latitude.decoration!.hintText, '—');
      expect(longitude.decoration!.hintText, '—');
      expect(latitude.decoration!.errorText, isNull);
      expect(longitude.decoration!.errorText, isNull);

      await tester.enterText(
        find.byKey(const ValueKey<String>('location-coordinates-latitude')),
        '95',
      );
      await tester.enterText(
        find.byKey(const ValueKey<String>('location-coordinates-longitude')),
        '20',
      );
      await tester.tap(
        find.byKey(const ValueKey<String>('location-coordinates-apply')),
      );
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextField>(
              find.byKey(
                const ValueKey<String>('location-coordinates-latitude'),
              ),
            )
            .decoration!
            .errorText,
        Strings.locationLatitudeHelper,
      );
      expect(
        find.text(Strings.locationManualTitle),
        findsOneWidget,
        reason: 'an invalid coordinate stays in the dialog',
      );

      await tester.enterText(
        find.byKey(const ValueKey<String>('location-coordinates-latitude')),
        '10.5',
      );
      await tester.enterText(
        find.byKey(const ValueKey<String>('location-coordinates-longitude')),
        '20.25',
      );
      await tester.tap(
        find.byKey(const ValueKey<String>('location-coordinates-apply')),
      );
      await tester.pumpAndSettle();
      expect(find.text('10.50000, 20.25000'), findsWidgets);
      expect(
        transport.sent.where((Uint8List f) => f[0] == Command.setAdvertLatLon),
        isEmpty,
        reason: 'the picker still awaits the explicit Set location action',
      );
      await tester.tap(find.byKey(const ValueKey<String>('location-set')));
      await tester.pumpAndSettle();
      expect(
        transport.sent
            .where((Uint8List f) => f[0] == Command.setAdvertLatLon)
            .single,
        Commands.setAdvertLatLon(latE6: 10500000, lonE6: 20250000).encode(),
      );
      expect(find.text(Strings.locationNotSet), findsNothing);
      expect(find.text(Strings.locationPickerTitle), findsNothing);
      // The row reflects SELF_INFO after a refresh; model the refreshed
      // advertised position the radio now reports.
      controller.model.updateDevice(
        _device(latE6: advertisedLatE6, lonE6: advertisedLonE6),
      );
      await tester.pump();
      expect(advertisedLatE6, 10500000);
      expect(advertisedLonE6, 20250000);
      expect(find.text('10.50000, 20.25000'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
    },
  );

  testWidgets('cancelling the picker sends no location command', (
    tester,
  ) async {
    _bigScreen(tester);
    final (controller, transport) = await menuRadio();
    controller.model.updateDevice(_device(latE6: 12000000, lonE6: 77000000));
    final service = FakeDeviceLocationService();
    await _pumpSettings(tester, controller, service);

    await tester.tap(find.text(Strings.locationRow));
    await tester.pumpAndSettle();
    expect(find.text(Strings.locationPickerTitle), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();

    expect(find.text(Strings.locationPickerTitle), findsNothing);
    expect(
      transport.sent.where((Uint8List f) => f[0] == Command.setAdvertLatLon),
      isEmpty,
    );
    expect(find.text('12.00000, 77.00000'), findsOneWidget);
  });
}
