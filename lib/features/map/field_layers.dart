import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshcore_protocol/meshcore_protocol.dart';
import 'package:sqflite/sqflite.dart';

import '../../app/theme/meshbase_theme.dart';
import '../../core/app_model.dart';
import '../../core/app_store.dart';
import '../../core/radio/radio_controller.dart';
import '../../core/strings.dart';
import 'coverage_heatmap.dart';
import 'coverage_page.dart';
import 'field_drawing.dart';
import 'field_trace.dart';
import 'field_trail.dart';
import 'map_markers.dart';
import 'terrain_page.dart';
import 'trail_page.dart';

typedef FieldPin = ({String label, LatLng point});

enum FieldMapTool { offlineMaps, waypoint, trails, coverage }

enum FieldKind {
  waypoint(Icons.flag_outlined),
  shared(Icons.chat_bubble_outline),
  activity(Icons.schedule),
  sensor(Icons.sensors),
  coverage(Icons.radar),
  trace(Icons.route_outlined);

  const FieldKind(this.icon);
  String get title => switch (this) {
    FieldKind.waypoint => strings.fieldLayersPrivateWaypoints,
    FieldKind.shared => strings.fieldLayersSharedCoordinates,
    FieldKind.activity => strings.fieldLayersAdvertsInTheLastHour,
    FieldKind.sensor => strings.fieldLayersTelemetryGPS,
    FieldKind.coverage => strings.fieldLayersCoverageSession,
    FieldKind.trace => strings.fieldLayersObservedPaths,
  };
  final IconData icon;
}

class FieldStore {
  static Future<Database> open({String path = 'field_notes.db'}) =>
      openDatabase(
        path,
        version: 1,
        onCreate: (db, _) async {
          await db.execute(
            'CREATE TABLE pins(id INTEGER PRIMARY KEY AUTOINCREMENT,label TEXT,lat REAL,lon REAL)',
          );
        },
      );
  static Future<void> add(Database db, FieldPin pin) => db.insert('pins', {
    'label': pin.label,
    'lat': pin.point.latitude,
    'lon': pin.point.longitude,
  });

  /// The sheet may have reopened from a snapshot with no row IDs.
  /// Resolve by coordinates and label, deleting only one identical pin.
  static Future<void> remove(Database db, FieldPin pin) => db.rawDelete(
    'DELETE FROM pins WHERE id=(SELECT id FROM pins WHERE label=? AND lat=? AND lon=? ORDER BY id DESC LIMIT 1)',
    [pin.label, pin.point.latitude, pin.point.longitude],
  );
  static Future<Map<int, FieldPin>> pins(Database db) async => {
    for (final row in await db.query('pins', orderBy: 'id DESC'))
      row['id'] as int: (
        label: row['label'] as String,
        point: LatLng(row['lat'] as double, row['lon'] as double),
      ),
  };
}

final _pair = RegExp(
  r'^(?:geo:)?(-?\d{1,2}(?:\.\d+)?),\s*(-?\d{1,3}(?:\.\d+)?)$',
  caseSensitive: false,
);
LatLng? sharedPoint(String text) {
  final match = _pair.firstMatch(text.trim());
  if (match == null) return null;
  final lat = double.parse(match[1]!), lon = double.parse(match[2]!);
  return lat.abs() <= 85.05112878 && lon.abs() <= 180 ? LatLng(lat, lon) : null;
}

List<FieldPin> sharedPins(AppModel model) {
  final pins = <FieldPin>[];
  final sources = {
    for (final c in model.contacts) 'contact:${c.id}': c.name,
    for (final c in model.channels)
      c.key: strings.fieldLayersUnverifiedChannel(c.name),
  };
  for (final entry in sources.entries) {
    for (final m in model.messagesFor(entry.key).reversed) {
      if (m.isOutbound || m.txtType != 0) continue;
      final point = sharedPoint(m.text);
      if (point != null)
        pins.add((label: '${entry.value} · ${m.time}', point: point));
      if (pins.length >= 250) return pins;
    }
  }
  return pins;
}

List<FieldPin> activityPins(AppModel model, DateTime now) => [
  for (final marker in mapMarkersFromModel(model))
    if (!marker.isSelf)
      if (model.contactById(marker.id)?.lastAdvert case final time?)
        if (!time.isAfter(now) &&
            now.difference(time) < const Duration(hours: 1))
          (
            label: strings.fieldLayersAdvert(marker.label, time),
            point: marker.point,
          ),
];

Future<List<FieldPin>> gpsPins(AppModel model, AppStore? store) async {
  final radio = model.device?.publicKeyHex.toLowerCase();
  if (store == null || radio == null)
    throw StateError(strings.fieldLayersNoSavedRadio);
  final peers = {
    radio: strings.fieldLayersSelf,
    for (final c in model.contacts) c.publicKeyHex.toLowerCase(): c.name,
  };
  final points = <FieldPin>[];
  for (final node in peers.entries) {
    for (final sample in await store.loadTelemetry(radio, node.key)) {
      final gps = sample.entries
          .where((e) => e.kind == CayenneLppKind.gps)
          .firstOrNull;
      if (gps == null) continue;
      if (gps.values[0].abs() <= 85.05112878 && gps.values[1].abs() <= 180)
        points.add((
          label: strings.fieldLayersGPS(node.value, sample.time),
          point: LatLng(gps.values[0], gps.values[1]),
        ));
      break;
    }
  }
  return points;
}

class FieldLayers extends StatefulWidget {
  const FieldLayers({
    required this.camera,
    required this.model,
    required this.store,
    required this.initial,
    this.events,
    this.coverageBackdrop,
    this.initialTool,
    this.replay,
    this.trail,
    this.onTrail,
    this.drawings = const [],
    this.onDrawings,
    this.onDraw,
    required this.onUpdate,
    super.key,
  });
  final List<FieldDrawing> drawings;
  final ValueChanged<List<FieldDrawing>>? onDrawings;
  final ValueChanged<DrawingKind>? onDraw;
  final TrailSelection? trail;
  final ValueChanged<TrailSelection?>? onTrail;
  final MapController camera;
  final AppModel model;
  final AppStore? store;
  final Stream<RadioEvent>? events;
  final CoverageBackdrop? coverageBackdrop;
  final FieldMapTool? initialTool;
  final ValueChanged<FieldTrace>? replay;
  final Map<FieldKind, List<FieldPin>> initial;
  final ValueChanged<Map<FieldKind, List<FieldPin>>> onUpdate;
  @override
  State<FieldLayers> createState() => _FieldLayersState();
}

class _FieldLayersState extends State<FieldLayers> {
  late final selected = {...widget.initial};
  String? error;
  bool busy = false;

  late TrailSelection? trail = widget.trail;
  late List<FieldDrawing> drawings = widget.drawings;
  Future<void> _drawings() async {
    setState(() => busy = true);
    try {
      final store = DrawingStore(await FieldStore.open());
      if (!mounted) return;
      var focused = false;
      final kind = await Navigator.push<DrawingKind>(
        context,
        MaterialPageRoute(
          builder: (c) => DrawingBrowser(
            store: store,
            active: drawings,
            update: (items) {
              if (!mounted) return;
              setState(() => drawings = items);
              widget.onDrawings?.call(items);
            },
            focus: (item) {
              if (item.points.length == 1) {
                widget.camera.move(item.points.first, 15);
              } else {
                widget.camera.fitCamera(
                  CameraFit.coordinates(
                    coordinates: item.focusPoints,
                    padding: const EdgeInsets.all(60),
                    maxZoom: 15,
                  ),
                );
              }
              focused = true;
              Navigator.pop(c);
            },
          ),
        ),
      );
      if (!mounted) return;
      if (kind != null) widget.onDraw?.call(kind);
      if (focused || kind != null) Navigator.pop(context);
    } on Object {
      error = strings.fieldLayersCouldNotOpenDrawings;
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _trails() async {
    setState(() => busy = true);
    try {
      final store = TrailStore(await FieldStore.open());
      if (!mounted) return;
      final close = await Navigator.push<bool>(
        context,
        MaterialPageRoute(
          builder: (_) => TrailPage(
            store: store,
            selected: trail?.id,
            onSelect: (item) {
              if (!mounted) return;
              setState(() => trail = item);
              widget.onTrail?.call(item);
              if (item != null) {
                final points = item.trail.segments
                    .expand((s) => s)
                    .map((f) => f.point)
                    .toList();
                if (points.length == 1) {
                  widget.camera.move(points.first, 15);
                } else {
                  widget.camera.fitCamera(
                    CameraFit.coordinates(
                      coordinates: points,
                      padding: const EdgeInsets.all(60),
                      maxZoom: 15,
                    ),
                  );
                }
              }
            },
          ),
        ),
      );
      if (close == true && mounted) Navigator.pop(context);
    } on Object {
      error = strings.fieldLayersCouldNotOpenTrails;
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  void initState() {
    super.initState();
    if (widget.initialTool == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || ModalRoute.isCurrentOf(context) != true) return;
      switch (widget.initialTool) {
        case FieldMapTool.trails:
          _trails();
        case FieldMapTool.coverage:
          _change(FieldKind.coverage, true);
        case FieldMapTool.waypoint:
          _change(FieldKind.waypoint, true);
        default:
          break;
      }
    });
  }

  final name = TextEditingController();
  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  Future<void> _change(
    FieldKind kind,
    bool show, {
    Future<void> Function(Database)? save,
  }) async {
    setState(() {
      error = null;
      busy = true;
    });
    try {
      if (!show) {
        selected.remove(kind);
      } else {
        switch (kind) {
          case FieldKind.trace:
            final radio = widget.model.device?.publicKeyHex;
            if (radio == null)
              throw StateError(strings.fieldLayersRadioUnavailable);
            final db = await FieldStore.open();
            final traces = await FieldTrace.list(db, radio);
            if (!mounted) return;
            final chosen = await Navigator.push<FieldTrace>(
              context,
              MaterialPageRoute(
                builder: (_) => TraceBrowser(
                  model: widget.model,
                  items: traces,
                  clear: () =>
                      db.delete('traces', where: 'radio=?', whereArgs: [radio]),
                ),
              ),
            );
            if (chosen == null ||
                !mounted ||
                widget.model.device?.publicKeyHex != radio)
              return;
            selected[kind] = [
              for (final hop in chosen.resolve(widget.model))
                if (hop.point case final point?)
                  (label: hop.label, point: point),
            ];
            if (selected[kind]!.length == 1) {
              widget.camera.move(selected[kind]!.first.point, 15);
            } else if (selected[kind]!.isNotEmpty)
              widget.camera.fitCamera(
                CameraFit.coordinates(
                  coordinates: selected[kind]!.map((p) => p.point).toList(),
                  padding: const EdgeInsets.all(60),
                  maxZoom: 15,
                ),
              );
            if (widget.replay != null && selected[kind]!.isNotEmpty) {
              widget.onUpdate({...selected});
              widget.replay!(chosen);
              Navigator.pop(context);
              return;
            }
          case FieldKind.coverage:
            final db = await FieldStore.open();
            if (!mounted) return;
            final id = await Navigator.push<int>(
              context,
              MaterialPageRoute(
                builder: (_) => CoveragePage(
                  db: db,
                  events: widget.events,
                  backdrop: widget.coverageBackdrop,
                ),
              ),
            );
            if (id == null) return;
            final rows = await CoverageLog.samples(db, id);
            if (!mounted) return;
            selected[kind] = [
              for (final row in rows)
                (
                  label: strings.fieldLayersPhoneMFixHeard(
                    row['accuracy'].toString(),
                    DateTime.fromMillisecondsSinceEpoch(row['fix'] as int),
                    DateTime.fromMillisecondsSinceEpoch(row['heard'] as int),
                    row['snr'].toString(),
                    row['rssi'].toString(),
                  ),
                  point: LatLng(row['lat'] as double, row['lon'] as double),
                ),
            ];
            if (selected[kind]!.isNotEmpty)
              widget.camera.move(selected[kind]!.first.point, 15);
          case FieldKind.waypoint:
            final db = await FieldStore.open();
            await save?.call(db);
            final pins = await FieldStore.pins(db);
            selected[kind] = pins.values.toList();
          case FieldKind.activity:
            selected[kind] = activityPins(widget.model, DateTime.now());
          case FieldKind.shared:
            selected[kind] = sharedPins(widget.model);
          case FieldKind.sensor:
            final points = await gpsPins(widget.model, widget.store);
            if (!mounted) return;
            selected[kind] = points;
        }
      }
      if (mounted) widget.onUpdate({...selected});
    } on Object {
      error = strings.fieldLayersLayerUnavailableCheckLocalStorageAnd;
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.messages;
    return SafeArea(
      child: ListView(
        shrinkWrap: true,
        padding: EdgeInsets.fromLTRB(
          16,
          0,
          16,
          16 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        children: [
          Text(
            strings.fieldLayersFieldLayers,
            style: Theme.of(context).textTheme.titleLarge,
          ),
          Text(strings.fieldLayersLocalSnapshotsToggleToRefreshShared),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.terrain),
            title: Text(strings.fieldLayersTerrainProfile),
            subtitle: Text(strings.fieldLayersExperimentalEstimateLineOfSight),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (_) =>
                    TerrainPage(nodes: mapMarkersFromModel(widget.model)),
              ),
            ),
          ),
          if (error != null)
            Text(
              error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          if (busy) const LinearProgressIndicator(),
          for (final kind in FieldKind.values) ...[
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              secondary: Icon(kind.icon),
              title: Text(kind.title),
              subtitle: selected.containsKey(kind)
                  ? Text(strings.fieldLayersPoints(selected[kind]!.length))
                  : null,
              value: selected.containsKey(kind),
              onChanged: busy ? null : (value) => _change(kind, value),
            ),
            if (kind == FieldKind.waypoint && selected.containsKey(kind)) ...[
              const SizedBox(height: MeshbaseSpace.md),
              TextField(
                controller: name,
                maxLength: 60,
                decoration: InputDecoration(
                  labelText: strings.fieldLayersNameAPinAtMapCenter,
                  helperText: formatMapCoordinates(widget.camera.camera.center),
                  suffixIcon: IconButton(
                    tooltip: strings.fieldLayersSavePrivateWaypoint,
                    icon: const Icon(Icons.add_location_alt_outlined),
                    onPressed: busy
                        ? null
                        : () async {
                            final label = name.text.trim();
                            if (label.isEmpty) {
                              setState(
                                () => error =
                                    strings.fieldLayersEnterAWaypointName,
                              );
                              return;
                            }
                            final point = widget.camera.camera.center;
                            await _change(
                              kind,
                              true,
                              save: (db) => FieldStore.add(db, (
                                label: label,
                                point: point,
                              )),
                            );
                            if (mounted && error == null) name.clear();
                          },
                  ),
                ),
              ),
              const SizedBox(height: MeshbaseSpace.sm),
            ],
            if (selected.containsKey(kind))
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: Text(
                  strings.fieldLayersBrowse(kind.title.toLowerCase()),
                ),
                children: [
                  for (final pin in selected[kind]!)
                    ListTile(
                      title: Text(pin.label),
                      subtitle: Text(formatMapCoordinates(pin.point)),
                      onTap: () {
                        widget.camera.move(pin.point, 15);
                        Navigator.pop(context);
                      },
                      trailing: kind == FieldKind.waypoint
                          ? IconButton(
                              tooltip: strings.fieldLayersDelete(pin.label),
                              icon: const Icon(Icons.delete_outline),
                              onPressed: busy
                                  ? null
                                  : () async {
                                      final ok = await showDialog<bool>(
                                        context: context,
                                        builder: (c) => AlertDialog(
                                          title: Text(
                                            strings.fieldLayersDeleteWaypoint,
                                          ),
                                          content: Text(pin.label),
                                          actions: [
                                            TextButton(
                                              onPressed: () => Navigator.pop(c),
                                              child: Text(strings.cancelAction),
                                            ),
                                            TextButton(
                                              onPressed: () =>
                                                  Navigator.pop(c, true),
                                              child: Text(
                                                strings.coverageDelete,
                                              ),
                                            ),
                                          ],
                                        ),
                                      );
                                      if (ok == true && mounted)
                                        await _change(
                                          kind,
                                          true,
                                          save: (db) =>
                                              FieldStore.remove(db, pin),
                                        );
                                    },
                            )
                          : null,
                    ),
                ],
              ),
          ],
          if (widget.onDraw != null)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.draw_outlined),
              title: Text(strings.fieldDrawingDrawings),
              subtitle: Text(
                drawings.isEmpty
                    ? strings.fieldLayersRoutesBoundariesCirclesAndNotes
                    : strings.fieldLayersVisible(drawings.length),
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: busy ? null : _drawings,
            ),
          if (widget.onTrail != null)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.timeline),
              title: Text(strings.fieldLayersTrails),
              subtitle: Text(
                trail == null
                    ? strings.fieldLayersRecordImportOrExportGPX
                    : strings.fieldLayersShowingTrailPoints(trail!.trail.count),
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: busy ? null : _trails,
            ),
        ],
      ),
    );
  }
}

Widget fieldMarkers(
  BuildContext context,
  Map<FieldKind, List<FieldPin>> selected,
) => MarkerLayer(
  markers: [
    for (final layer in selected.entries)
      for (final pin in layer.value)
        Marker(
          point: pin.point,
          width: 38,
          height: 38,
          child: Tooltip(
            triggerMode: TooltipTriggerMode.tap,
            message: pin.label,
            child: CircleAvatar(
              backgroundColor: context.palette.surface,
              foregroundColor: context.palette.accent,
              child: layer.key == FieldKind.trace
                  ? Text(pin.label.split('.').first)
                  : Icon(layer.key.icon, size: 20),
            ),
          ),
        ),
  ],
);
