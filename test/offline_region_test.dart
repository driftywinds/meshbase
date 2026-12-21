import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/core/app_model.dart';
import 'package:meshbase/features/map/map_page.dart';
import 'package:meshbase/features/map/offline_region.dart';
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
  @override
  Future<List<RegionInfo>> list() async => maps;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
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
      find.widgetWithText(OutlinedButton, 'Download region'),
    );
    final second = tester.getRect(
      find.widgetWithText(FilledButton, 'Import GeoJSON'),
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
  testWidgets('download dialog blocks invalid links and requires credit', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(home: RegionPage(open: () async => _TestLibrary([]))),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Download region'));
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
    await store.remove(id);
    expect(await store.list(), isEmpty);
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
