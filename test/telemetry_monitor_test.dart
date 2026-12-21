import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/core/app_store.dart';
import 'package:meshbase/core/telemetry_monitor.dart';
import 'package:meshbase/features/contacts/telemetry_dashboard.dart';
import 'package:meshbase/features/contacts/telemetry_rule.dart';
import 'package:meshcore_protocol/meshcore_protocol.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  final now = DateTime(2026);
  const rule = SensorRule(
    channel: 1,
    type: 103,
    label: 'temperature',
    name: 'Shed',
    low: 10,
    high: 20,
    hours: 1,
  );
  test('only matching node threshold transitions and one stale alert between readings', () async {
    final db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    await AppStore.createSchema(db);
    final store = AppStore(db);
    addTearDown(store.close);
    final monitor = store.monitor;
    final alerts = <String>[];
    monitor.notify = (id, title, message) async => alerts.add(message);
    await monitor.configure('r', 'n', rule, now);
    Future<void> send(int value, {String node = 'n', int channel = 1}) =>
        store.recordTelemetry(
          'r',
          node,
          now.millisecondsSinceEpoch,
          Uint8List.fromList([channel, 103, 0, value * 10]),
        );
    await send(21, node: 'other');
    await send(21, channel: 2);
    expect(alerts, isEmpty);
    for (final value in [21, 22, 20, 21, 8, 9]) {
      await send(value);
    }
    expect(alerts, hasLength(3));
    expect(alerts.last, contains('below'));
    await monitor.checkStale(now);
    expect(alerts, hasLength(3));
    final later = now.add(const Duration(hours: 2));
    await monitor.checkStale(later);
    await monitor.checkStale(later);
    expect(alerts, hasLength(4));
    await send(15);
    await monitor.checkStale(later);
    expect(alerts, hasLength(5));
    await store.clearTelemetry('r', 'n');
    expect(await monitor.load('r', 'n'), isNull);
  });
  testWidgets('sensor limits stay separated and reachable above keyboard', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 792);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final series = MetricSeries.group([
      (
        time: now,
        entries: parseCayenneLpp(Uint8List.fromList([1, 103, 0, 120])),
      ),
    ], null);
    await tester.pumpWidget(
      MaterialApp(
        theme: MeshbaseTheme.dark(),
        home: SensorRuleDialog(current: rule, series: series, name: 'Shed'),
      ),
    );
    final fields = find.byType(TextField);
    expect(
      tester.getTopLeft(fields.first).dy -
          tester.getBottomLeft(find.textContaining('Latest:')).dy,
      greaterThanOrEqualTo(16),
    );
    expect(
      tester.getTopLeft(fields.last).dy - tester.getBottomLeft(fields.first).dy,
      greaterThanOrEqualTo(16),
    );
    await tester.enterText(fields.first, '5');
    tester.view.viewInsets = const FakeViewPadding(bottom: 377);
    await tester.pumpAndSettle();
    await tester.testTextInput.receiveAction(TextInputAction.next);
    await tester.pumpAndSettle();
    await tester.ensureVisible(fields.last);
    await tester.pumpAndSettle();
    expect(fields.last.hitTestable(), findsOneWidget);
    expect(find.text('Save').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('inverted sensor bounds cannot be saved', (tester) async {
    final series = MetricSeries.group([
      (
        time: now,
        entries: parseCayenneLpp(Uint8List.fromList([1, 103, 0, 120])),
      ),
    ], null);
    await tester.pumpWidget(
      MaterialApp(
        home: SensorRuleDialog(current: rule, series: series, name: 'Shed'),
      ),
    );
    await tester.enterText(find.byType(TextField).first, '30');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Enter a valid range'), findsOneWidget);
  });
}
