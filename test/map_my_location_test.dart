import 'dart:async';

import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/core/app_model.dart';
import 'package:meshbase/core/location/device_location.dart';
import 'package:meshbase/core/strings.dart';
import 'package:meshbase/features/map/map_page.dart';

import 'fake_device_location.dart';
import 'map_helpers.dart';

const String _key =
    '0102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f20';

Widget _app(MapPage page) =>
    MaterialApp(theme: MeshbaseTheme.dark(), home: page);

RadioDevice _selfDevice({int latE6 = 12000000, int lonE6 = 77000000}) =>
    RadioDevice(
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

ContactView _contact(
  String id,
  ContactType type, {
  required int latE6,
  required int lonE6,
}) => ContactView(
  id: id,
  name: id,
  type: type,
  publicKeyHex: _key,
  latE6: latE6,
  lonE6: lonE6,
);

void _phone(WidgetTester tester) {
  tester.view.physicalSize = const Size(360, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

MapController _controller() {
  final controller = MapController();
  addTearDown(controller.dispose);
  return controller;
}

Future<void> _pumpMap(
  WidgetTester tester, {
  required AppModel model,
  required MapController controller,
  required FakeDeviceLocationService service,
}) async {
  await tester.pumpWidget(
    _app(
      MapPage(
        model: model,
        tileProvider: FakeMapTileProvider(),
        mapController: controller,
        deviceLocation: service,
        now: () => _clock,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

DateTime _clock = DateTime(2026, 12, 19, 12);

Future<void> _tapMyLocation(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey<String>('map-my-location')));
  await tester.pumpAndSettle();
}

Finder get _myLocationButton =>
    find.byKey(const ValueKey<String>('map-my-location'));

/// Drives the app through a real lifecycle state transition, including the
/// intermediate states the platform sends.
void _sendLifecycle(WidgetTester tester, AppLifecycleState target) {
  final binding = tester.binding;
  if (target == AppLifecycleState.resumed) {
    for (final state in <AppLifecycleState>[
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      binding.handleAppLifecycleStateChanged(state);
    }
    return;
  }
  for (final state in <AppLifecycleState>[
    AppLifecycleState.inactive,
    AppLifecycleState.hidden,
    AppLifecycleState.paused,
  ]) {
    binding.handleAppLifecycleStateChanged(state);
  }
}

void main() {
  testWidgets(
    'my-location control sits bottom-right above the OSM attribution',
    (tester) async {
      _phone(tester);
      final semantics = tester.ensureSemantics();
      final controller = _controller();
      final service = FakeDeviceLocationService();
      await _pumpMap(
        tester,
        model: AppModel(device: _selfDevice()),
        controller: controller,
        service: service,
      );

      expect(_myLocationButton, findsOneWidget);
      expect(find.byTooltip(Strings.mapGoToMyLocationTooltip), findsOneWidget);
      expect(
        find.bySemanticsLabel(Strings.mapGoToMyLocationTooltip),
        findsOneWidget,
      );
      final button = tester.getRect(_myLocationButton);
      final attribution = tester.getRect(find.text(Strings.mapAttribution));
      expect(button.bottom, lessThanOrEqualTo(attribution.top));
      expect(button.right, greaterThan(180));
      expect(button.width, greaterThanOrEqualTo(48));
      expect(button.height, greaterThanOrEqualTo(48));
      semantics.dispose();
    },
  );

  testWidgets(
    'tapping my location shows the phone dot, centres on the fix and keeps a closer zoom',
    (tester) async {
      _phone(tester);
      final semantics = tester.ensureSemantics();
      final controller = _controller();
      final service = FakeDeviceLocationService(
        result: const DeviceLocationFix(48.85837, 2.29448),
      );
      await _pumpMap(
        tester,
        model: AppModel(device: _selfDevice()),
        controller: controller,
        service: service,
      );
      expect(
        find.byKey(const ValueKey<String>('map-phone-location-marker')),
        findsNothing,
      );

      controller.move(const LatLng(0, 0), 5);
      await tester.pumpAndSettle();
      await _tapMyLocation(tester);

      expect(service.calls, 1);
      expect(
        find.byKey(const ValueKey<String>('map-phone-location-marker')),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel(RegExp('^phone location · ')),
        findsOneWidget,
      );
      final layer = tester.widget<MarkerLayer>(
        find.byKey(const ValueKey<String>('map-phone-location-layer')),
      );
      expect(layer.markers, hasLength(1));
      expect(layer.markers.single.point.latitude, closeTo(48.85837, 1e-6));
      expect(layer.markers.single.point.longitude, closeTo(2.29448, 1e-6));
      expect(controller.camera.center.latitude, closeTo(48.85837, 1e-4));
      expect(controller.camera.center.longitude, closeTo(2.29448, 1e-4));
      expect(controller.camera.zoom, closeTo(14, 1e-6));
      expect(
        find.descendant(
          of: _myLocationButton,
          matching: find.byType(CircularProgressIndicator),
        ),
        findsNothing,
      );

      controller.move(const LatLng(0, 0), 16);
      await tester.pumpAndSettle();
      await _tapMyLocation(tester);
      expect(controller.camera.zoom, closeTo(16, 1e-6));
      expect(controller.camera.center.latitude, closeTo(48.85837, 1e-4));
      semantics.dispose();
    },
  );

  testWidgets('phone marker stays out of the legend and the clustered layer', (
    tester,
  ) async {
    _phone(tester);
    final controller = _controller();
    final service = FakeDeviceLocationService(
      result: const DeviceLocationFix(12.9716, 77.5946),
    );
    // The contact sits exactly at the phone's fix, so an extra node would
    // alter the clustered layer and the summary.
    final model = AppModel(
      device: _selfDevice(),
      contacts: <ContactView>[
        _contact('Nearby', ContactType.chat, latE6: 12971600, lonE6: 77594600),
      ],
    );
    await _pumpMap(
      tester,
      model: model,
      controller: controller,
      service: service,
    );

    expect(find.text('2 shown'), findsOneWidget);
    expect(find.text('1 contact · 1 self'), findsOneWidget);
    final nodesBefore = mapMarkerLayerOf(tester).markers.length;

    await _tapMyLocation(tester);

    expect(
      find.byKey(const ValueKey<String>('map-phone-location-marker')),
      findsOneWidget,
    );
    expect(find.text('2 shown'), findsOneWidget);
    expect(find.text('1 contact · 1 self'), findsOneWidget);
    expect(find.text('Chat 1'), findsOneWidget);
    expect(find.text('You 1'), findsOneWidget);
    expect(mapMarkerLayerOf(tester).markers.length, nodesBefore);
    expect(
      tester
          .widget<MarkerLayer>(
            find.byKey(const ValueKey<String>('map-phone-location-layer')),
          )
          .markers,
      hasLength(1),
    );
  });

  testWidgets('denied permission shows the SnackBar and enables the button', (
    tester,
  ) async {
    _phone(tester);
    final controller = _controller();
    final service = FakeDeviceLocationService(
      result: const DeviceLocationPermissionDenied(permanently: false),
    );
    await _pumpMap(
      tester,
      model: AppModel(device: _selfDevice()),
      controller: controller,
      service: service,
    );

    await _tapMyLocation(tester);

    expect(find.text(Strings.locationPermissionDenied), findsOneWidget);
    expect(
      find.byKey(const ValueKey<String>('map-phone-location-marker')),
      findsNothing,
    );
    expect(tester.widget<IconButton>(_myLocationButton).onPressed, isNotNull);
  });

  testWidgets(
    'permanently denied permission opens Settings through the service',
    (tester) async {
      _phone(tester);
      final controller = _controller();
      final service = FakeDeviceLocationService(
        result: const DeviceLocationPermissionDenied(permanently: true),
      );
      await _pumpMap(
        tester,
        model: AppModel(device: _selfDevice()),
        controller: controller,
        service: service,
      );

      await _tapMyLocation(tester);
      expect(find.text(Strings.locationPermissionDenied), findsOneWidget);
      expect(find.text(Strings.locationSettingsAction), findsOneWidget);
      await tester.tap(find.text(Strings.locationSettingsAction));
      await tester.pump();
      expect(service.openAppSettingsCalls, 1);
    },
  );

  testWidgets(
    'disabled location services opens location settings through the service',
    (tester) async {
      _phone(tester);
      final controller = _controller();
      final service = FakeDeviceLocationService(
        result: const DeviceLocationServiceDisabled(),
      );
      await _pumpMap(
        tester,
        model: AppModel(device: _selfDevice()),
        controller: controller,
        service: service,
      );

      await _tapMyLocation(tester);
      expect(find.text(Strings.locationServicesDisabled), findsOneWidget);
      expect(find.text(Strings.locationSettingsAction), findsOneWidget);
      await tester.tap(find.text(Strings.locationSettingsAction));
      await tester.pump();
      expect(service.openLocationSettingsCalls, 1);
      expect(service.openAppSettingsCalls, 0);
    },
  );

  testWidgets('a pending fix shows progress and disables the button', (
    tester,
  ) async {
    _phone(tester);
    final controller = _controller();
    final pending = Completer<DeviceLocationResult>();
    final service = FakeDeviceLocationService()..pending = pending;
    await _pumpMap(
      tester,
      model: AppModel(device: _selfDevice()),
      controller: controller,
      service: service,
    );

    await tester.tap(_myLocationButton);
    await tester.pump();
    expect(
      find.descendant(
        of: _myLocationButton,
        matching: find.byType(CircularProgressIndicator),
      ),
      findsOneWidget,
    );
    expect(tester.widget<IconButton>(_myLocationButton).onPressed, isNull);
    expect(service.calls, 1);

    await tester.tap(_myLocationButton);
    await tester.pump();
    expect(service.calls, 1);

    pending.complete(const DeviceLocationFix(48.85837, 2.29448));
    await tester.pumpAndSettle();

    expect(
      find.descendant(
        of: _myLocationButton,
        matching: find.byType(CircularProgressIndicator),
      ),
      findsNothing,
    );
    expect(tester.widget<IconButton>(_myLocationButton).onPressed, isNotNull);
    expect(
      find.byKey(const ValueKey<String>('map-phone-location-marker')),
      findsOneWidget,
    );
  });

  testWidgets(
    'disposing the map while a fix is pending ignores the late result',
    (tester) async {
      _phone(tester);
      final controller = _controller();
      final pending = Completer<DeviceLocationResult>();
      final service = FakeDeviceLocationService()..pending = pending;
      await _pumpMap(
        tester,
        model: AppModel(device: _selfDevice()),
        controller: controller,
        service: service,
      );

      await tester.tap(_myLocationButton);
      await tester.pump();
      expect(service.calls, 1);
      expect(tester.widget<IconButton>(_myLocationButton).onPressed, isNull);

      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: SizedBox.shrink())),
      );
      await tester.pumpAndSettle();
      expect(find.byType(MapPage), findsNothing);

      pending.complete(const DeviceLocationFix(48.85837, 2.29448));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byType(MapPage), findsNothing);
    },
  );

  testWidgets(
    'an older slow fix cannot overwrite a newer fix, and the marker shows its age',
    (tester) async {
      _phone(tester);
      final semantics = tester.ensureSemantics();
      final controller = _controller();
      final service = _OverlappingLocationService();
      await _pumpMap(
        tester,
        model: AppModel(device: _selfDevice()),
        controller: controller,
        service: service,
      );

      // First tap waits on the permission prompt; backgrounding while it is
      // open clears the pending state and invalidates that request.
      await tester.tap(_myLocationButton);
      await tester.pump();
      expect(service.calls, 1);
      _sendLifecycle(tester, AppLifecycleState.paused);
      _sendLifecycle(tester, AppLifecycleState.resumed);
      await tester.pump();
      await tester.tap(_myLocationButton);
      await tester.pump();
      expect(service.calls, 2);
      service.second.complete(const DeviceLocationFix(12.9716, 77.5946));
      await tester.pumpAndSettle();

      // The slow earlier request returns after the background and must be
      // ignored.
      service.first.complete(const DeviceLocationFix(1, 2));
      await tester.pumpAndSettle();

      final layer = tester.widget<MarkerLayer>(
        find.byKey(const ValueKey<String>('map-phone-location-layer')),
      );
      expect(layer.markers.single.point.latitude, closeTo(12.9716, 1e-6));
      expect(controller.camera.center.latitude, closeTo(12.9716, 1e-4));
      expect(find.textContaining('phone location · just now'), findsOneWidget);
      expect(
        find.bySemanticsLabel('phone location · just now'),
        findsOneWidget,
      );

      // The age ticks over without another location request.
      // The age ticks over without another location request: the marker
      // re-reads the clock on each minute timer.
      _clock = _clock.add(const Duration(minutes: 3));
      for (var i = 0; i < 3; i++) {
        await tester.pump(const Duration(minutes: 1));
      }
      expect(find.textContaining('phone location · 3 min ago'), findsOneWidget);
      expect(service.calls, 2);
      semantics.dispose();
    },
  );

  testWidgets('backgrounding the app clears the phone marker and its timer', (
    tester,
  ) async {
    _phone(tester);
    final controller = _controller();
    final service = FakeDeviceLocationService(
      result: const DeviceLocationFix(12.9716, 77.5946),
    );
    await _pumpMap(
      tester,
      model: AppModel(device: _selfDevice()),
      controller: controller,
      service: service,
    );
    await _tapMyLocation(tester);
    expect(
      find.byKey(const ValueKey<String>('map-phone-location-marker')),
      findsOneWidget,
    );

    _sendLifecycle(tester, AppLifecycleState.paused);
    await tester.pump();
    // Coming back to the foreground shows the map without the old fix.
    _sendLifecycle(tester, AppLifecycleState.resumed);
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey<String>('map-phone-location-marker')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey<String>('map-phone-location-age')),
      findsNothing,
    );
    // No age timer remains after backgrounding: the map does not rebuild
    // while idle and never shows a timer-driven repaint.
    expect(tester.binding.hasScheduledFrame, isFalse);
  });
}

/// A fake whose calls stay pending until the test completes them individually.
class _OverlappingLocationService extends FakeDeviceLocationService {
  final Completer<DeviceLocationResult> first =
      Completer<DeviceLocationResult>();
  final Completer<DeviceLocationResult> second =
      Completer<DeviceLocationResult>();

  @override
  Future<DeviceLocationResult> current() {
    calls++;
    return calls == 1 ? first.future : second.future;
  }
}
