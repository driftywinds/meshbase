import 'dart:async';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/meshbase_theme.dart';
import '../../app/widgets/mesh_alert_dialog.dart';
import '../../core/location/device_location.dart';
import 'location_picker_page.dart';
import 'offline_region.dart';
import 'quick_region.dart';
import 'raster_region.dart';
import 'region_download.dart';

typedef OpenRegion = ({FieldRegion data, RegionInfo info});

class RegionPage extends StatefulWidget {
  const RegionPage({
    super.key,
    this.open = RegionLibrary.open,
    this.center,
    this.activeId,
    this.onLive,
    this.loadArea,
  });
  final LatLng? center;
  final int? activeId;
  final VoidCallback? onLive;
  final AreaLoader? loadArea;
  final Future<RegionLibrary> Function() open;
  @override
  State<RegionPage> createState() => _RegionPageState();
}

class _RegionPageState extends State<RegionPage> {
  late final library = widget.open();
  late Future<List<RegionInfo>> items = _load();
  Future<List<RegionInfo>> _load() async => (await library).list();
  bool busy = false;
  RegionDownload? transfer;
  int received = 0, total = 0;
  late LatLng? selection = widget.center;
  AreaDetail detail = AreaDetail.standard;
  AreaSize areaSize = AreaSize.medium;
  AreaPlan get plan => AreaPlan(detail: detail, size: areaSize);
  int? completedTiles;
  Future<void> _pickCenter() async {
    final center = await Navigator.push<LatLng>(
      context,
      MaterialPageRoute(
        builder: (_) => LocationPickerPage(
          initialLocation: selection,
          service: const GeolocatorDeviceLocationService(),
          areaPicker: plan,
        ),
      ),
    );
    if (mounted && center != null) setState(() => selection = center);
  }

  @override
  void dispose() {
    transfer?.cancel();
    super.dispose();
  }

  Future<void> _nearby() async {
    final center = selection!;
    final current = RegionDownload();
    setState(() {
      transfer = current;
      received = total = 0;
    });
    try {
      void progress(int size, int done) {
        if (mounted)
          setState(() {
            received = size;
            completedTiles = done;
          });
      }

      final result =
          await (widget.loadArea?.call(center, current, progress) ??
              downloadArea(center, current, progress, plan: plan));
      final store = await library;
      if (!mounted || current.cancelled) return;
      setState(() => transfer = null);
      final name = detail == AreaDetail.standard && areaSize == AreaSize.medium
          ? areaName(center)
          : '${areaName(center)} · ${detail.label} · ${areaSize.label}';
      final id = await store.add(name, fieldCredit, result.bytes);
      if (!mounted) return;
      await store.choose(id);
      if (!mounted) return;
      Navigator.pop<OpenRegion>(context, (
        info: (
          id: id,
          name: name,
          credit: fieldCredit,
          bytes: result.bytes.length,
        ),
        data: result.data,
      ));
    } on Object catch (error) {
      if (current.cancelled) return;
      if (error is FormatException && error.message.contains('too large'))
        throw const FormatException(
          'Map data too large. Try less detail or a different center.',
        );
      throw const FormatException(
        'Could not save this area. Check your connection and storage, or try another map center.',
      );
    } finally {
      if (mounted)
        setState(() {
          transfer = null;
          completedTiles = null;
        });
    }
  }

  Future<void> _download() async {
    final source = await showDialog<(String, String, String)>(
      context: context,
      builder: (_) => const RegionSourceDialog('', online: true),
    );
    if (source == null || !mounted) return;
    final current = RegionDownload();
    setState(() {
      received = total = 0;
      transfer = current;
    });
    Uint8List bytes;
    try {
      bytes = await current.fetch(regionUri(source.$3)!, (size, length) {
        if (mounted)
          setState(() {
            received = size;
            total = length;
          });
      });
    } on Object {
      if (current.cancelled) return;
      throw const FormatException(
        'Download failed. Check your connection and direct HTTPS link. Maximum size is 8 MiB.',
      );
    } finally {
      if (mounted) setState(() => transfer = null);
    }
    if (!mounted || current.cancelled) return;
    await _save((source.$1, source.$2), bytes);
  }

  String? problem;
  Future<void> _run(Future<void> Function() task) async {
    if (busy) return;
    setState(() {
      busy = true;
      problem = null;
    });
    try {
      await task();
    } on Object catch (e) {
      if (mounted)
        setState(
          () => problem =
              e is FormatException && e.source == null && e.message.isNotEmpty
              ? e.message
              : 'Could not open or save this region. Check the file and storage, then try again.',
        );
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _live() async {
    await (await library).choose(null);
    if (!mounted) return;
    widget.onLive?.call();
    Navigator.pop(context);
  }

  Future<void> _select(RegionInfo r) async {
    final data = await (await library).loadRegion(r.id);
    if (!mounted) return;
    await (await library).choose(r.id);
    if (mounted) Navigator.pop<OpenRegion>(context, (info: r, data: data));
  }

  bool importing = false;
  bool cancelled = false;
  Future<void> _importRaster() async {
    final file = await openFile();
    if (!mounted || file == null) return;
    cancelled = false;
    try {
      await withRasterFile(file, (source, header) async {
        if (!mounted) return;
        final details = await showDialog<(String, String)>(
          context: context,
          builder: (_) =>
              RegionSourceDialog(header.name, credit: header.credit),
        );
        if (details == null || !mounted) return;
        final store = await library;
        if (!mounted) return;
        setState(() {
          importing = true;
          received = 0;
          total = header.count;
        });
        await store.importRaster(
          source,
          header,
          details.$1,
          details.$2,
          cancelled: () => !mounted || cancelled,
          progress: (value) {
            if (mounted) setState(() => received = value);
          },
        );
        if (mounted) setState(() => items = _load());
      });
    } on Object catch (error) {
      if (cancelled) return;
      if (error is FormatException && error.source == null) rethrow;
      throw const FormatException(
        'Could not import this map. Check the file format and available storage.',
      );
    } finally {
      if (mounted) setState(() => importing = false);
    }
  }

  Future<void> _import() async {
    final file = await openFile();
    if (file == null || !mounted) return;
    if (await file.length() > regionLimit)
      throw const FormatException('Use a file up to 8 MiB.');
    if (!mounted) return;
    final source = await showDialog<(String, String)>(
      context: context,
      builder: (_) => RegionSourceDialog(file.name),
    );
    if (source == null || !mounted) return;
    await _save(source, await file.readAsBytes());
  }

  Future<void> _save((String, String) source, Uint8List bytes) async {
    await Isolate.run(() => FieldRegion.parse(bytes));
    if (!mounted) return;
    final store = await library;
    if (!mounted) return;
    await store.add(source.$1, source.$2, bytes);
    if (mounted) setState(() => items = _load());
  }

  Future<void> _delete(RegionInfo r) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Delete offline map?'),
        content: Text('Remove “${r.name}” from Meshbase on this phone?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (yes != true) return;
    await (await library).remove(r.id);
    if (mounted) setState(() => items = _load());
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Offline maps')),
    body: SafeArea(
      child: FutureBuilder<List<RegionInfo>>(
        future: items,
        builder: (context, snapshot) {
          if (snapshot.hasError)
            return const Center(
              child: Text('Offline maps unavailable. Reopen to retry.'),
            );
          if (!snapshot.hasData)
            return const Center(child: CircularProgressIndicator());
          final maps = snapshot.requireData;
          final size = maps.fold<int>(0, (a, b) => a + b.bytes);
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (widget.onLive != null) ...[
                SegmentedButton<bool>(
                  showSelectedIcon: false,
                  segments: [
                    const ButtonSegment(value: false, label: Text('Live')),
                    ButtonSegment(
                      value: true,
                      label: const Text('Downloaded'),
                      enabled: maps.isNotEmpty,
                    ),
                  ],
                  selected: {widget.activeId != null},
                  onSelectionChanged: busy
                      ? null
                      : (choice) => _run(
                          choice.single ? () => _select(maps.first) : _live,
                        ),
                ),
                const SizedBox(height: 8),
                Text(
                  widget.activeId != null
                      ? 'Using a saved map. Live sends map requests to OpenStreetMap.'
                      : maps.isEmpty
                      ? 'Download an area to use the map offline.'
                      : 'Downloaded opens your newest area. Choose any saved map below.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 20),
              ],
              if (selection case final center?) ...[
                Text(
                  'Download area',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 4),
                Text(areaName(center)),
                const SizedBox(height: 8),
                Text(plan.summary(center)),
                const SizedBox(height: 8),
                Text(
                  'Downloads share tile coordinates with OpenFreeMap. The live picker uses OpenStreetMap.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 12),
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  title: Text(
                    '${areaSize.label} area · ${detail.label} (z${detail.zoom})',
                  ),
                  childrenPadding: const EdgeInsets.only(bottom: 16),
                  expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    OutlinedButton.icon(
                      onPressed: busy ? null : _pickCenter,
                      icon: const Icon(Icons.center_focus_strong),
                      label: const Text('Choose on live map'),
                    ),
                    const SizedBox(height: 12),
                    const Text('Area size'),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        for (final value in AreaSize.values)
                          ChoiceChip(
                            selected: value == areaSize,
                            label: Text(value.label),
                            onSelected: busy
                                ? null
                                : (_) => setState(() => areaSize = value),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    const Text('Map detail'),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        for (final value in AreaDetail.values)
                          ChoiceChip(
                            selected: value == detail,
                            label: Text('${value.label} · z${value.zoom}'),
                            onSelected: busy
                                ? null
                                : (_) => setState(() => detail = value),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'More detail covers a smaller area. Detailed includes available buildings and named places. Dense areas may omit smaller features.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: busy ? null : () => _run(_nearby),
                  icon: const Icon(Icons.download_outlined),
                  label: const Text('Download this area'),
                ),
                const Divider(height: 32),
              ],
              if (problem != null)
                Text(
                  problem!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              const SizedBox(height: 16),
              if (busy)
                LinearProgressIndicator(
                  value: completedTiles != null && selection != null
                      ? completedTiles! /
                            areaTiles(selection!, plan: plan).length
                      : transfer != null && total > 0
                      ? (received / total).clamp(0.0, 1.0)
                      : null,
                ),
              if (transfer != null)
                TextButton(
                  onPressed: transfer!.cancel,
                  child: Text(
                    'Cancel download · ${(received / 1024).ceil()} KiB',
                  ),
                ),
              Text(
                'Saved on this phone',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              Text(
                '${maps.length} ${maps.length == 1 ? "region" : "regions"} · ${(size / 1048576).toStringAsFixed(2)} MiB of map data',
              ),
              const SizedBox(height: 16),
              if (maps.isEmpty)
                const Text(
                  'Save an area before heading out. Open a saved region to replace live tiles with its points, lines and polygon outlines.',
                ),
              for (final r in maps)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  selected: widget.activeId == r.id,
                  leading: Icon(
                    widget.activeId == r.id
                        ? Icons.offline_pin_outlined
                        : Icons.map_outlined,
                  ),
                  title: Text(r.name),
                  subtitle: Text(
                    '${r.credit} · ${(r.bytes / 1024).ceil()} KiB',
                  ),
                  onTap: busy ? null : () => _run(() => _select(r)),
                  trailing: widget.activeId == r.id
                      ? const Tooltip(
                          message: 'Switch maps before deleting this area',
                          child: Icon(Icons.check),
                        )
                      : IconButton(
                          tooltip: 'Delete ${r.name}',
                          onPressed: busy ? null : () => _run(() => _delete(r)),
                          icon: const Icon(Icons.delete_outline),
                        ),
                ),
              const Divider(height: 32),
              const Text(
                'GeoJSON feature collections up to 8 MiB. Only save data licensed for offline use. Include the required attribution.',
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: busy ? null : () => _run(_download),
                icon: const Icon(Icons.download_outlined),
                label: const Text('Import from link'),
              ),
              const SizedBox(height: MeshbaseSpace.md),
              OutlinedButton.icon(
                onPressed: busy ? null : () => _run(_import),
                icon: const Icon(Icons.file_open_outlined),
                label: const Text('Import GeoJSON'),
              ),
              const SizedBox(height: MeshbaseSpace.md),
              OutlinedButton.icon(
                onPressed: busy ? null : () => _run(_importRaster),
                icon: const Icon(Icons.layers_outlined),
                label: const Text('Import MBTiles'),
              ),
              const SizedBox(height: 8),
              Text(
                'Flat raster MBTiles · PNG or JPEG · 256 or 512 px. Up to 128 MiB and 10,000 tiles. Use trusted files only.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              if (importing) ...[
                const SizedBox(height: 12),
                LinearProgressIndicator(value: received / total),
                TextButton(
                  onPressed: () => cancelled = true,
                  child: Text('Cancel import · $received of $total tiles'),
                ),
              ],
            ],
          );
        },
      ),
    ),
  );
}

class RegionSourceDialog extends StatefulWidget {
  const RegionSourceDialog(
    this.name, {
    this.online = false,
    this.credit = '',
    super.key,
  });
  final bool online;
  final String name;
  final String credit;
  @override
  State<RegionSourceDialog> createState() => _SourceDialogState();
}

class _SourceDialogState extends State<RegionSourceDialog> {
  final form = GlobalKey<FormState>();
  late String name = widget.name;
  late String credit = widget.credit;
  String url = '';
  String? _required(String? v) => (v ?? '').trim().isEmpty ? 'Required' : null;

  InputDecoration _field(String label) => InputDecoration(
    labelText: label,
    floatingLabelBehavior: FloatingLabelBehavior.always,
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(MeshbaseRadius.lg),
      borderSide: BorderSide(color: context.palette.outline),
    ),
  );

  @override
  Widget build(BuildContext context) => MeshAlertDialog(
    title: const Text('Save region'),
    content: Form(
      key: form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: MeshbaseSpace.lg,
        children: [
          if (widget.online) ...[
            const Text(
              'Use a trusted GeoJSON source that permits offline use. Meshbase won’t save the link.',
            ),
            TextFormField(
              keyboardType: TextInputType.url,
              textInputAction: TextInputAction.next,
              autocorrect: false,
              enableSuggestions: false,
              decoration: _field('HTTPS link'),
              validator: (v) => regionUri(v ?? '') == null
                  ? 'Enter a direct HTTPS link'
                  : null,
              onChanged: (v) => url = v,
            ),
          ],
          TextFormField(
            initialValue: name,
            textInputAction: TextInputAction.next,
            maxLength: 60,
            decoration: _field('Region name'),
            validator: _required,
            onChanged: (v) => name = v,
          ),
          TextFormField(
            initialValue: credit,
            maxLength: 100,
            decoration: _field('Map attribution'),
            validator: _required,
            onChanged: (v) => credit = v,
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () {
          if (form.currentState!.validate()) {
            if (widget.online) {
              Navigator.pop(context, (name, credit, url));
            } else {
              Navigator.pop(context, (name, credit));
            }
          }
        },
        child: Text(widget.online ? 'Download' : 'Save'),
      ),
    ],
  );
}

Widget regionLayer(BuildContext context, FieldRegion data) =>
    data is RasterRegion
    ? RasterBase(data, key: ObjectKey(data))
    : Stack(
        children: [
          PolygonLayer(
            polygons: [
              for (final (i, line) in data.lines.indexed)
                if (line.length >= 4 &&
                    line.first == line.last &&
                    {
                      'water',
                      'park',
                      'building',
                    }.contains(data.styles.elementAtOrNull(i)))
                  Polygon(
                    points: line,
                    color: switch (data.styles[i]) {
                      'water' => context.palette.mapChat.withValues(
                        alpha: 0.32,
                      ),
                      'park' => context.palette.mapSensor.withValues(
                        alpha: 0.24,
                      ),
                      _ => context.palette.textSecondary.withValues(
                        alpha: 0.18,
                      ),
                    },
                  ),
            ],
          ),
          PolylineLayer(
            polylines: [
              for (final (i, line) in data.lines.indexed.toList().reversed)
                Polyline(
                  points: line,
                  color: switch (data.styles.elementAtOrNull(i)) {
                    'water' || 'river' => context.palette.mapChat,
                    'park' => context.palette.mapSensor,
                    'building' => context.palette.outline,
                    'main' => context.palette.accent,
                    'trail' => context.palette.textSecondary.withValues(
                      alpha: 0.65,
                    ),
                    _ => context.palette.textSecondary,
                  },
                  strokeWidth: switch (data.styles.elementAtOrNull(i)) {
                    'main' => 2.4,
                    'building' || 'park' || 'water' => 0.7,
                    'road' || 'trail' => 1.2,
                    _ => 2,
                  },
                ),
            ],
          ),
          MarkerLayer(
            markers: [
              for (final pin in data.pins)
                Marker(
                  point: pin.$1,
                  width: 32,
                  height: 32,
                  child: Tooltip(
                    message: pin.$2,
                    triggerMode: TooltipTriggerMode.tap,
                    child: Icon(
                      Icons.place_outlined,
                      color: context.palette.accent,
                    ),
                  ),
                ),
            ],
          ),
        ],
      );
