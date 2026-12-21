import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/core/app_model.dart';
import 'package:meshbase/features/map/field_trace.dart';
import 'package:meshcore_protocol/meshcore_protocol.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'fixtures.dart';

void main() {
  testWidgets(
    'replay retains missing hops without moving to guessed positions',
    (tester) async {
      final focused = <LatLng>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TraceReplay(
              trace: FieldTrace(
                'Trail',
                DateTime(2026),
                ['c470', 'ffff'],
                [-1, 3],
                4,
              ),
              model: testModel(),
              focus: focused.add,
              close: () {},
            ),
          ),
        ),
      );
      await tester.tap(find.byTooltip('Next hop'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Hop 2 of 2'), findsOneWidget);
      expect(find.textContaining('Position unknown'), findsOneWidget);
      expect(focused, isEmpty);
      await tester.tap(find.byTooltip('Previous hop'));
      await tester.pumpAndSettle();
      expect(focused, hasLength(1));
    },
  );
  sqfliteFfiInit();
  test(
    'trace width comes from flags; history scoped per radio and bounded',
    () async {
      final db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
      addTearDown(db.close);
      final trace = TraceData(
        pathLength: 4,
        flags: 1,
        tag: 0,
        authCode: 0,
        pathHashes: Uint8List.fromList([0xc4, 0x70, 0xff, 0xff]),
        hopSnrs: [-1.25, 3.25],
        snrToNode: 4.5,
      );
      for (var i = 0; i < 31; i++) {
        await FieldTrace.save(db, 'self', '$i', trace);
      }
      expect(await FieldTrace.list(db, 'other'), isEmpty);
      final history = await FieldTrace.list(db, 'self');
      expect(history.length, 30);
      expect(history.first.hashes, ['c470', 'ffff']);
      final hops = history.first.resolve(testModel());
      expect(hops.first.point, isNotNull);
      expect(hops.first.label, contains('-1.25 dB'));
      expect(hops.last.point, isNull);
      final ambiguous = AppModel(
        contacts: [
          ...testModel().contacts,
          const ContactView(
            id: 'other',
            name: 'Other',
            type: ContactType.repeater,
            publicKeyHex: 'c470ffff',
          ),
        ],
      );
      expect(history.first.resolve(ambiguous).first.point, isNull);
    },
  );
  testWidgets('compare measured hops and distinguish uncertain matches', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: TraceBrowser(
          model: testModel(),
          items: [
            FieldTrace('Trail', DateTime(2026), ['c470', 'ffff'], [-1, 3], 4),
          ],
          clear: () async {},
        ),
      ),
    );
    await tester.tap(find.text('Trail · 2 hops'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Possible North repeater'), findsOneWidget);
    expect(find.text('Position unknown'), findsOneWidget);
    expect(find.text('Show numbered hops'), findsOneWidget);
  });
}
