import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/core/radio/radio_controller.dart';
import 'package:meshbase/features/map/coverage_page.dart';
import 'package:meshcore_protocol/meshcore_protocol.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _Db implements Database {
  @override
  Future<void> execute(String sql, [List<Object?>? arguments]) async {}
  @override
  Future<List<Map<String, Object?>>> rawQuery(
    String sql, [
    List<Object?>? arguments,
  ]) async => [];
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  sqfliteFfiInit();
  test(
    'only fresh fixes are matched to packet logs, no packet bytes stored',
    () async {
      final db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
      addTearDown(db.close);
      await CoverageLog.prepare(db);
      final log = CoverageLog();
      final now = DateTime.now();
      final fix = Position(
        longitude: 2,
        latitude: 1,
        timestamp: now,
        accuracy: 8,
        altitude: 0,
        altitudeAccuracy: 0,
        heading: 0,
        headingAccuracy: 0,
        speed: 0,
        speedAccuracy: 0,
      );
      final rx = LogRxReceived(
        LogRxDataPush(snr: 3, rssi: -80, data: Uint8List.fromList([23])),
      );
      expect(log.record(fix, now.add(const Duration(minutes: 1)), rx), isFalse);
      expect(
        log.record(fix, now.subtract(const Duration(seconds: 1)), rx),
        isFalse,
      );
      expect(log.record(fix, now, rx), isTrue);
      await log.save(db);
      final id = (await CoverageLog.sessions(db)).single['session'] as int;
      final point = (await CoverageLog.samples(db, id)).single;
      expect(
        point.keys,
        unorderedEquals([
          'session',
          'lat',
          'lon',
          'fix',
          'heard',
          'snr',
          'rssi',
          'accuracy',
        ]),
      );
      expect(point['accuracy'], 8);
      expect(point['rssi'], -80);
      await CoverageLog.delete(db, id);
      expect(await CoverageLog.sessions(db), isEmpty);
    },
  );
  testWidgets('recording is never automatic', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: CoveragePage(db: _Db(), events: const Stream.empty()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Start recording'), findsOneWidget);
    expect(find.text('No saved sessions'), findsOneWidget);
  });
}
