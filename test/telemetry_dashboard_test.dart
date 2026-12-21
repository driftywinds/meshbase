import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/core/app_store.dart';
import 'package:meshbase/features/contacts/telemetry_dashboard.dart';
import 'package:meshcore_protocol/meshcore_protocol.dart';

List<TelemetrySample> samples() => [
  for (final day in [5, 1, 2])
    (
      time: DateTime(2020, 1, day),
      entries: parseCayenneLpp(
        Uint8List.fromList([1, 103, 0, day * 10, 2, 116, 0, day]),
      ),
    ),
];
void main() {
  test('CSV contains UTC component rows in sample order', () {
    final csv = telemetryCsv(samples());
    final rows = csv.trim().split('\r\n');
    expect(rows, hasLength(7));
    expect(rows[1], contains('Z,1,103,temperature,1,5.0,'));
    expect(rows[2], contains('Z,2,116,voltage,1,0.05,'));
  });
  testWidgets('export warns about location before copying anything', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: MeshbaseTheme.dark(),
        home: SensorDashboard(name: 'Station', samples: samples()),
      ),
    );
    await tester.tap(find.byTooltip('Copy CSV'));
    await tester.pumpAndSettle();
    expect(find.textContaining('precise locations'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Copy CSV?'), findsNothing);
  });
  test('chronological statistics, time window, voltage change and missing intervals', () {
    final data = MetricSeries.group(samples(), null);
    final first = data.values.first;
    expect(first.mean, closeTo(8 / 3, .0001));
    expect(first.low, 1);
    expect(first.high, 5);
    expect(first.gaps(const Duration(days: 1)), 1);
    expect(first.stale(DateTime(2020, 1, 6), const Duration(hours: 1)), isTrue);
    expect(data.values.last.change, closeTo(.04, .0001));
    expect(
      MetricSeries.group(
        samples(),
        DateTime(2020, 1, 5),
      ).values.first.points.length,
      1,
    );
  });
  testWidgets('compare channels and handle empty time ranges', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: MeshbaseTheme.dark(),
        home: SensorDashboard(name: 'Station', samples: samples()),
      ),
    );
    expect(find.textContaining('Average'), findsWidgets);
    await tester.tap(find.text('24h'));
    await tester.pumpAndSettle();
    expect(find.text('No readings in this range.'), findsOneWidget);
  });
}
