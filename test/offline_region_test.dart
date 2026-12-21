import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/core/app_model.dart';
import 'package:meshbase/features/map/map_page.dart';
import 'package:meshbase/features/map/offline_region.dart';
import 'package:meshbase/features/map/quick_region.dart';
import 'package:meshbase/features/map/region_download.dart';
import 'package:meshbase/features/map/region_page.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'map_helpers.dart';

Uint8List fixture(String geometry) => utf8.encode(
  '{"type":"FeatureCollection","features":[{"type":"Feature","geometry":$geometry}]}',
);
final bytes = fixture('{"type":"LineString","coordinates":[[1,2],[3,4]]}');

class _TestLibrary implements RegionLibrary {
  _TestLibrary(this.maps);
  final List<RegionInfo> maps;
  int? choice;
  @override
  Future<void> choose(int? id) async {
    choice = id;
  }

  @override
  Future<RegionInfo?> active() async =>
      choice == null ? null : maps.firstWhere((r) => r.id == choice);
  @override
  Future<Uint8List> read(int id) async => bytes;
  @override
  Future<List<RegionInfo>> list() async => maps;
  @override
  Future<int> add(String name, String credit, Uint8List data) async {
    maps.add((name: name, credit: credit, bytes: data.length, id: 1));
    return 1;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Extract extends RegionDownload {
  final requests = <Uri>[];
  String host = 'tiles.openfreemap.org';
  @override
  Future<Uint8List> fetch(Uri uri, void Function(int, int) progress) async {
    requests.add(uri);
    if (requests.length == 1)
      return utf8.encode('{"tiles":["https://$host/planet/{z}/{x}/{y}.pbf"]}');
    // MVT transportation layer with one synthetic two-point line.
    return Uint8List.fromList([
      26,
      30,
      10,
      14,
      ...utf8.encode('transportation'),
      18,
      10,
      24,
      2,
      34,
      6,
      9,
      2,
      2,
      10,
      2,
      2,
      120,
      2,
    ]);
  }
}

void main() {
  test(
    'a lake with an island retains both outlines without filling the island',
    () {
      final lake = FieldRegion.parse(
        utf8.encode(
          '''{"type":"FeatureCollection","features":[
    {"type":"Feature","properties":{"style":"water"},"geometry":{"type":"Polygon",
    "coordinates":[[[0,0],[4,0],[4,4],[0,4],[0,0]],[[1,1],[1,2],[2,2],[2,1],[1,1]]]}}]}''',
        ),
      );
      expect(lake.lines, hasLength(2));
      expect(lake.styles, ['outline', 'outline']);
      expect(ringStyle('water', 1), 'water');
    },
  );
  const center = LatLng(15, 25);
  test(
    'detail changes actual source zoom and the footprint fits the provider cap',
    () async {
      const plan = AreaPlan(detail: AreaDetail.detailed, size: AreaSize.large);
      expect(areaTiles(center, plan: plan), hasLength(25));
      expect(plan.widthKm(center), lessThan(const AreaPlan().widthKm(center)));
      final source = _Extract();
      final result = await downloadArea(center, source, (_, _) {}, plan: plan);
      expect(source.requests, hasLength(26));
      expect(source.requests.length * areaResponseLimit, lessThan(50000000));
      expect(
        source.requests.skip(1).every((uri) => uri.path.contains('/14/')),
        isTrue,
      );
      expect(result.data.lines, hasLength(25));
      final cell = areaTiles(center, plan: plan).first;
      final corner = tileCorner(cell.x, cell.y, 14);
      expect(corner.latitude, greaterThan(center.latitude));
      expect(corner.longitude, lessThan(center.longitude));
    },
  );
  test('provider response cap stops the first oversized transfer', () async {
    final source = _Oversized();
    await expectLater(
      downloadArea(center, source, (_, _) {}),
      throwsFormatException,
    );
    expect(source.calls, 1);
  });
  testWidgets('area and zoom options update the preview on a narrow screen', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 740);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: RegionPage(center: center, open: () async => _TestLibrary([])),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('9 tiles'), findsOneWidget);
    await tester.tap(find.byType(ExpansionTile));
    await tester.pumpAndSettle();
    for (final choice in ['Small', 'Detailed']) {
      await tester.ensureVisible(
        find.descendant(
          of: find.byType(ChoiceChip),
          matching: find.textContaining(choice),
        ),
      );
      await tester.tap(
        find.descendant(
          of: find.byType(ChoiceChip),
          matching: find.textContaining(choice),
        ),
      );
      await tester.pumpAndSettle();
    }
    await tester.drag(find.byType(ListView), const Offset(0, 800));
    await tester.pumpAndSettle();
    expect(find.textContaining('1 tile'), findsOneWidget);
    expect(find.textContaining('Small area'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('one bounded area uses nine serial provider tiles and wraps at the dateline', () async {
    final source = _Extract();
    final result = await downloadArea(center, source, (_, _) {});
    expect(result.data.lines, hasLength(9));
    expect(source.requests.toSet(), hasLength(10));
    expect(areaTiles(const LatLng(0, 180)).first.x, 0);
    expect(areaTiles(const LatLng(85.05, 0)).length, 6);
  });
  test('source changes and cancellation cannot fetch extra tiles', () async {
    final source = _Extract()..host = 'untrusted.invalid';
    await expectLater(
      downloadArea(center, source, (_, _) {}),
      throwsFormatException,
    );
    source.cancel();
    await expectLater(
      downloadArea(center, source, (_, _) {}),
      throwsStateError,
    );
    expect(source.requests, hasLength(1));
  });
  testWidgets(
    'one tap saves and opens the preselected area with automatic credit',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 740);
      addTearDown(tester.view.reset);
      final store = _TestLibrary([]);
      await tester.pumpWidget(
        MaterialApp(
          home: RegionPage(
            center: center,
            open: () async => store,
            loadArea: (point, _, _) async {
              expect(point, center);
              return (bytes: bytes, data: FieldRegion.parse(bytes));
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(TextFormField), findsNothing);
      await tester.tap(find.text('Download this area'));
      await tester.pump();
      expect(store.choice, 1);
      expect(store.maps.single.name, areaName(center));
      expect(store.maps.single.credit, fieldCredit);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('offline actions retain a 12dp gap on narrow screens', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: MeshbaseTheme.dark(),
        home: RegionPage(open: () async => _TestLibrary([])),
      ),
    );
    await tester.pumpAndSettle();
    final first = tester.getRect(
      find.widgetWithText(OutlinedButton, 'Import from link'),
    );
    final second = tester.getRect(
      find.widgetWithText(OutlinedButton, 'Import GeoJSON'),
    );
    expect(second.top - first.bottom, greaterThanOrEqualTo(12));
  });
  test(
    'downloads require HTTPS, reject credentials and bound streamed bytes',
    () async {
      expect(regionUri('http://example.com/map'), isNull);
      expect(regionUri('https://secret@example.com/map'), isNull);
      expect(regionUri('https://example.com/map.geojson')!.host, 'example.com');
      final transfer = RegionDownload();
      final progress = <int>[];
      expect(
        await transfer.collect(
          Stream.fromIterable([
            [1, 2],
            [3],
          ]),
          -1,
          (a, b) => progress.add(a),
        ),
        [1, 2, 3],
      );
      expect(progress, [2, 3]);
      await expectLater(
        transfer.collect(const Stream.empty(), regionLimit + 1, (_, _) {}),
        throwsFormatException,
      );
      await expectLater(
        transfer.collect(
          Stream.value(Uint8List(regionLimit + 1)),
          -1,
          (_, _) {},
        ),
        throwsFormatException,
      );
      await expectLater(
        transfer.collect(
          Stream.fromIterable([
            [1],
            [2],
          ]),
          2,
          (_, _) => transfer.cancel(),
        ),
        throwsStateError,
      );
    },
  );
  for (final online in [true, false]) {
    for (final scale in [1.0, 1.5]) {
      testWidgets(
        'region form online=$online keeps fields clear above keyboard at $scale',
        (tester) async {
          tester.view.physicalSize = const Size(360, 792);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          await tester.pumpWidget(
            MaterialApp(
              theme: MeshbaseTheme.dark(),
              home: Builder(
                builder: (context) => TextButton(
                  onPressed: () => showDialog<void>(
                    context: context,
                    builder: (context) => MediaQuery(
                      data: MediaQuery.of(context)
                          .copyWith(textScaler: TextScaler.linear(scale)),
                      child: RegionSourceDialog(
                        online ? '' : 'area.geojson',
                        online: online,
                      ),
                    ),
                  ),
                  child: const Text('Open'),
                ),
              ),
            ),
          );
          await tester.tap(find.text('Open'));
          await tester.pumpAndSettle();
          final fields = find.byType(TextFormField);
          expect(fields, findsNWidgets(online ? 3 : 2));
          await tester.tap(fields.first);
          tester.view.viewInsets = const FakeViewPadding(bottom: 377);
          await tester.pumpAndSettle();
          if (online) {
            final copy = find.textContaining('trusted GeoJSON');
            expect(
              tester.getTopLeft(fields.first).dy -
                  tester.getBottomLeft(copy).dy,
              greaterThanOrEqualTo(16),
            );
          }
          final submit = find.text(online ? 'Download' : 'Save');
          expect(tester.getBottomLeft(submit).dy, lessThan(415));
          await tester.tap(submit);
          await tester.pumpAndSettle();
          for (var i = 1; i < fields.evaluate().length; i++) {
            expect(
              tester.getTopLeft(fields.at(i)).dy -
                  tester.getBottomLeft(fields.at(i - 1)).dy,
              greaterThanOrEqualTo(16),
            );
          }
          await tester.ensureVisible(fields.last);
          await tester.pumpAndSettle();
          expect(fields.last.hitTestable(), findsOneWidget);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
  testWidgets('download dialog blocks invalid links and requires credit', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(home: RegionPage(open: () async => _TestLibrary([]))),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Import from link'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Download'));
    await tester.pump();
    expect(find.text('Enter a direct HTTPS link'), findsOneWidget);
    expect(find.text('Required'), findsNWidgets(2));
  });
  for (final empty in [true, false]) {
    testWidgets(
      'library loads then shows ${empty ? 'instructions' : 'stored size and attribution'}',
      (tester) async {
        final ready = Completer<RegionLibrary>();
        await tester.pumpWidget(
          MaterialApp(home: RegionPage(open: () => ready.future)),
        );
        expect(find.byType(CircularProgressIndicator), findsOneWidget);
        ready.complete(
          _TestLibrary([
            if (!empty) (id: 1, name: 'Trail', credit: 'Map team', bytes: 1024),
          ]),
        );
        await tester.pumpAndSettle();
        expect(
          find.textContaining(empty ? 'Save an area' : 'Map team · 1 KiB'),
          findsOneWidget,
        );
      },
    );
  }
  test('WGS84 longitude first and malformed or oversized geometry rejected', () {
    final data = FieldRegion.parse(bytes);
    expect(data.lines.single.first.latitude, 2);
    expect(data.lines.single.last.longitude, 3);
    expect(
      FieldRegion.parse(fixture('{"type":"Point","coordinates":[1,2]}'))
          .pins
          .length,
      1,
    );
    expect(
      FieldRegion.parse(
        fixture(
          '{"type":"MultiPolygon","coordinates":[[[[1,2],[1,3],[2,3],[1,2]]]]}',
        ),
      ).lines.length,
      1,
    );
    for (final bad in [
      Uint8List(regionLimit + 1),
      fixture('{"type":"Point","coordinates":[0,91]}'),
      fixture('{"type":"LineString","coordinates":[[1,2]]}'),
      fixture('null'),
    ]) {
      expect(() => FieldRegion.parse(bad), throwsFormatException);
    }
  });
  test('library stores and deletes large maps in bounded reads', () async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final store = await RegionLibrary.open(path: inMemoryDatabasePath);
    addTearDown(store.db.close);
    final large = Uint8List(2100000)..last = 42;
    final id = await store.add('A', 'Credit', large);
    expect((await store.list()).single.bytes, large.length);
    expect((await store.read(id)).last, 42);
    await store.choose(id);
    expect((await store.active())?.id, id);
    await store.choose(null);
    expect(await store.active(), isNull);
    await store.remove(id);
    expect(await store.list(), isEmpty);
  });
  testWidgets('Live switches back from a downloaded area without deleting it', (
    tester,
  ) async {
    final store = _TestLibrary([
      (id: 1, name: 'Trail', credit: 'Tester', bytes: bytes.length),
    ])..choice = 1;
    bool live = false;
    await tester.pumpWidget(
      MaterialApp(
        home: RegionPage(
          open: () async => store,
          activeId: 1,
          onLive: () => live = true,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Downloaded'), findsOneWidget);
    await tester.tap(find.text('Live'));
    await tester.pump();
    expect(store.choice, isNull);
    expect(live, isTrue);
    expect(store.maps, hasLength(1));
  });
  testWidgets('offline view shows credit and requests no network tiles', (
    tester,
  ) async {
    final provider = FakeMapTileProvider();
    await tester.pumpWidget(
      MaterialApp(
        theme: MeshbaseTheme.dark(),
        home: MapPage(
          model: AppModel(),
          tileProvider: provider,
          region: (
            info: (
              id: 1,
              name: 'Trail',
              credit: 'Test map',
              bytes: bytes.length,
            ),
            data: FieldRegion.parse(bytes),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Test map'), findsOneWidget);
    expect(provider.requests, 0);
  });
  testWidgets('unavailable storage is explained', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: RegionPage(open: () async => throw StateError('missing')),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Offline maps unavailable'), findsOneWidget);
  });
}

class _Oversized extends RegionDownload {
  int calls = 0;
  @override
  Future<Uint8List> fetch(Uri uri, void Function(int, int) progress) async {
    calls++;
    progress(areaResponseLimit + 1, -1);
    return Uint8List(0);
  }
}
