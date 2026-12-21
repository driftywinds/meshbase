import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/core/location/device_location.dart';
import 'package:meshbase/features/map/field_trail.dart';
import 'package:meshbase/features/map/trail_page.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _Location extends Fake implements DeviceLocationService {
  @override
  Future<DeviceLocationResult> current() async => const DeviceLocationFix(1, 2);
}

class _Store extends Fake implements TrailStore {
  FieldTrail? saved;
  @override
  Future<int> save(String label, FieldTrail trail) async {
    saved = trail;
    return 1;
  }

  @override
  Future<List<TrailInfo>> list() async => [];
}

void main() {
  sqfliteFfiInit();
  test('GPX preserves position, segment gaps, time and elevation across storage and export', () async {
    final db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    addTearDown(db.close);
    final store = TrailStore(db);
    expect(await store.list(), isEmpty);
    final trail = FieldTrail.parse(
      utf8.encode(
        '<gpx><wpt lat="1" lon="2"/><rte><rtept lat="40" lon="80"/></rte><trk><trkseg><trkpt lat="5" lon="6"><ele>15.5</ele><time>2026-12-22T11:00:00+01:00</time></trkpt></trkseg></trk></gpx>',
      ),
    );
    final id = await store.save('Walk', trail);
    expect((await store.list()).single.meters, 0);
    final restored = FieldTrail.parse(await store.read(id));
    expect(restored.count, 3);
    expect(restored.segments.last.single, (
      point: const LatLng(5, 6),
      time: DateTime.utc(2026, 12, 22, 10),
      elevation: 15.5,
    ));
    await store.delete(id);
    expect(await store.list(), isEmpty);
  });
  test(
    'limits file size, invalid coordinates, nesting, point count and entities',
    () {
      expect(
        () => FieldTrail.parse(Uint8List(FieldTrail.maxBytes + 1)),
        throwsFormatException,
      );
      for (final body in [
        '<gpx/>',
        '<gpx><wpt lat="NaN" lon="0"/></gpx>',
        '<gpx><wpt lat="52" lon="181"/></gpx>',
        '<!DOCTYPE gpx><gpx/>',
        '<gpx>${'<a>' * 25}',
        '<gpx><rte>${'<rtept lat="0" lon="0"/>' * 5001}</rte></gpx>',
      ]) {
        expect(
          () => FieldTrail.parse(utf8.encode(body)),
          throwsFormatException,
        );
      }
    },
  );
  for (final withStream in [false, true])
    testWidgets(
      'foreground recording retains first fix with stream update $withStream',
      (tester) async {
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        final store = _Store();
        final stream = StreamController<TrailFix>.broadcast();
        addTearDown(stream.close);
        await tester.pumpWidget(
          MaterialApp(
            theme: MeshbaseTheme.dark(),
            home: TrailPage(
              store: store,
              location: _Location(),
              locations: () => stream.stream,
              selected: null,
              onSelect: (_) {},
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('No saved trails'), findsOneWidget);
        await tester.tap(find.text('Record trail'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(stream.hasListener, isFalse);
        await tester.tap(find.text('Record'));
        await tester.pumpAndSettle();
        expect(stream.hasListener, isTrue);
        expect(find.text('1 / 5,000 points'), findsOneWidget);
        if (withStream)
          stream.add((
            point: const LatLng(1, 2),
            time: DateTime.utc(2026),
            elevation: null,
          ));
        await tester.pumpAndSettle();
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        await tester.pump();
        expect(stream.hasListener, isFalse);
        expect(find.text('Save trail'), findsOneWidget);
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pump();
        expect(stream.hasListener, isFalse);
        await tester.tap(find.text('Save trail'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();
        final fix = store.saved!.segments.single.single;
        expect(fix.point, const LatLng(1, 2));
        expect(fix.time, withStream ? DateTime.utc(2026) : null);
        expect(fix.elevation, isNull);
      },
    );
}
