import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/features/map/map_markers.dart';
import 'package:meshbase/features/map/terrain.dart';
import 'package:meshbase/features/map/terrain_page.dart';

Uint8List grid() => Uint8List(1201 * 1201 * 2);

void main() {
  const a = LatLng(0.5, 0.45), b = LatLng(0.5, 0.55);
  test(
    'signed big endian samples run north to south with southwest origin',
    () {
      final bytes = grid();
      final data = ByteData.sublistView(bytes);
      data.setInt16(0, -87);
      data.setInt16(bytes.length - 2, 567);
      final tile = TerrainTile.read('s01w002.HGT', bytes);
      expect(tile.elevation(const LatLng(0, -2)), -87);
      expect(tile.elevation(const LatLng(-1, -1)), 567);
      expect(tile.elevation(a), isNull);
      expect(TerrainTile.nameAt(const LatLng(-.3, -1.1)), tile.name);
      expect(
        () => TerrainTile.read('n91e002.hgt', bytes),
        throwsFormatException,
      );
      expect(
        () => TerrainTile.read('n01e002.zip', bytes),
        throwsFormatException,
      );
      expect(
        () => TerrainTile.read('n01e002.hgt', Uint8List(4)),
        throwsFormatException,
      );
    },
  );
  test('curvature obstructs low tips and a ridge blocks higher tips', () {
    final bytes = grid();
    final tile = TerrainTile.read('N00E000.hgt', bytes);
    TerrainProfile estimate(double mast) =>
        TerrainProfile.estimate([tile], a, b, mast, mast);
    expect(estimate(1).clearance, isNegative);
    final flat = estimate(10);
    expect(flat.metres, closeTo(11119, 2));
    expect(
      flat.clearance,
      closeTo(10 - flat.metres * flat.metres / (8 * 6371000), .01),
    );
    ByteData.sublistView(bytes).setInt16((600 * 1201 + 600) * 2, 20);
    expect(estimate(10).clearance, lessThan(-10));
    ByteData.sublistView(bytes).setInt16((600 * 1201 + 600) * 2, -32768);
    expect(() => estimate(10), throwsFormatException);
  });
  test('missing coverage, duplicate points and invalid heights cannot yield a profile', () {
    final t = TerrainTile.read('N00E000.hgt', grid());
    expect(
      () => TerrainProfile.estimate([t], a, a, 2, 2),
      throwsFormatException,
    );
    expect(
      () => TerrainProfile.estimate([t], a, b, double.nan, 2),
      throwsFormatException,
    );
    expect(
      () => TerrainProfile.estimate([t], a, b, 2, -1),
      throwsFormatException,
    );
    const c = LatLng(.5, 1.1);
    expect(
      () => TerrainProfile.estimate([t], a, c, 2, 2),
      throwsFormatException,
    );
    final next = TerrainTile.read('N00E001.hgt', grid());
    expect(
      TerrainProfile.estimate([t, next], a, c, 2, 2).clearance,
      isNegative,
    );
  });
  testWidgets(
    'choose a node, report invalid file, estimate and invalidate stale profile',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 700);
      addTearDown(tester.view.reset);
      var valid = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: MeshbaseTheme.dark(),
          home: TerrainPage(
            nodes: const [
              MapMarker(
                id: 'self',
                kind: MapMarkerKind.self,
                label: 'Home',
                kindLabel: 'Self',
                point: a,
              ),
              MapMarker(
                id: 'peer',
                kind: MapMarkerKind.chat,
                label: 'Camp',
                kindLabel: 'Chat',
                point: b,
              ),
            ],
            pick: () async => XFile.fromData(
              valid ? grid() : Uint8List(2),
              name: 'N00E000.hgt',
              path: 'N00E000.hgt',
            ),
          ),
        ),
      );
      Future<void> press(Finder f) async {
        await tester.ensureVisible(f);
        await tester.pumpAndSettle();
        await tester.tap(f);
        await tester.pumpAndSettle();
      }

      expect(find.text('Experimental'), findsOneWidget);
      await press(find.byTooltip('Choose End node'));
      await press(find.text('Camp'));
      expect(find.text('End · Camp'), findsOneWidget);
      await press(find.text('Add HGT tile'));
      expect(find.textContaining('uncompressed'), findsOneWidget);
      valid = true;
      await press(find.text('Add HGT tile'));
      await press(find.text('Estimate line of sight'));
      expect(find.text('Possible terrain obstruction'), findsOneWidget);
      await press(find.byTooltip('Remove N00E000.hgt'));
      expect(find.text('Possible terrain obstruction'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
