import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui show Path;

import 'package:file_selector/file_selector.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/meshbase_theme.dart';
import '../../app/widgets/adaptive_title.dart';
import '../../app/widgets/manual_help.dart';
import '../../core/strings.dart';
import 'map_markers.dart';
import 'terrain.dart';

class TerrainPage extends StatefulWidget {
  const TerrainPage({required this.nodes, this.pick, super.key});
  final List<MapMarker> nodes;
  final Future<XFile?> Function()? pick;
  @override
  State<TerrainPage> createState() => _TerrainPageState();
}

class _TerrainPageState extends State<TerrainPage> {
  final tiles = <TerrainTile>[];
  final points = [TextEditingController(), TextEditingController()];
  final heights = [
    TextEditingController(text: '2'),
    TextEditingController(text: '2'),
  ];
  final names = <String?>[null, null];
  TerrainProfile? result;
  String? error;
  bool loading = false;

  @override
  void initState() {
    super.initState();
    final self = widget.nodes.where((m) => m.isSelf).firstOrNull;
    if (self != null) _select(0, self);
  }

  @override
  void dispose() {
    for (final field in [...points, ...heights]) {
      field.dispose();
    }
    super.dispose();
  }

  void _clear() {
    result = null;
    error = null;
  }

  void _select(int index, MapMarker node) {
    _clear();
    final p = node.point;
    points[index].text = '${p.latitude}, ${p.longitude}';
    names[index] = node.label;
  }

  Future<void> _choose(int index) async {
    final node = await showModalBottomSheet<MapMarker>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ListView.builder(
          shrinkWrap: true,
          itemCount: widget.nodes.length,
          itemBuilder: (_, i) {
            final node = widget.nodes[i];
            return ListTile(
              title: Text(node.label),
              subtitle: Text(
                '${node.kindLabel} · ${formatMapCoordinates(node.point)}',
              ),
              onTap: () => Navigator.pop(ctx, node),
            );
          },
        ),
      ),
    );
    if (mounted && node != null) setState(() => _select(index, node));
  }

  Future<void> _add() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final file = await (widget.pick?.call() ?? openFile());
      if (file == null || !mounted) return;
      if (await file.length() > TerrainTile.maxBytes)
        throw FormatException(
          strings.terrainThisFileExceedsTheLargestSupported,
        );
      final bytes = BytesBuilder(copy: false);
      await for (final chunk in file.openRead()) {
        if (!mounted) return;
        if (bytes.length + chunk.length > TerrainTile.maxBytes)
          throw FormatException(strings.terrainTheHGTFileIsTooLarge);
        bytes.add(chunk);
      }
      final tile = TerrainTile.read(file.name, bytes.takeBytes());
      if (!mounted) return;
      setState(() {
        _clear();
        tiles.removeWhere((t) => t.name == tile.name);
        tiles.add(tile);
      });
    } on FormatException catch (e) {
      if (mounted) setState(() => error = e.message);
    } on Object {
      if (mounted)
        setState(() => error = strings.terrainCouldNotOpenThatFileChoose);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  LatLng? _point(int i) {
    final pair = points[i].text.split(',');
    if (pair.length != 2) return null;
    final lat = double.tryParse(pair.first), lon = double.tryParse(pair.last);
    if (lat == null || lon == null || !(lat.abs() <= 90 && lon.abs() <= 180))
      return null;
    return LatLng(lat, lon);
  }

  final _summary = GlobalKey();
  void _estimate() {
    FocusScope.of(context).unfocus();
    setState(() {
      _clear();
      final a = _point(0), b = _point(1);
      if (a == null || b == null) {
        error = strings.terrainEnterLatitudeLongitudeForBothPoints;
        return;
      }
      try {
        result = TerrainProfile.estimate(
          tiles,
          a,
          b,
          double.tryParse(heights.first.text) ?? double.nan,
          double.tryParse(heights.last.text) ?? double.nan,
        );
      } on FormatException catch (e) {
        error = e.message;
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_summary.currentContext case final ctx?) {
        Scrollable.ensureVisible(ctx, alignment: 0.15);
      }
    });
  }

  Widget _endpoint(int i) {
    final label = i == 0 ? strings.terrainStart : strings.terrainEnd;
    final point = _point(i);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          names[i] == null ? label : '$label · ${names[i]}',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 12),
        TextField(
          controller: points[i],
          onChanged: (_) => setState(() {
            names[i] = null;
            _clear();
          }),
          textInputAction: TextInputAction.next,
          decoration: InputDecoration(
            labelText: strings.terrainLatitudeLongitude,
            hintText: '12.97, 77.59',
            helperText: point == null
                ? strings.terrainDecimalDegrees
                : TerrainTile.nameAt(point),
            suffixIcon: widget.nodes.isEmpty
                ? null
                : IconButton(
                    tooltip: strings.terrainChooseNode(label),
                    onPressed: () => _choose(i),
                    icon: const Icon(Icons.place_outlined),
                  ),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: heights[i],
          onChanged: (_) => setState(_clear),
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            labelText: strings.terrainAntennaAboveGround,
            suffixText: 'm',
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.messages;
    return Scaffold(
      appBar: AppBar(
        title: AdaptiveTitle(strings.fieldLayersTerrainProfile),
        actions: const [ManualHelpButton(ManualTopic.terrain)],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                strings.terrainExperimental,
                style: Theme.of(context).textTheme.labelLarge
                    ?.copyWith(color: context.palette.warning),
              ),
              const SizedBox(height: 8),
              Text(strings.terrainEstimateGeometricLineOfSightOffline),
              if (widget.nodes.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(strings.terrainTapAPinIconToUse),
              ],
              const SizedBox(height: 20),
              _endpoint(0),
              const SizedBox(height: 20),
              _endpoint(1),
              const SizedBox(height: 24),
              Text(
                strings.terrainElevationTiles,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 6),
              Text(strings.terrainAddUpToFourUnzippedSRTM),
              for (final tile in tiles)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(tile.name),
                  subtitle: Text('${tile.side} × ${tile.side}'),
                  trailing: IconButton(
                    tooltip: strings.terrainRemove(tile.name),
                    icon: const Icon(Icons.close),
                    onPressed: loading
                        ? null
                        : () => setState(() {
                            tiles.remove(tile);
                            _clear();
                          }),
                  ),
                ),
              const SizedBox(height: 16),
              if (tiles.length < 4)
                OutlinedButton.icon(
                  icon: const Icon(Icons.file_open_outlined),
                  label: Text(strings.terrainAddHGTTile),
                  onPressed: loading ? null : _add,
                ),
              if (loading) ...[
                const SizedBox(height: 12),
                const LinearProgressIndicator(),
              ],
              if (error != null) ...[
                const SizedBox(height: 12),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    error!,
                    style: TextStyle(color: context.palette.danger),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              FilledButton.icon(
                icon: const Icon(Icons.terrain),
                label: Text(strings.terrainEstimateLineOfSight),
                onPressed: tiles.isEmpty || loading ? null : _estimate,
              ),
              if (result case final profile?) ...[
                const SizedBox(height: 20),
                KeyedSubtree(key: _summary, child: _Result(profile)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _Result extends StatelessWidget {
  const _Result(this.profile);
  final TerrainProfile profile;
  @override
  Widget build(BuildContext context) {
    final strings = context.messages;
    final clear = profile.clearance > 0;
    final text = clear
        ? strings.terrainNoSampledObstruction
        : strings.terrainPossibleTerrainObstruction;
    final palette = context.palette;
    String length(double metres) => metres < 1000
        ? '${metres.round()} m'
        : strings.terrainKm((metres / 1000).toStringAsFixed(2));
    final distance = length(profile.metres);
    final low = length(
      profile.metres * profile.lowest / (profile.samples.length - 1),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          liveRegion: true,
          child: Text(
            text,
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(color: clear ? palette.accent : palette.warning),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          strings.terrainLowestSampledClearanceMAt(
            distance,
            profile.clearance.toStringAsFixed(1),
            low,
          ),
        ),
        const SizedBox(height: 16),
        SizedBox(
          height: 152,
          child: CustomPaint(painter: _Plot(profile, palette)),
        ),
        const SizedBox(height: 8),
        Text(
          strings.terrainStartAndEndElevationsM(
            profile.samples.first.ground.round(),
            profile.samples.last.ground.round(),
          ),
        ),
        Text(
          strings.terrainLineSightPathDot,
          style: TextStyle(color: palette.accent),
        ),
        const SizedBox(height: 12),
        Text(strings.terrainEstimateOnlyIncludesEarthCurvatureExcludes),
      ],
    );
  }
}

class _Plot extends CustomPainter {
  _Plot(this.profile, this.palette);
  final TerrainProfile profile;
  final MeshbasePalette palette;
  @override
  void paint(Canvas canvas, Size size) {
    final samples = profile.samples;
    var lo = double.infinity, hi = double.negativeInfinity;
    for (final v in samples) {
      lo = math.min(lo, math.min(v.ground, v.ray));
      hi = math.max(hi, math.max(v.ground, v.ray));
    }
    double y(double h) =>
        size.height -
        8 -
        (h - lo) / (math.max(1.0, hi - lo)) * (size.height - 16);
    final earth = ui.Path()..moveTo(0, y(samples.first.ground));
    final ray = ui.Path()..moveTo(0, y(samples.first.ray));
    for (var i = 0; i < samples.length; i++) {
      final x = size.width * i / (samples.length - 1);
      earth.lineTo(x, y(samples[i].ground));
      ray.lineTo(x, y(samples[i].ray));
    }
    canvas.drawPath(
      earth,
      Paint()
        ..color = palette.textSecondary
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    earth
      ..lineTo(size.width, size.height)
      ..close();
    canvas.drawPath(earth, Paint()..color = palette.surfaceHigh);
    canvas.drawPath(
      ray,
      Paint()
        ..color = palette.accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    final point = profile.samples[profile.lowest];
    canvas.drawCircle(
      Offset(size.width * profile.lowest / (samples.length - 1), y(point.ray)),
      4,
      Paint()..color = profile.clearance > 0 ? palette.accent : palette.warning,
    );
  }

  @override
  bool shouldRepaint(_Plot old) =>
      old.profile != profile || old.palette != palette;
}
