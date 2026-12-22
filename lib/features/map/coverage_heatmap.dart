import 'dart:math' as math;

import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/meshbase_theme.dart';
import '../../app/widgets/adaptive_title.dart';
import '../../app/widgets/manual_help.dart';
import '../../core/strings.dart';

typedef CoverageBackdrop = ({Widget layer, Widget credit}) Function();
typedef CellId = ({int row, int column});
typedef CoverageGrid = Map<CellId, SignalCell>;

// Fixed latitude bands and a whole number of columns per band keep cell
// boundaries stable across sessions and approximate 100 m on each side.
const _rows = 200151;
CellId cellAt(LatLng point) {
  final row = ((point.latitude + 90) * _rows / 180).floor();
  final column = ((point.longitude + 180) * _columns(row) / 360).floor();
  return (row: row, column: column % _columns(row));
}

int _columns(int row) =>
    (2 * _rows * math.sin(math.pi * (row + .5) / _rows)).round();

class SignalCell {
  SignalCell(this.id);
  final CellId id;
  int count = 0;
  double _power = 0, _ratio = 0, worstAccuracy = 0;
  int latest = 0;

  double get rssi => _power / count;
  double get snr => _ratio / count;
  LatLng _point(double x, double y) => LatLng(
    (id.row + y) * 180 / _rows - 90,
    (id.column + x) * 360 / _columns(id.row) - 180,
  );
  LatLng get centre => _point(.5, .5);
  List<LatLng> get bounds => [
    _point(0, 0),
    _point(0, 1),
    _point(1, 1),
    _point(1, 0),
  ];

  String get summary => strings.coverageHeatmapDBmDBObservationsGPS(
    rssi.toStringAsFixed(1),
    snr.toStringAsFixed(1),
    count,
    worstAccuracy.ceil(),
    DateTime.fromMillisecondsSinceEpoch(latest),
  );
}

CoverageGrid coverageGrid(List<Map<String, Object?>> samples) {
  final grid = <CellId, SignalCell>{};
  for (final sample in samples) {
    double value(String key) => (sample[key] as num).toDouble();
    final id = cellAt(LatLng(value('lat'), value('lon')));
    final cell = grid.putIfAbsent(id, () => SignalCell(id));
    cell.count++;
    cell._power += value('rssi');
    cell._ratio += value('snr');
    cell.worstAccuracy = math.max(cell.worstAccuracy, value('accuracy'));
    cell.latest = math.max(cell.latest, sample['heard'] as int);
  }
  return grid;
}

class CoverageHeatmap extends StatefulWidget {
  const CoverageHeatmap({
    super.key,
    required this.sessions,
    required this.load,
    this.backdrop,
  });
  final List<int> sessions;
  final Future<CoverageGrid> Function(int) load;
  final CoverageBackdrop? backdrop;
  @override
  State<CoverageHeatmap> createState() => _CoverageHeatmapState();
}

class _CoverageHeatmapState extends State<CoverageHeatmap> {
  late final background = widget.backdrop?.call();
  late final first = widget.load(widget.sessions.first);
  late int session = widget.sessions.first;
  late Future<CoverageGrid> current = first;
  bool ratio = false;
  final controller = MapController();
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  CameraFit fit(CoverageGrid grid) => CameraFit.coordinates(
    coordinates: [for (final cell in grid.values) ...cell.bounds],
    padding: const EdgeInsets.all(24),
    maxZoom: 16,
  );

  void inspect(CellId id, CoverageGrid grid, CoverageGrid baseline) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                strings.coverageHeatmapSelectedCell,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              Text(grid[id]?.summary ?? strings.coverageHeatmapNoSamplesHere),
              if (session != widget.sessions.first) ...[
                const Divider(height: 32),
                Text(
                  strings.coverageHeatmapLatestSessionAtThisLocation,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                Text(
                  baseline[id]?.summary ?? strings.coverageHeatmapNoSamplesHere,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.messages;
    final palette = context.palette;
    final low = ratio ? -15 : -120;
    final high = ratio ? 5 : -70;
    final unit = ratio ? 'dB' : 'dBm';
    Color shade(double signal) => Color.lerp(
      palette.danger,
      palette.accent,
      ((signal - low) / (high - low)).clamp(0.0, 1.0),
    )!;
    return Scaffold(
      appBar: AppBar(
        title: AdaptiveTitle(strings.coverageHeatmapCoverageHeatmap),
        actions: const [ManualHelpButton(ManualTopic.coverage)],
      ),
      body: SafeArea(
        child: FutureBuilder(
          future: first,
          builder: (context, base) {
            if (base.hasError)
              return Center(
                child: Text(strings.coverageHeatmapCouldNotReadCoverage),
              );
            if (!base.hasData)
              return const Center(child: CircularProgressIndicator());
            return FutureBuilder(
              future: current,
              builder: (context, snapshot) {
                final grid = snapshot.data;
                final ready =
                    snapshot.connectionState == ConnectionState.done &&
                    grid != null &&
                    grid.isNotEmpty;
                return Column(
                  children: [
                    Expanded(
                      child: Stack(
                        children: [
                          FlutterMap(
                            mapController: controller,
                            options: MapOptions(
                              backgroundColor: palette.surface,
                              initialCameraFit: base.requireData.isEmpty
                                  ? null
                                  : fit(base.requireData),
                              minZoom: 2,
                              maxZoom: 19,
                              onTap: (_, point) {
                                if (ready)
                                  inspect(
                                    cellAt(point),
                                    grid,
                                    base.requireData,
                                  );
                              },
                            ),
                            children: [
                              if (background case final bg?) bg.layer,
                              PolygonLayer(
                                polygons: [
                                  if (ready)
                                    for (final cell in grid.values)
                                      Polygon(
                                        points: cell.bounds,
                                        color: shade(
                                          ratio ? cell.snr : cell.rssi,
                                        ).withValues(alpha: .8),
                                        borderColor: palette.surface,
                                        borderStrokeWidth: .6,
                                      ),
                                ],
                              ),
                              if (background case final bg?) bg.credit,
                            ],
                          ),
                          if (ready)
                            Positioned(
                              top: 8,
                              right: 8,
                              child: IconButton.filledTonal(
                                tooltip: strings.coverageHeatmapFitSession,
                                onPressed: () =>
                                    controller.fitCamera(fit(grid)),
                                icon: const Icon(Icons.fit_screen),
                              ),
                            )
                          else
                            Center(
                              child:
                                  snapshot.connectionState !=
                                      ConnectionState.done
                                  ? const CircularProgressIndicator()
                                  : Text(
                                      snapshot.hasError
                                          ? strings
                                                .coverageHeatmapSessionUnavailable
                                          : strings.coverageHeatmapNoSamples,
                                    ),
                            ),
                        ],
                      ),
                    ),
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxHeight: MediaQuery.sizeOf(context).height * .36,
                      ),
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            DropdownButton<int>(
                              isExpanded: true,
                              value: session,
                              items: [
                                for (final id in widget.sessions)
                                  DropdownMenuItem(
                                    value: id,
                                    child: Text(
                                      DateTime.fromMillisecondsSinceEpoch(id)
                                          .toString()
                                          .split('.')
                                          .first,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                              ],
                              onChanged: (id) {
                                if (id != null && id != session)
                                  setState(() {
                                    session = id;
                                    current = id == widget.sessions.first
                                        ? first
                                        : widget.load(id);
                                  });
                              },
                            ),
                            Wrap(
                              spacing: 8,
                              children: [
                                for (final showRatio in [false, true])
                                  ChoiceChip(
                                    label: Text(showRatio ? 'SNR' : 'RSSI'),
                                    selected: ratio == showRatio,
                                    onSelected: (_) =>
                                        setState(() => ratio = showRatio),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Container(
                              height: 8,
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: [palette.danger, palette.accent],
                                ),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Wrap(
                              alignment: WrapAlignment.spaceBetween,
                              children: [
                                Text('≤$low $unit'),
                                Text('≥$high $unit'),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(strings.coverageHeatmapTapA100MCellFor),
                            if (widget.sessions.length > 1)
                              Text(
                                strings
                                    .coverageHeatmapChooseAnEarlierSessionToCompare,
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                );
              },
            );
          },
        ),
      ),
    );
  }
}
