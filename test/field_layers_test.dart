import 'dart:typed_data';

import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/core/app_store.dart';
import 'package:meshbase/core/chat_message.dart';
import 'package:meshbase/core/strings.dart';
import 'package:meshbase/features/map/field_layers.dart';
import 'package:meshcore_protocol/meshcore_protocol.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'fixtures.dart';
import 'map_helpers.dart';

void main() {
  testWidgets(
    'reopened layer can remove a waypoint without an in-memory id map',
    (tester) async {
      final camera = MapController();
      addTearDown(camera.dispose);
      const initial = {
        FieldKind.waypoint: [(label: 'Camp', point: LatLng(1, 2))],
      };
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                SizedBox(
                  height: 60,
                  child: FlutterMap(
                    mapController: camera,
                    children: [TileLayer(tileProvider: FakeMapTileProvider())],
                  ),
                ),
                Expanded(
                  child: FieldLayers(
                    camera: camera,
                    model: testModel(),
                    store: null,
                    initial: initial,
                    onUpdate: (_) {},
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Browse private waypoints'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Delete Camp'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Delete waypoint?'), findsOneWidget);
    },
  );
  sqfliteFfiInit();
  test(
    'local waypoints persist separate from chats and support removal',
    () async {
      databaseFactory = databaseFactoryFfi;
      final db = await FieldStore.open(path: inMemoryDatabasePath);
      addTearDown(db.close);
      const pin = (label: 'Home', point: LatLng(1, 2));
      await FieldStore.add(db, pin);
      expect((await FieldStore.pins(db)).values.single, pin);
      await FieldStore.add(db, pin);
      await FieldStore.remove(db, pin);
      expect(await FieldStore.pins(db), hasLength(1));
      await FieldStore.remove(db, pin);
      expect(await FieldStore.pins(db), isEmpty);
    },
  );
  test('exact coordinate messages only, unverified channel and advert age', () {
    final model = testModel();
    expect(sharedPoint('geo:1.23, -2.34'), const LatLng(1.23, -2.34));
    for (final value in ['1,2 euros', '90,1', '1,181', 'trail:1,2']) {
      expect(sharedPoint(value), isNull);
    }
    for (final out in [false, true]) {
      model.publishMessage(
        'channel:public',
        ChatMessageView(
          id: '$out',
          text: '1,2',
          isOutbound: out,
          time: DateTime.now(),
        ),
      );
    }
    expect(sharedPins(model).single.label, contains('unverified'));
    expect(activityPins(model, DateTime.now()), isNotEmpty);
    expect(
      activityPins(model, DateTime.now().add(const Duration(days: 1))),
      isEmpty,
    );
  });
  test(
    'layer sheet copy keeps the unverified caveat and the off/on refresh',
    () {
      final copy = strings.fieldLayersLocalSnapshotsToggleToRefreshShared
          .toLowerCase();
      expect(copy, contains('unverified'));
      expect(copy, contains('off and on'));
      expect(copy, contains('refresh'));
    },
  );
  test('map reads latest GPS sample without overwriting the advert', () async {
    final db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    await AppStore.createSchema(db);
    final store = AppStore(db);
    addTearDown(store.close);
    final model = testModel();
    final contact = model.contacts.first;
    for (final lat in [1, 2]) {
      await store.recordTelemetry(
        model.device!.publicKeyHex,
        contact.publicKeyHex,
        lat,
        Uint8List.fromList([
          1,
          CayenneLppType.gps,
          0,
          0,
          lat,
          0,
          0,
          1,
          0,
          0,
          0,
        ]),
      );
    }
    expect(
      (await gpsPins(model, store)).single.point.latitude,
      closeTo(.0002, .00001),
    );
    expect(contact.latE6, isNull);
  });
  testWidgets('optional layers can be toggled independently', (tester) async {
    final camera = MapController();
    addTearDown(camera.dispose);
    var selected = <FieldKind, List<FieldPin>>{};
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FieldLayers(
            camera: camera,
            model: testModel(),
            store: null,
            initial: selected,
            onUpdate: (s) => selected = s,
          ),
        ),
      ),
    );
    for (final kind in [
      FieldKind.activity,
      FieldKind.shared,
      FieldKind.activity,
    ]) {
      await tester.tap(find.text(kind.title));
      await tester.pumpAndSettle();
    }
    expect(selected.keys, [FieldKind.shared]);
  });
}
