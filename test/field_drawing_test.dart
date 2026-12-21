import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/features/map/field_drawing.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const a = LatLng(1, 2), b = LatLng(3, 4), c = LatLng(1, 4);

class _Store extends Fake implements DrawingStore {
  final rows = <FieldDrawing>[];
  @override
  Future<List<FieldDrawing>> list() async => [...rows];
  @override
  Future<void> remove(int id) async => rows.removeWhere((d) => d.id == id);
}

void main() {
  sqfliteFfiInit();
  test('circle focus spans all four sides even when the edge points east', () {
    const centre = LatLng(0, 0), east = LatLng(0, 0.01);
    final bounds = LatLngBounds.fromPoints(
      FieldDrawing(DrawingKind.circle, [centre, east]).focusPoints,
    );
    expect(bounds.north, closeTo(.01, .000001));
    expect(bounds.south, closeTo(-.01, .000001));
    expect(bounds.east, closeTo(.01, .000001));
    expect(bounds.west, closeTo(-.01, .000001));
    expect(FieldDrawing(DrawingKind.route, [a, b]).focusPoints, [a, b]);
  });
  test('routes, boundaries, circles and annotations survive save, reload and delete', () async {
    final db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    addTearDown(db.close);
    final store = DrawingStore(db);
    expect(await store.list(), isEmpty);
    for (final kind in DrawingKind.values) {
      final shape = FieldDrawing(kind, [a, b, c].take(kind.min).toList());
      expect(shape.valid, isTrue);
      final saved = await store.save(shape, 'Camp');
      final restored = (await store.list()).single;
      expect(restored.points, shape.points);
      expect(restored.kind, kind);
      expect(restored.summary, shape.summary);
      await store.remove(saved.id!);
    }
    expect(await store.list(), isEmpty);
    expect(FieldDrawing(DrawingKind.route, [a, a]).valid, isFalse);
    expect(FieldDrawing(DrawingKind.circle, [a]).valid, isFalse);
    expect(
      FieldDrawing(DrawingKind.note, [const LatLng(double.nan, 0)]).valid,
      isFalse,
    );
    expect(FieldDrawing(DrawingKind.boundary, [a, b]).valid, isFalse);
    expect(
      FieldDrawing(
        DrawingKind.route,
        List.generate(129, (i) => LatLng(0, i.toDouble())),
      ).valid,
      isFalse,
    );
  });
  testWidgets('preview renders line, boundary, radius and labelled point', (
    tester,
  ) async {
    final drawings = [
      for (final k in DrawingKind.values)
        FieldDrawing(
          k,
          [a, b, c].take(k.min).toList(),
          id: k.index,
          label: k.title,
        ),
    ];
    await tester.pumpWidget(
      MaterialApp(
        theme: MeshbaseTheme.dark(),
        home: Scaffold(
          body: Builder(
            builder: (context) => FlutterMap(
              options: const MapOptions(initialCenter: a, initialZoom: 3),
              children: [drawingLayers(context, drawings)],
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(
      tester
          .widget<PolylineLayer>(find.byType(PolylineLayer))
          .polylines
          .single
          .points,
      [a, b],
    );
    expect(
      tester
          .widget<PolygonLayer>(find.byType(PolygonLayer))
          .polygons
          .single
          .points,
      [a, b, c],
    );
    expect(
      tester
          .widget<CircleLayer>(find.byType(CircleLayer))
          .circles
          .single
          .useRadiusInMeter,
      isTrue,
    );
    expect(find.byIcon(Icons.place_outlined), findsOneWidget);
  });
  testWidgets('drawing manager handles empty, visibility, confirmed deletion', (
    tester,
  ) async {
    final store = _Store();
    final d = FieldDrawing(DrawingKind.route, [a, b], label: 'Camp', id: 1);
    store.rows.add(d);
    List<FieldDrawing> visible = [];
    await tester.pumpWidget(
      MaterialApp(
        theme: MeshbaseTheme.dark(),
        home: DrawingBrowser(
          store: store,
          active: visible,
          update: (v) => visible = v,
          focus: (_) {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Visible'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Visible'));
    await tester.pumpAndSettle();
    expect(visible.single, d);
    await tester.tap(find.byTooltip('Delete drawing'));
    await tester.pumpAndSettle();
    expect(store.rows, isNotEmpty);
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(visible, isEmpty);
    expect(find.text('No saved drawings'), findsOneWidget);
  });
  testWidgets('crosshair supports add, undo and save at narrow widths', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 600);
    addTearDown(tester.view.reset);
    var center = a;
    var draft = FieldDrawing(DrawingKind.route, []);
    FieldDrawing? result;
    await tester.pumpWidget(
      MaterialApp(
        theme: MeshbaseTheme.dark(),
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => DrawingTools(
              draft: draft,
              center: () => center,
              update: (value) => setState(() => draft = value),
              finish: (value) => result = value,
              save: (d, label) async =>
                  FieldDrawing(d.kind, d.points, label: label, id: 1),
            ),
          ),
        ),
      ),
    );
    Future<void> tap(String label) async {
      await tester.tap(find.byTooltip(label));
      await tester.pumpAndSettle();
    }

    await tap('Add point');
    await tap('Undo point');
    expect(draft.points, isEmpty);
    await tap('Add point');
    center = b;
    await tap('Add point');
    await tap('Save drawing');
    await tester.enterText(find.byType(TextField), 'To base');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(result!.points, [a, b]);
    expect(result!.label, 'To base');
  });
}
