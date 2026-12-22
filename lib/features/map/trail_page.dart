import 'dart:async';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/meshbase_theme.dart';
import '../../app/widgets/adaptive_title.dart';
import '../../app/widgets/manual_help.dart';
import '../../app/widgets/mesh_widgets.dart';
import '../../core/document_save.dart';
import '../../core/location/device_location.dart';
import '../../core/strings.dart';
import '../settings/input_dialog.dart';
import 'field_trail.dart';

Widget trailLayer(BuildContext context, FieldTrail trail) {
  final color = context.palette.accent;
  return Stack(
    children: [
      PolylineLayer(
        polylines: [
          for (final segment in trail.segments)
            if (segment.length > 1)
              Polyline(
                points: [for (final f in segment) f.point],
                strokeWidth: 4,
                color: color,
              ),
        ],
      ),
      CircleLayer(
        circles: [
          for (final segment in trail.segments)
            for (final fix in {segment.first, segment.last})
              CircleMarker(
                point: fix.point,
                radius: 5,
                color: color,
                borderColor: context.palette.surface,
                borderStrokeWidth: 2,
              ),
        ],
      ),
    ],
  );
}

Future<bool> confirmField(
  BuildContext context,
  String title,
  String description,
  String action,
) async =>
    await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        scrollable: true,
        title: Text(title),
        content: Text(description),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: Text(strings.cancelAction),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: Text(action),
          ),
        ],
      ),
    ) ??
    false;

Stream<TrailFix> _locations() =>
    Geolocator.getPositionStream(
      locationSettings: const LocationSettings(distanceFilter: 5),
    ).map(
      (p) => (
        point: LatLng(p.latitude, p.longitude),
        time: p.timestamp,
        elevation: p.altitudeAccuracy > 0 && p.altitude.isFinite
            ? p.altitude
            : null,
      ),
    );

class TrailPage extends StatefulWidget {
  const TrailPage({
    required this.store,
    required this.selected,
    required this.onSelect,
    this.locations = _locations,
    this.location = const GeolocatorDeviceLocationService(),
    super.key,
  });
  final TrailStore store;
  final int? selected;
  final ValueChanged<TrailSelection?> onSelect;
  final Stream<TrailFix> Function() locations;
  final DeviceLocationService location;
  @override
  State<TrailPage> createState() => _TrailPageState();
}

class _TrailPageState extends State<TrailPage> with WidgetsBindingObserver {
  final draft = <TrailFix>[];
  List<TrailInfo> saved = [];
  StreamSubscription<TrailFix>? gps;
  bool busy = false;
  String? issue;
  int generation = 0;
  late int? selected = widget.selected;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _run(_refresh);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stop();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (gps != null && state != AppLifecycleState.resumed)
      _finish(strings.trailRecordingStoppedWhenYouLeftThe);
  }

  void _stop() {
    generation++;
    unawaited(gps?.cancel());
    gps = null;
  }

  void _finish([String? reason]) {
    _stop();
    if (mounted) setState(() => issue = reason);
  }

  Future<void> _run(Future<void> Function() action) async {
    if (busy) return;
    setState(() {
      busy = true;
      issue = null;
    });
    try {
      await action();
    } on Object {
      if (mounted) issue = strings.trailCouldNotReadOrSaveThis;
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _refresh() async {
    saved = await widget.store.list();
  }

  Future<void> _start() async {
    if (!await confirmField(
          context,
          strings.trailRecordPhoneLocation,
          strings.trailOnlyWhileThisScreenStaysOpen,
          strings.trailRecord,
        ) ||
        !mounted)
      return;
    final first = await widget.location.current();
    if (!mounted) return;
    if (first is! DeviceLocationFix ||
        WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
      issue = strings.trailNoForegroundLocationCheckAppPermissions;
      return;
    }
    final point = LatLng(first.lat, first.lon);
    if (!validFieldPoint(point)) {
      issue = strings.trailPhonePositionOutsideTheMapArea;
      return;
    }
    draft.add((point: point, time: null, elevation: null));
    var initial = true;
    final current = ++generation;
    gps = widget.locations().listen(
      (fix) {
        if (!mounted || current != generation || !validFieldPoint(fix.point))
          return;
        setState(() {
          if (initial && fix.point == point) {
            draft[0] = fix;
          } else {
            draft.add(fix);
          }
          initial = false;
        });
        if (draft.length >= FieldTrail.maxPoints)
          _finish(strings.trailTrailFullSaveOrDiscardTo);
      },
      onError: (Object e) {
        if (current == generation)
          _finish(strings.trailPhoneLocationUnavailable);
      },
      onDone: () {
        if (current == generation) _finish(strings.trailLocationStreamEnded);
      },
    );
  }

  Future<void> _save(FieldTrail trail, String initial) async {
    final label = await promptText(
      context,
      title: strings.trailSaveTrail,
      initial: initial,
      helper: strings.trailPointsWithAnyTimesAndElevations(trail.count),
      validator: (s) => s.trim().isEmpty || s.trim().length > 60
          ? strings.trailEnter1To60Characters
          : null,
    );
    if (label == null || !mounted) return;
    await widget.store.save(label.trim(), trail);
    draft.clear();
    await _refresh();
  }

  Future<void> _import() async {
    final file = await openFile();
    if (file == null || !mounted) return;
    if (await file.length() > FieldTrail.maxBytes)
      throw const FormatException();
    final data = BytesBuilder(copy: false);
    await for (final chunk in file.openRead()) {
      if (data.length + chunk.length > FieldTrail.maxBytes)
        throw const FormatException();
      data.add(chunk);
    }
    final trail = await _decode(data.takeBytes());
    if (mounted) await _save(trail, file.name.split('.').first);
  }

  static Future<FieldTrail> _decode(Uint8List bytes) =>
      Isolate.run(() => FieldTrail.parse(bytes));

  Future<void> _select(TrailInfo item) async {
    if (selected == item.id) {
      widget.onSelect(null);
      selected = null;
      return;
    }
    final trail = await _decode(await widget.store.read(item.id));
    if (!mounted) return;
    widget.onSelect((id: item.id, trail: trail));
    Navigator.pop(context, true);
  }

  Future<void> _export(TrailInfo item) async {
    if (!await confirmField(
          context,
          strings.trailExportGPX,
          strings.trailTheFileContainsPreciseLocationsAnd,
          strings.trailChooseFile,
        ) ||
        !mounted)
      return;
    final ok = await saveDocument(
      'meshbase-trail-${item.id}.gpx',
      await widget.store.read(item.id),
      'application/gpx+xml',
    );
    if (ok && mounted)
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(strings.trailGPXSaved)));
  }

  Future<void> _delete(TrailInfo item) async {
    if (!await confirmField(
          context,
          strings.trailDeleteTrail,
          item.label,
          strings.coverageDelete,
        ) ||
        !mounted)
      return;
    await widget.store.delete(item.id);
    if (mounted && selected == item.id) {
      widget.onSelect(null);
      selected = null;
    }
    await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.messages;
    return PopScope<bool>(
      canPop: gps == null && draft.isEmpty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _finish(strings.trailSaveOrDiscardYourTrailBefore);
      },
      child: Scaffold(
        appBar: AppBar(
          title: AdaptiveTitle(strings.fieldLayersTrails),
          actions: const [ManualHelpButton(ManualTopic.trails)],
        ),
        body: SafeArea(
          child: AbsorbPointer(
            absorbing: busy,
            child: ListView(
              padding: const EdgeInsets.all(MeshbaseSpace.lg),
              children: [
                if (busy) const LinearProgressIndicator(),
                if (issue != null)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(issue!),
                    trailing: gps == null && draft.isEmpty
                        ? TextButton(
                            onPressed: () => _run(_refresh),
                            child: Text(strings.mapRetryAction),
                          )
                        : null,
                  ),
                if (gps != null || draft.isNotEmpty) ...[
                  Text(
                    strings.trail5000Points(draft.length),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 12),
                  if (gps != null)
                    FilledButton.icon(
                      onPressed: () => _finish(),
                      icon: const Icon(Icons.stop),
                      label: Text(strings.coverageStopRecording),
                    )
                  else ...[
                    FilledButton(
                      onPressed: () => _run(
                        () => _save(
                          FieldTrail([List.unmodifiable(draft)]),
                          strings.trailTrail(
                            DateTime.now().toString().split('.').first,
                          ),
                        ),
                      ),
                      child: Text(strings.trailSaveTrail),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton(
                      onPressed: () => _run(() async {
                        if (await confirmField(
                          context,
                          strings.trailDiscardRecording,
                          strings.trailUnsavedLocationsWillBeLost,
                          strings.coverageDiscard,
                        ))
                          draft.clear();
                      }),
                      child: Text(strings.trailDiscardTrail),
                    ),
                  ],
                ] else ...[
                  Text(strings.trailImportGPXUpTo2MiB),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: () => _run(_start),
                    icon: const Icon(Icons.fiber_manual_record_outlined),
                    label: Text(strings.trailRecordTrail),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: () => _run(_import),
                    icon: const Icon(Icons.file_open_outlined),
                    label: Text(strings.trailImportGPX),
                  ),
                  const SizedBox(height: 16),
                  if (!busy && saved.isEmpty) Text(strings.trailNoSavedTrails),
                  for (final item in saved)
                    MeshCard(
                      margin: const EdgeInsets.symmetric(vertical: 6),
                      children: [
                        ListTile(
                          title: Text(item.label),
                          subtitle: Text(
                            strings.trailPointsKm(
                              item.count,
                              (item.meters / 1000).toStringAsFixed(2),
                            ),
                          ),
                        ),
                        Wrap(
                          spacing: 8,
                          children: [
                            TextButton(
                              onPressed: () => _run(() => _select(item)),
                              child: Text(
                                selected == item.id
                                    ? strings.hideAction
                                    : strings.loraScanShowOnMapTooltip,
                              ),
                            ),
                            IconButton(
                              tooltip: strings.trailExportGPX2,
                              onPressed: () => _run(() => _export(item)),
                              icon: const Icon(Icons.file_download_outlined),
                            ),
                            IconButton(
                              tooltip: strings.trailDeleteTrail2,
                              onPressed: () => _run(() => _delete(item)),
                              icon: const Icon(Icons.delete_outline),
                            ),
                          ],
                        ),
                      ],
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
