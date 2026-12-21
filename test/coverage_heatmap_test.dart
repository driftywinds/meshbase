import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/features/map/coverage_heatmap.dart';

Map<String, Object> sample(
  int power,
  double ratio,
  int heard, {
  double lat = 28.5,
}) => {
  'lat': lat,
  'lon': 77.25,
  'accuracy': heard == 1 ? 4 : 8,
  'rssi': power,
  'snr': ratio,
  'heard': heard,
};

void main() {
  test('cells retain measured means, accuracy and last observation without filling gaps', () {
    final grid = coverageGrid([
      sample(-80, 2, 2),
      sample(-100, -4, 1),
      sample(-110, -12, 3, lat: 28.55),
    ]);
    expect(grid, hasLength(2));
    final cell = grid[cellAt(const LatLng(28.5, 77.25))]!;
    expect(cell.rssi, -90);
    expect(cell.snr, -1);
    expect(cell.latest, 2);
    expect(cell.worstAccuracy, 8);
    expect(cellAt(cell.centre), cell.id);
    expect(grid[cellAt(const LatLng(28.53, 77.25))], isNull);
    expect(cellAt(const LatLng(-40, 180)), cellAt(const LatLng(-40, -180)));
  });

  testWidgets(
    'switch metric and compare saved sessions without changing viewport',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          theme: MeshbaseTheme.dark(),
          home: CoverageHeatmap(
            sessions: const [2000, 1000],
            load: (id) async =>
                coverageGrid([sample(id == 2000 ? -85 : -110, 3, id)]),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('SNR'));
      await tester.pumpAndSettle();
      expect(find.text('≤-15 dB'), findsOneWidget);
      await tester.tap(find.byType(DropdownButton<int>));
      await tester.pumpAndSettle();
      await tester.tap(
        find
            .text(
              DateTime.fromMillisecondsSinceEpoch(1000)
                  .toString()
                  .split('.')
                  .first,
            )
            .last,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byType(FlutterMap));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      expect(find.textContaining('-110.0 dBm'), findsOneWidget);
      expect(find.textContaining('-85.0 dBm'), findsOneWidget);
    },
  );
}
