import 'dart:convert';

import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite/sqflite.dart';

import '../../app/theme/meshbase_theme.dart';
import '../../app/widgets/adaptive_title.dart';
import '../../app/widgets/manual_help.dart';
import '../../app/widgets/mesh_widgets.dart';
import '../../core/strings.dart';
import '../settings/input_dialog.dart';
import 'field_trail.dart';
import 'trail_page.dart';

enum DrawingKind {
  route(Icons.route, 2, 128),
  boundary(Icons.pentagon_outlined, 3, 128),
  circle(Icons.circle_outlined, 2, 2),
  note(Icons.place_outlined, 1, 1);

  const DrawingKind(this.icon, this.min, this.max);
  String get title => switch (this) {
    DrawingKind.route => strings.fieldDrawingRoute,
    DrawingKind.boundary => strings.fieldDrawingBoundary,
    DrawingKind.circle => strings.fieldDrawingCircle,
    DrawingKind.note => strings.fieldDrawingAnnotatedPoint,
  };
  final IconData icon;
  final int min, max;
}

class FieldDrawing {
  FieldDrawing(this.kind, this.points, {this.label = '', this.id});
  final DrawingKind kind;
  final List<LatLng> points;
  final String label;
  final int? id;

  double get length {
    const distance = Distance(calculator: Haversine(), roundResult: false);
    var value = 0.0;
    for (var i = 1; i < points.length; i++) {
      value += distance(points[i - 1], points[i]);
    }
    if (kind == DrawingKind.boundary && points.length >= 3)
      value += distance(points.last, points.first);
    return value;
  }

  List<LatLng> get focusPoints {
    if (kind != DrawingKind.circle || points.length != 2) return points;
    const distance = Distance(calculator: Haversine(), roundResult: false);
    final radius = length;
    return [
      for (final bearing in [0, 90, 180, -90])
        distance.offset(points.first, radius, bearing),
    ];
  }

  String get summary {
    if (kind == DrawingKind.note) return kind.title;
    final meters = length;
    final size = meters >= 1000
        ? strings.fieldDrawingKm((meters / 1000).toStringAsFixed(2))
        : '${meters.round()} m';
    return switch (kind) {
      DrawingKind.circle => strings.fieldDrawingRadius(size),
      DrawingKind.boundary => strings.fieldDrawingPerimeter(size),
      _ => strings.fieldDrawingRoute2(size),
    };
  }

  bool get valid =>
      points.length >= kind.min &&
      points.length <= kind.max &&
      points.toSet().length == points.length &&
      points.every(validFieldPoint) &&
      (kind == DrawingKind.note || length >= 1);
}

class DrawingStore {
  DrawingStore(this.db);
  final Database db;
  static const limit = 100;
  Future<List<FieldDrawing>> list() async {
    await db.execute(
      'CREATE TABLE IF NOT EXISTS drawings(id INTEGER PRIMARY KEY AUTOINCREMENT,kind TEXT,label TEXT,points TEXT)',
    );
    return [
      for (final row in await db.query('drawings', orderBy: 'id DESC'))
        FieldDrawing(
          DrawingKind.values.byName(row['kind'] as String),
          [
            for (final pair in jsonDecode(row['points'] as String) as List)
              LatLng(pair[0] as double, pair[1] as double),
          ],
          label: row['label'] as String,
          id: row['id'] as int,
        ),
    ];
  }

  Future<FieldDrawing> save(FieldDrawing item, String label) async {
    if (!item.valid || label.trim().isEmpty || label.length > 120)
      throw const FormatException();
    final id = await db.transaction((txn) async {
      if ((Sqflite.firstIntValue(
                await txn.rawQuery('SELECT COUNT(*) FROM drawings'),
              ) ??
              0) >=
          limit)
        throw StateError('Drawing limit');
      return txn.insert('drawings', {
        'kind': item.kind.name,
        'label': label.trim(),
        'points': jsonEncode([
          for (final p in item.points) [p.latitude, p.longitude],
        ]),
      });
    });
    return FieldDrawing(
      item.kind,
      List.unmodifiable(item.points),
      label: label.trim(),
      id: id,
    );
  }

  Future<void> remove(int id) =>
      db.delete('drawings', where: 'id=?', whereArgs: [id]);
}

Widget drawingLayers(BuildContext context, List<FieldDrawing> items) {
  final accent = context.palette.accent;
  final fill = accent.withValues(alpha: 0.18);
  return Stack(
    children: [
      PolygonLayer(
        polygons: [
          for (final d in items)
            if (d.kind == DrawingKind.boundary && d.points.length >= 3)
              Polygon(
                points: d.points,
                color: fill,
                borderColor: accent,
                borderStrokeWidth: 3,
              ),
        ],
      ),
      CircleLayer(
        circles: [
          for (final d in items)
            if (d.kind == DrawingKind.circle && d.points.length == 2)
              CircleMarker(
                point: d.points.first,
                radius: d.length,
                useRadiusInMeter: true,
                color: fill,
                borderColor: accent,
                borderStrokeWidth: 3,
              ),
        ],
      ),
      PolylineLayer(
        polylines: [
          for (final d in items)
            if (d.points.length >= 2 &&
                (d.kind == DrawingKind.route ||
                    d.kind == DrawingKind.boundary && d.points.length == 2))
              Polyline(points: d.points, color: accent, strokeWidth: 4),
        ],
      ),
      MarkerLayer(
        markers: [
          for (final d in items)
            if (d.points.isNotEmpty) ...[
              if (d.id == null)
                for (final p in d.points)
                  Marker(
                    point: p,
                    width: 12,
                    height: 12,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: accent,
                        border: Border.all(
                          color: context.palette.surface,
                          width: 2,
                        ),
                      ),
                    ),
                  )
              else
                Marker(
                  point: d.points.first,
                  width: 36,
                  height: 36,
                  child: Tooltip(
                    triggerMode: TooltipTriggerMode.tap,
                    message: '${d.label}\n${d.summary}',
                    child: CircleAvatar(
                      backgroundColor: context.palette.surfaceRaised,
                      child: Icon(d.kind.icon, color: accent, size: 20),
                    ),
                  ),
                ),
            ],
        ],
      ),
    ],
  );
}

class DrawingBrowser extends StatefulWidget {
  const DrawingBrowser({
    required this.store,
    required this.active,
    required this.update,
    required this.focus,
    super.key,
  });
  final DrawingStore store;
  final List<FieldDrawing> active;
  final ValueChanged<List<FieldDrawing>> update;
  final ValueChanged<FieldDrawing> focus;
  @override
  State<DrawingBrowser> createState() => _DrawingBrowserState();
}

class _DrawingBrowserState extends State<DrawingBrowser> {
  late final active = [...widget.active];
  late Future<List<FieldDrawing>> items = widget.store.list();
  void _toggle(FieldDrawing d, bool show) {
    setState(() {
      active.removeWhere((x) => x.id == d.id);
      if (show) active.add(d);
    });
    widget.update([...active]);
  }

  Future<void> _remove(FieldDrawing d) async {
    if (!await confirmField(
          context,
          strings.fieldDrawingDeleteDrawing,
          d.label,
          strings.coverageDelete,
        ) ||
        !mounted)
      return;
    try {
      await widget.store.remove(d.id!);
      if (!mounted) return;
      _toggle(d, false);
      setState(() => items = widget.store.list());
    } on Object {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(strings.fieldDrawingCouldNotDeleteDrawing)),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.messages;
    return Scaffold(
      appBar: AppBar(
        title: AdaptiveTitle(strings.fieldDrawingDrawings),
        actions: const [ManualHelpButton(ManualTopic.trails)],
      ),
      body: SafeArea(
        child: FutureBuilder(
          future: items,
          builder: (context, snapshot) {
            if (snapshot.hasError)
              return Center(
                child: TextButton(
                  onPressed: () => setState(() => items = widget.store.list()),
                  child: Text(strings.fieldDrawingCouldNotLoadDrawingsRetry),
                ),
              );
            final list = snapshot.data;
            if (list == null)
              return const Center(child: CircularProgressIndicator());
            return ListView(
              padding: const EdgeInsets.only(bottom: 24),
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Text(strings.fieldDrawingPanTheMapAndPlacePoints),
                ),
                SectionHeader(strings.fieldDrawingNewDrawing),
                if (list.length >= DrawingStore.limit)
                  ListTile(
                    title: Text(strings.fieldDrawingDeleteADrawingToAddAnother),
                  )
                else
                  MeshCard(
                    children: [
                      for (final kind in DrawingKind.values)
                        ListTile(
                          leading: Icon(kind.icon),
                          title: Text(kind.title),
                          trailing: const Icon(Icons.add),
                          onTap: () => Navigator.pop(context, kind),
                        ),
                    ],
                  ),
                SectionHeader(strings.fieldDrawingSavedDrawings),
                if (list.isEmpty)
                  ListTile(title: Text(strings.fieldDrawingNoSavedDrawings)),
                for (final d in list)
                  MeshCard(
                    children: [
                      ListTile(
                        title: Text(d.label),
                        subtitle: Text(d.summary),
                        leading: Icon(d.kind.icon),
                        onTap: () {
                          _toggle(d, true);
                          widget.focus(d);
                        },
                      ),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: SwitchListTile(
                              title: Text(strings.fieldDrawingVisible),
                              value: active.any((x) => x.id == d.id),
                              onChanged: (v) => _toggle(d, v),
                            ),
                          ),
                          IconButton(
                            tooltip: strings.fieldDrawingDeleteDrawing2,
                            onPressed: () => _remove(d),
                            icon: const Icon(Icons.delete_outline),
                          ),
                        ],
                      ),
                    ],
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class DrawingTools extends StatefulWidget {
  const DrawingTools({
    required this.draft,
    required this.center,
    required this.update,
    required this.finish,
    required this.save,
    super.key,
  });
  final FieldDrawing draft;
  final LatLng Function() center;
  final ValueChanged<FieldDrawing> update;
  final ValueChanged<FieldDrawing?> finish;
  final Future<FieldDrawing> Function(FieldDrawing, String) save;
  @override
  State<DrawingTools> createState() => _DrawingToolsState();
}

class _DrawingToolsState extends State<DrawingTools> {
  bool busy = false;
  Future<void> _save() async {
    final draft = widget.draft;
    final label = await promptText(
      context,
      title: draft.kind == DrawingKind.note
          ? strings.fieldDrawingAnnotation
          : strings.fieldDrawingDrawingName,
      helper: draft.summary,
      validator: (s) => s.trim().isEmpty || s.length > 120
          ? strings.fieldDrawingEnter1To120Characters
          : null,
    );
    if (label == null || !mounted) return;
    setState(() => busy = true);
    try {
      final result = await widget.save(draft, label);
      if (mounted) widget.finish(result);
    } on Object {
      if (mounted) {
        setState(() => busy = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(strings.fieldDrawingCouldNotSaveDrawing)),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.messages;
    final d = widget.draft;
    final points = d.points;
    final full = points.length >= d.kind.max;
    final hint = d.kind == DrawingKind.circle && !full
        ? (points.isEmpty
              ? strings.fieldDrawingPlaceCentre
              : strings.fieldDrawingPlaceEdge)
        : points.length < d.kind.min
        ? strings.fieldDrawingAddMore(d.kind.min - points.length)
        : d.summary;
    return SafeArea(
      child: Align(
        alignment: Alignment.bottomCenter,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 34),
          child: Material(
            color: context.palette.surfaceRaised,
            borderRadius: BorderRadius.circular(20),
            child: AbsorbPointer(
              absorbing: busy,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(hint, style: Theme.of(context).textTheme.labelLarge),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        IconButton(
                          tooltip: strings.fieldDrawingCancelDrawing,
                          icon: const Icon(Icons.close),
                          onPressed: () async {
                            if (points.isEmpty ||
                                await confirmField(
                                  context,
                                  strings.fieldDrawingDiscardDrawing,
                                  strings.fieldDrawingUnsavedPointsWillBeLost,
                                  strings.coverageDiscard,
                                )) {
                              if (mounted) widget.finish(null);
                            }
                          },
                        ),
                        IconButton(
                          tooltip: strings.fieldDrawingUndoPoint,
                          icon: const Icon(Icons.undo),
                          onPressed: points.isEmpty
                              ? null
                              : () => widget.update(
                                  FieldDrawing(
                                    d.kind,
                                    points.sublist(0, points.length - 1),
                                  ),
                                ),
                        ),
                        IconButton.filled(
                          tooltip: strings.fieldDrawingAddPoint,
                          icon: const Icon(Icons.add),
                          onPressed: full
                              ? null
                              : () {
                                  final p = widget.center();
                                  if (!validFieldPoint(p) ||
                                      points.contains(p)) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          strings
                                              .fieldDrawingMoveTheMapToADifferent,
                                        ),
                                      ),
                                    );
                                    return;
                                  }
                                  widget.update(
                                    FieldDrawing(d.kind, [...points, p]),
                                  );
                                },
                        ),
                        IconButton(
                          tooltip: strings.fieldDrawingSaveDrawing,
                          icon: const Icon(Icons.check),
                          onPressed: d.valid ? _save : null,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
