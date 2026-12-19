import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/core/app_model.dart';
import 'package:meshbase/core/app_store.dart';
import 'package:meshbase/core/map_state.dart';
import 'package:meshbase/core/radio/radio_controller.dart';
import 'package:meshbase/core/strings.dart';
import 'package:meshbase/features/map/map_page.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'map_helpers.dart';

const String _key =
    '0102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f20';

Widget _app(MapPage page) =>
    MaterialApp(theme: MeshbaseTheme.dark(), home: page);

ContactView _contact(
  String id,
  ContactType type, {
  required int latE6,
  required int lonE6,
  DateTime? lastAdvert,
}) => ContactView(
  id: id,
  name: id,
  type: type,
  publicKeyHex: _key,
  latE6: latE6,
  lonE6: lonE6,
  lastAdvert: lastAdvert,
);

void main() {
  sqfliteFfiInit();

  testWidgets('map restores saved camera/filters and persists changes', (
    tester,
  ) async {
    final db = await databaseFactoryFfiNoIsolate.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (Database db, int version) => AppStore.createSchema(db),
      ),
    );
    final store = AppStore(db);
    addTearDown(store.close);
    final now = DateTime.now();
    final model = AppModel(
      contacts: <ContactView>[
        _contact(
          'chat',
          ContactType.chat,
          latE6: 1000000,
          lonE6: 1000000,
          lastAdvert: now.subtract(const Duration(minutes: 30)),
        ),
        _contact(
          'repeater',
          ContactType.repeater,
          latE6: 2000000,
          lonE6: 2000000,
          lastAdvert: now.subtract(const Duration(minutes: 20)),
        ),
        _contact(
          'sensor',
          ContactType.sensor,
          latE6: 3000000,
          lonE6: 3000000,
          lastAdvert: now.subtract(const Duration(minutes: 10)),
        ),
      ],
    );
    final radio = RadioController(model, store: store);
    await store.saveMapState(
      const SavedMapState(
        lat: 12.5,
        lon: 77.25,
        zoom: 15,
        visibleKinds: <String>{'chat', 'unknown'},
        maxAgeHours: 24,
      ),
    );
    final mapController = MapController();
    addTearDown(mapController.dispose);

    await tester.pumpWidget(
      _app(
        MapPage(
          model: model,
          controller: radio,
          tileProvider: FakeMapTileProvider(),
          mapController: mapController,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(mapController.camera.center.latitude, closeTo(12.5, 1e-4));
    expect(mapController.camera.center.longitude, closeTo(77.25, 1e-4));
    expect(mapController.camera.zoom, closeTo(15, 1e-3));
    expect(mapMarkerLayerOf(tester).markers.length, 1);
    expect(find.text('1 shown'), findsOneWidget);
    expect(find.text('Chat 1'), findsOneWidget);
    expect(find.text('Repeater 1'), findsNothing);
    expect(find.text('Sensor 1'), findsNothing);

    // Change filters in the UI and move the camera, then wait for the debounce.
    await tester.tap(find.byKey(const ValueKey<String>('map-filter-button')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey<String>('map-filter-type-repeater')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('map-filter-age-0')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('map-filters-close')));
    await tester.pumpAndSettle();
    mapController.move(const LatLng(-12.5, 44.5), 11.5);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();

    final saved = await store.loadMapState();
    expect(saved, isNotNull);
    expect(saved!.lat, closeTo(-12.5, 1e-4));
    expect(saved.lon, closeTo(44.5, 1e-4));
    expect(saved.zoom, closeTo(11.5, 1e-3));
    expect(saved.visibleKinds, containsAll(<String>['chat', 'repeater']));
    expect(saved.visibleKinds, contains('unknown'));
    expect(saved.visibleKinds, isNot(contains('sensor')));
    expect(saved.maxAgeHours, 0);

    // Recreate the page like an app relaunch and verify restore from SQLite.
    final restoredController = MapController();
    addTearDown(restoredController.dispose);
    await tester.pumpWidget(
      _app(
        MapPage(
          key: const ValueKey<String>('restored-map'),
          model: model,
          controller: radio,
          tileProvider: FakeMapTileProvider(),
          mapController: restoredController,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(restoredController.camera.center.latitude, closeTo(-12.5, 1e-4));
    expect(restoredController.camera.center.longitude, closeTo(44.5, 1e-4));
    expect(restoredController.camera.zoom, closeTo(11.5, 1e-3));
    expect(find.text('2 shown'), findsOneWidget);
    expect(find.text('Chat 1'), findsOneWidget);
    expect(find.text('Repeater 1'), findsOneWidget);
    expect(find.text('Sensor 1'), findsNothing);
  });

  testWidgets('a failing saved-state read shows a one-line notice, no crash', (
    tester,
  ) async {
    final db = await databaseFactoryFfiNoIsolate.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (Database db, int version) => AppStore.createSchema(db),
      ),
    );
    final store = AppStore(db);
    final model = AppModel(
      contacts: <ContactView>[
        _contact('chat', ContactType.chat, latE6: 1000000, lonE6: 1000000),
      ],
    );
    final radio = RadioController(model, store: store);
    // Closing the store makes the saved-state query throw.
    await store.close();
    final mapController = MapController();
    addTearDown(mapController.dispose);

    await tester.pumpWidget(
      _app(
        MapPage(
          model: model,
          controller: radio,
          tileProvider: FakeMapTileProvider(),
          mapController: mapController,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(
      find.byKey(const ValueKey<String>('map-state-load-error')),
      findsOneWidget,
    );
    expect(find.text(Strings.mapStateLoadError), findsOneWidget);
    // The map still opens on its defaults and shows plotted nodes.
    expect(find.byType(FlutterMap), findsOneWidget);
    expect(mapMarkerLayerOf(tester).markers.length, 1);
  });
}
