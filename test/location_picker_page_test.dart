import 'dart:async';

import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/core/location/coordinates.dart';
import 'package:meshbase/core/location/device_location.dart';
import 'package:meshbase/core/strings.dart';
import 'package:meshbase/features/map/location_picker_page.dart';

import 'fake_device_location.dart';
import 'map_helpers.dart';

Widget _app(Widget home, {Brightness brightness = Brightness.dark}) =>
    MaterialApp(
      theme: brightness == Brightness.dark
          ? MeshbaseTheme.dark()
          : MeshbaseTheme.light(),
      home: home,
    );

void _phoneSize(WidgetTester tester) {
  tester.view.physicalSize = const Size(400, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> _pumpPicker(
  WidgetTester tester, {
  required FakeDeviceLocationService service,
  LatLng? initial,
  MapController? mapController,
  Brightness brightness = Brightness.dark,
}) async {
  await tester.pumpWidget(
    _app(
      LocationPickerPage(
        service: service,
        initialLocation: initial,
        tileProvider: FakeMapTileProvider(),
        mapController: mapController,
      ),
      brightness: brightness,
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tapKey(WidgetTester tester, String key) async {
  await tester.tap(find.byKey(ValueKey<String>(key)));
  await tester.pumpAndSettle();
}

Finder _marker(String key) => find.byKey(ValueKey<String>(key));

void main() {
  for (final size in [const Size(640, 320), const Size(320, 568)]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('picker keeps map and controls usable at $size and $scale', (
        tester,
      ) async {
        _phoneSize(tester);
        tester.view.physicalSize = size;
        await tester.pumpWidget(
          _app(
            Builder(
              builder: (context) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  textScaler: TextScaler.linear(scale),
                  padding: const EdgeInsets.only(bottom: 24),
                ),
                child: LocationPickerPage(
                  service: FakeDeviceLocationService(),
                  tileProvider: FakeMapTileProvider(),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(
          tester.getSize(find.byType(FlutterMap)).height,
          greaterThanOrEqualTo(96),
        );
        expect(
          tester.getTopLeft(_marker('location-enter-manually')).dy -
              tester.getBottomLeft(_marker('location-use-current')).dy,
          greaterThanOrEqualTo(12),
        );
        expect(
          tester.getTopLeft(_marker('location-set')).dy -
              tester.getBottomLeft(_marker('location-enter-manually')).dy,
          greaterThanOrEqualTo(12),
        );
        for (final key in [
          'location-use-current',
          'location-enter-manually',
          'location-set',
        ]) {
          final button = _marker(key);
          await tester.ensureVisible(button);
          await tester.pumpAndSettle();
          expect(button.hitTestable(), findsOneWidget);
        }
      });
    }
  }

  for (final choice in ['tap', 'pan', 'manual']) {
    testWidgets('late device fix respects a newer $choice', (tester) async {
      _phoneSize(tester);
      final controller = MapController();
      addTearDown(controller.dispose);
      final pending = Completer<DeviceLocationResult>();
      final service = FakeDeviceLocationService()..pending = pending;
      await _pumpPicker(
        tester,
        service: service,
        initial: const LatLng(12.34, 77.56),
        mapController: controller,
      );
      await tester.tap(_marker('location-use-current'));
      await tester.pump();
      final map = find.byType(FlutterMap);
      if (choice == 'manual') {
        await tester.tap(_marker('location-enter-manually'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        await tester.enterText(_marker('location-manual-latitude'), '10');
        await tester.tap(_marker('location-manual-apply'));
      } else if (choice == 'pan') {
        await tester.drag(map, const Offset(-80, 0));
      } else {
        await tester.tapAt(tester.getCenter(map) + const Offset(60, 0));
      }
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));
      final chosen = controller.camera.center;
      expect(chosen, isNot(const LatLng(12.34, 77.56)));
      pending.complete(const DeviceLocationFix(48.85837, 2.29448));
      await tester.pumpAndSettle();
      expect(controller.camera.center, chosen);
      expect(find.byType(CircularProgressIndicator), findsNothing);
    });
  }

  for (final elapsed in [
    Duration.zero,
    const Duration(milliseconds: 150),
    const Duration(milliseconds: 350),
  ]) {
    testWidgets('confirm returns the requested fix at $elapsed', (
      tester,
    ) async {
      _phoneSize(tester);
      final service = FakeDeviceLocationService(
        result: const DeviceLocationFix(48.85837, 2.29448),
      );
      await tester.pumpWidget(_app(const Scaffold()));
      final result = tester
          .state<NavigatorState>(find.byType(Navigator))
          .push<LatLng>(
            MaterialPageRoute<LatLng>(
              builder: (_) => LocationPickerPage(
                initialLocation: const LatLng(12.34, 77.56),
                service: service,
                tileProvider: FakeMapTileProvider(),
              ),
            ),
          );
      await tester.pumpAndSettle();
      await tester.tap(_marker('location-use-current'));
      await tester.pump();
      await tester.pump(elapsed);
      await _tapKey(tester, 'location-set');
      expect(await result, const LatLng(48.85837, 2.29448));
    });
  }

  testWidgets('picker shows a hint when map tiles fail to load', (
    tester,
  ) async {
    _phoneSize(tester);
    await tester.pumpWidget(
      _app(
        LocationPickerPage(
          service: FakeDeviceLocationService(),
          tileProvider: FakeMapTileProvider(fail: true),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text(Strings.mapTileError), findsOneWidget);
    // Choosing a point still works without the base map.
    expect(_marker('location-set'), findsOneWidget);
  });

  testWidgets(
    'picker opens on the radio coordinates and never asks by itself',
    (tester) async {
      _phoneSize(tester);
      final service = FakeDeviceLocationService();
      await _pumpPicker(
        tester,
        service: service,
        initial: const LatLng(12.34, 77.56),
      );

      expect(find.text(Strings.locationPickerTitle), findsOneWidget);
      expect(find.text('12.34000, 77.56000'), findsOneWidget);
      expect(_marker('location-picker-crosshair'), findsOneWidget);
      expect(_marker('location-use-current'), findsOneWidget);
      expect(_marker('location-enter-manually'), findsOneWidget);
      expect(_marker('location-set'), findsOneWidget);
      expect(find.text(Strings.mapAttribution), findsOneWidget);
      // Opening the screen is not a user request for the phone's position.
      expect(service.calls, 0);
    },
  );

  testWidgets('picker without radio coordinates uses the map world default', (
    tester,
  ) async {
    _phoneSize(tester);
    final service = FakeDeviceLocationService();
    await _pumpPicker(tester, service: service);

    expect(find.textContaining(Strings.locationNotAdvertised), findsOneWidget);
    expect(find.text('0.00000, 0.00000'), findsOneWidget);
    expect(service.calls, 0);
  });

  testWidgets('picker panel follows the light palette tokens', (tester) async {
    _phoneSize(tester);
    await _pumpPicker(
      tester,
      service: FakeDeviceLocationService(),
      initial: const LatLng(12.34, 77.56),
      brightness: Brightness.light,
    );

    final panel = tester.widget<Material>(
      find.byKey(const ValueKey<String>('location-picker-panel')),
    );
    expect(panel.color, MeshbasePalette.light.surface);
    expect(find.text('12.34000, 77.56000'), findsOneWidget);
  });

  testWidgets('Use current location moves and centres the map on the fix', (
    tester,
  ) async {
    _phoneSize(tester);
    final controller = MapController();
    addTearDown(controller.dispose);
    final service = FakeDeviceLocationService(
      result: const DeviceLocationFix(48.85837, 2.29448),
    );
    await _pumpPicker(
      tester,
      service: service,
      initial: const LatLng(12.34, 77.56),
      mapController: controller,
    );

    await _tapKey(tester, 'location-use-current');

    expect(service.calls, 1);
    expect(find.text('48.85837, 2.29448'), findsOneWidget);
    expect(controller.camera.center.latitude, closeTo(48.85837, 1e-4));
    expect(controller.camera.center.longitude, closeTo(2.29448, 1e-4));
    expect(controller.camera.zoom, closeTo(14, 1e-6));
  });

  testWidgets('panning and tapping the map move the chosen point', (
    tester,
  ) async {
    _phoneSize(tester);
    final controller = MapController();
    addTearDown(controller.dispose);
    final service = FakeDeviceLocationService();
    await _pumpPicker(
      tester,
      service: service,
      initial: const LatLng(12.34, 77.56),
      mapController: controller,
    );

    await tester.drag(find.byType(FlutterMap), const Offset(-80, 0));
    await tester.pumpAndSettle();

    final panned = controller.camera.center;
    expect(panned.longitude, greaterThan(77.56));
    expect(
      find.text(formatCoordinates(panned.latitude, panned.longitude)),
      findsOneWidget,
    );

    final map = tester.getRect(find.byType(FlutterMap));
    await tester.tapAt(map.center + const Offset(60, 0));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();

    final tapped = controller.camera.center;
    final moved =
        (tapped.latitude - panned.latitude).abs() +
        (tapped.longitude - panned.longitude).abs();
    expect(moved, greaterThan(1e-4));
    expect(
      find.text(formatCoordinates(tapped.latitude, tapped.longitude)),
      findsOneWidget,
    );
  });

  testWidgets(
    'permanently denied permission offers the service Settings action',
    (tester) async {
      _phoneSize(tester);
      final service = FakeDeviceLocationService(
        result: const DeviceLocationPermissionDenied(permanently: true),
      );
      await _pumpPicker(
        tester,
        service: service,
        initial: const LatLng(12.34, 77.56),
      );

      await _tapKey(tester, 'location-use-current');

      expect(find.text(Strings.locationPermissionDenied), findsOneWidget);
      expect(find.text(Strings.locationSettingsAction), findsOneWidget);
      expect(find.text('12.34000, 77.56000'), findsOneWidget);
      await tester.tap(find.text(Strings.locationSettingsAction));
      await tester.pump();
      expect(service.openAppSettingsCalls, 1);
    },
  );

  testWidgets(
    'denied permission shows the SnackBar without a Settings action',
    (tester) async {
      _phoneSize(tester);
      final service = FakeDeviceLocationService(
        result: const DeviceLocationPermissionDenied(permanently: false),
      );
      await _pumpPicker(
        tester,
        service: service,
        initial: const LatLng(12.34, 77.56),
      );

      await _tapKey(tester, 'location-use-current');

      expect(find.text(Strings.locationPermissionDenied), findsOneWidget);
      expect(find.text(Strings.locationSettingsAction), findsNothing);
      expect(service.openAppSettingsCalls, 0);
    },
  );

  testWidgets(
    'disabled location services offers Settings that opens location settings',
    (tester) async {
      _phoneSize(tester);
      final service = FakeDeviceLocationService(
        result: const DeviceLocationServiceDisabled(),
      );
      await _pumpPicker(
        tester,
        service: service,
        initial: const LatLng(12.34, 77.56),
      );

      await _tapKey(tester, 'location-use-current');

      expect(find.text(Strings.locationServicesDisabled), findsOneWidget);
      expect(find.text(Strings.locationSettingsAction), findsOneWidget);
      await tester.tap(find.text(Strings.locationSettingsAction));
      await tester.pump();
      expect(service.openLocationSettingsCalls, 1);
      expect(service.openAppSettingsCalls, 0);
    },
  );

  for (final (DeviceLocationResult result, String message)
      in <(DeviceLocationResult, String)>[
        (
          const DeviceLocationServiceDisabled(),
          Strings.locationServicesDisabled,
        ),
        (
          const DeviceLocationUnavailable('timed out'),
          Strings.locationUnavailable,
        ),
      ]) {
    testWidgets('a failed fix shows "$message"', (tester) async {
      _phoneSize(tester);
      final service = FakeDeviceLocationService(result: result);
      await _pumpPicker(
        tester,
        service: service,
        initial: const LatLng(12.34, 77.56),
      );

      await _tapKey(tester, 'location-use-current');

      expect(find.text(message), findsOneWidget);
      expect(find.text('12.34000, 77.56000'), findsOneWidget);
    });
  }

  testWidgets(
    'manual entry rejects out-of-range values and accepts valid ones',
    (tester) async {
      _phoneSize(tester);
      final controller = MapController();
      addTearDown(controller.dispose);
      final service = FakeDeviceLocationService();
      await _pumpPicker(
        tester,
        service: service,
        initial: const LatLng(12.5, 77.25),
        mapController: controller,
      );

      await _tapKey(tester, 'location-enter-manually');
      expect(find.text(Strings.locationManualTitle), findsOneWidget);
      expect(_marker('location-manual-latitude'), findsOneWidget);
      expect(_marker('location-manual-longitude'), findsOneWidget);
      expect(
        tester.getTopLeft(_marker('location-manual-longitude')).dy -
            tester.getBottomLeft(_marker('location-manual-latitude')).dy,
        greaterThanOrEqualTo(16),
      );
      expect(find.text(Strings.locationCoordinatesHelper), findsOneWidget);
      expect(find.text(Strings.locationLatitudeHelper), findsOneWidget);
      expect(find.text(Strings.locationLongitudeHelper), findsOneWidget);

      await tester.enterText(_marker('location-manual-latitude'), '90.00001');
      await tester.enterText(_marker('location-manual-longitude'), '0');
      await _tapKey(tester, 'location-manual-apply');

      expect(_marker('location-manual-error'), findsOneWidget);
      expect(find.textContaining(Strings.invalidValue), findsOneWidget);
      expect(_marker('location-manual-apply'), findsOneWidget);
      expect(find.text('12.50000, 77.25000'), findsOneWidget);

      await tester.enterText(_marker('location-manual-latitude'), '10.5');
      await tester.enterText(_marker('location-manual-longitude'), '180.5');
      await _tapKey(tester, 'location-manual-apply');

      expect(_marker('location-manual-error'), findsOneWidget);
      expect(find.textContaining(Strings.invalidValue), findsOneWidget);
      expect(find.text('12.50000, 77.25000'), findsOneWidget);

      await tester.enterText(_marker('location-manual-longitude'), '20.25');
      await _tapKey(tester, 'location-manual-apply');

      expect(find.text(Strings.locationManualTitle), findsNothing);
      expect(find.text('10.50000, 20.25000'), findsOneWidget);
      expect(controller.camera.center.latitude, closeTo(10.5, 1e-4));
      expect(controller.camera.center.longitude, closeTo(20.25, 1e-4));
    },
  );

  testWidgets('Set location pops the chosen map centre', (tester) async {
    _phoneSize(tester);
    final service = FakeDeviceLocationService();
    final results = <LatLng?>[];
    await tester.pumpWidget(
      _app(
        Builder(
          builder: (BuildContext context) => Scaffold(
            body: Center(
              child: TextButton(
                key: const ValueKey<String>('open-picker'),
                onPressed: () async {
                  final result = await Navigator.of(context).push<LatLng>(
                    MaterialPageRoute<LatLng>(
                      builder: (BuildContext context) => LocationPickerPage(
                        service: service,
                        initialLocation: const LatLng(12.345678, 77.987654),
                        tileProvider: FakeMapTileProvider(),
                      ),
                    ),
                  );
                  results.add(result);
                },
                child: const Text('Open picker'),
              ),
            ),
          ),
        ),
      ),
    );
    await _tapKey(tester, 'open-picker');
    expect(find.text(Strings.locationPickerTitle), findsOneWidget);

    await _tapKey(tester, 'location-set');

    expect(results, hasLength(1));
    expect(results.single, isNotNull);
    expect(results.single!.latitude, closeTo(12.345678, 1e-6));
    expect(results.single!.longitude, closeTo(77.987654, 1e-6));
  });

  testWidgets('AppBar back cancels the picker with no value', (tester) async {
    _phoneSize(tester);
    final service = FakeDeviceLocationService();
    final results = <LatLng?>[];
    await tester.pumpWidget(
      _app(
        Builder(
          builder: (BuildContext context) => Scaffold(
            body: Center(
              child: TextButton(
                key: const ValueKey<String>('open-picker'),
                onPressed: () async {
                  final result = await Navigator.of(context).push<LatLng>(
                    MaterialPageRoute<LatLng>(
                      builder: (BuildContext context) => LocationPickerPage(
                        service: service,
                        initialLocation: const LatLng(12.345678, 77.987654),
                        tileProvider: FakeMapTileProvider(),
                      ),
                    ),
                  );
                  results.add(result);
                },
                child: const Text('Open picker'),
              ),
            ),
          ),
        ),
      ),
    );
    await _tapKey(tester, 'open-picker');
    expect(find.text(Strings.locationPickerTitle), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();

    expect(results, hasLength(1));
    expect(results.single, isNull);
    expect(service.calls, 0);
  });

  testWidgets(
    'popping the picker while a fix is pending ignores the late result',
    (tester) async {
      _phoneSize(tester);
      final pending = Completer<DeviceLocationResult>();
      final service = FakeDeviceLocationService()..pending = pending;
      final results = <LatLng?>[];
      await tester.pumpWidget(
        _app(
          Builder(
            builder: (BuildContext context) => Scaffold(
              body: Center(
                child: TextButton(
                  key: const ValueKey<String>('open-picker'),
                  onPressed: () async {
                    final result = await Navigator.of(context).push<LatLng>(
                      MaterialPageRoute<LatLng>(
                        builder: (BuildContext context) => LocationPickerPage(
                          service: service,
                          initialLocation: const LatLng(12.345678, 77.987654),
                          tileProvider: FakeMapTileProvider(),
                        ),
                      ),
                    );
                    results.add(result);
                  },
                  child: const Text('Open picker'),
                ),
              ),
            ),
          ),
        ),
      );
      await _tapKey(tester, 'open-picker');

      await tester.tap(_marker('location-use-current'));
      await tester.pump();
      expect(service.calls, 1);
      expect(
        find.descendant(
          of: _marker('location-use-current'),
          matching: find.byType(CircularProgressIndicator),
        ),
        findsOneWidget,
      );

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(results, <LatLng?>[null]);
      expect(find.text(Strings.locationPickerTitle), findsNothing);

      pending.complete(const DeviceLocationFix(48.85837, 2.29448));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(results, <LatLng?>[null]);
    },
  );
}
