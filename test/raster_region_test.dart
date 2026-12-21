import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:file_selector/file_selector.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/core/app_model.dart';
import 'package:meshbase/features/map/map_page.dart';
import 'package:meshbase/features/map/offline_region.dart';
import 'package:meshbase/features/map/raster_region.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'map_helpers.dart';

Future<Uint8List> png(int pixels) async {
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder).drawColor(const Color(0xff557799), ui.BlendMode.src);
  final picture = recorder.endRecording();
  final image = await picture.toImage(pixels, pixels);
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  picture.dispose();
  return bytes!.buffer.asUint8List();
}

Future<void> create(Database db) async {
  await db.execute('CREATE TABLE metadata(name TEXT,value TEXT)');
  await db.execute(
    'CREATE TABLE tiles(zoom_level INTEGER,tile_column INTEGER,tile_row INTEGER,tile_data BLOB)',
  );
  await db.rawInsert(
    "INSERT INTO metadata VALUES('format','png'),('name','Camp'),('attribution','<b>Test map</b>')",
  );
}

Future<int> transfer(
  RegionLibrary store,
  Database db, {
  bool stop = false,
}) async {
  final header = await inspectRaster(db);
  var done = 0;
  return store.importRaster(
    db,
    header,
    header.name,
    header.credit,
    cancelled: () => stop && done > 0,
    progress: (n) => done = n,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfiNoIsolate;
  late RegionLibrary store;
  late Database db;
  setUp(() async {
    store = await RegionLibrary.open(path: inMemoryDatabasePath);
    db = await openDatabase(inMemoryDatabasePath, singleInstance: false);
    await create(db);
  });
  tearDown(() async {
    await db.close();
    await store.db.close();
  });
  test('version one library retains selected GeoJSON', () async {
    final dir = await Directory.systemTemp.createTemp('saved-area-');
    addTearDown(() => dir.delete(recursive: true));
    final path = '${dir.path}/existing.db';
    final previous = await openDatabase(
      path,
      version: 1,
      onCreate: (db, _) async {
        await db.execute(
          'CREATE TABLE regions(id INTEGER PRIMARY KEY AUTOINCREMENT,name TEXT NOT NULL,credit TEXT NOT NULL,content BLOB NOT NULL)',
        );
        await db.execute('CREATE TABLE map_choice(id INTEGER PRIMARY KEY)');
        await db.rawInsert("INSERT INTO regions VALUES(1,'Home','Local',?)", [
          utf8.encode(
            '{"type":"FeatureCollection","features":[{"type":"Feature","geometry":{"type":"Point","coordinates":[4,5]}}]}',
          ),
        ]);
        await db.rawInsert("INSERT INTO map_choice VALUES(1)");
      },
    );
    await previous.close();
    final reopened = await RegionLibrary.open(path: path);
    addTearDown(reopened.db.close);
    expect((await reopened.active())!.name, 'Home');
    expect((await reopened.loadRegion(1)).points.single.latitude, 5);
  });
  test(
    'read-only file import, attribution, TMS conversion and cleanup',
    () async {
      final directory = await Directory.systemTemp.createTemp('test-tiles-');
      addTearDown(() => directory.delete(recursive: true));
      final path = '${directory.path}/test.mbtiles';
      final fileDb = await openDatabase(path);
      await create(fileDb);
      final tile = await png(256);
      for (var i = 0; i < 7; i++) {
        await fileDb.rawInsert('INSERT INTO tiles VALUES(11,327,?,?)', [
          1256 + i,
          tile,
        ]);
      }
      await fileDb.close();
      await withRasterFile(XFile(path), (source, header) async {
        expect(header.credit, 'Test map');
        final id = await transfer(store, source);
        await store.choose(id);
        expect((await store.active())!.bytes, 7 * tile.length);
        final region = await store.loadRegion(id) as RasterRegion;
        expect(await region.tile(327, 791, 11), tile);
        expect(await region.tile(327, 785, 11), tile);
        expect(await region.tile(327, 1256, 11), isNull);
        await store.remove(id);
        expect(await store.active(), isNull);
        expect(await store.db.query('raster_tiles'), isEmpty);
      });
      expect(File(path).existsSync(), isTrue);
    },
  );

  test(
    'cancel, invalid images and bad coordinates leave no partial map',
    () async {
      final tile = await png(512);
      await db.rawInsert('INSERT INTO tiles VALUES(3,1,1,?)', [tile]);
      await expectLater(transfer(store, db, stop: true), throwsStateError);
      for (final invalid in [
        Uint8List(2),
        await png(16),
        Uint8List(rasterTileLimit + 1),
      ]) {
        await db.rawInsert('INSERT INTO tiles VALUES(3,2,1,?)', [invalid]);
        await expectLater(transfer(store, db), throwsFormatException);
        await db.delete('tiles', where: 'tile_column=2');
      }
      await db.rawInsert('INSERT INTO tiles VALUES(3,8,1,?)', [tile]);
      await expectLater(transfer(store, db), throwsFormatException);
      expect(await store.list(), isEmpty);
      expect(await store.db.query('raster_tiles'), isEmpty);
    },
  );

  test('rejects empty, vector and view-backed archives', () async {
    await expectLater(inspectRaster(db), throwsFormatException);
    await db.rawInsert('INSERT INTO tiles VALUES(3,1,1,?)', [Uint8List(2)]);
    await db.execute("UPDATE metadata SET value='pbf' WHERE name='format'");
    await expectLater(inspectRaster(db), throwsFormatException);
    await db.execute("UPDATE metadata SET value='jpg' WHERE name='format'");
    await db.execute('ALTER TABLE tiles RENAME TO original');
    await db.execute('CREATE VIEW tiles AS SELECT * FROM original');
    await expectLater(inspectRaster(db), throwsFormatException);
  });

  testWidgets('raster base shows attribution and never requests live tiles', (
    tester,
  ) async {
    final region = await tester.runAsync(() async {
      await db.rawInsert('INSERT INTO tiles VALUES(3,1,1,?)', [await png(256)]);
      final id = await transfer(store, db);
      return (
        info: (await store.list()).single,
        data: await store.loadRegion(id),
      );
    });
    final provider = FakeMapTileProvider();
    await tester.pumpWidget(
      MaterialApp(
        theme: MeshbaseTheme.dark(),
        home: MapPage(
          model: AppModel(),
          tileProvider: provider,
          region: region!,
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Test map'), findsOneWidget);
    expect(
      tester.widget<TileLayer>(find.byType(TileLayer)).tileProvider,
      isA<RasterProvider>(),
    );
    expect(provider.requests, 0);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
