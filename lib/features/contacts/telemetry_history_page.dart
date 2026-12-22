import 'package:material_ui/material_ui.dart';
import 'package:meshcore_protocol/meshcore_protocol.dart';

import '../../app/theme/meshbase_theme.dart';
import '../../app/widgets/adaptive_title.dart';
import '../../app/widgets/mesh_widgets.dart';
import '../../core/app_store.dart';
import '../../core/error_text.dart';
import '../../core/strings.dart';
import 'telemetry_dashboard.dart';
import 'telemetry_format.dart';
import 'telemetry_rule.dart';

class TelemetryHistoryPage extends StatefulWidget {
  const TelemetryHistoryPage({
    required this.store,
    required this.radio,
    required this.node,
    required this.name,
    super.key,
  });
  final AppStore store;
  final String radio;
  final String node;
  final String name;

  @override
  State<TelemetryHistoryPage> createState() => _TelemetryHistoryPageState();
}

class _TelemetryHistoryPageState extends State<TelemetryHistoryPage> {
  late Future<List<TelemetrySample>> _readings = _load();
  Future<List<TelemetrySample>> _load() => widget.store.loadTelemetry(
    widget.radio.toLowerCase(),
    widget.node.toLowerCase(),
  );
  void _refresh() => setState(() {
    _readings = _load();
  });
  Future<void> _retention() async {
    final radio = widget.radio.toLowerCase(), node = widget.node.toLowerCase();
    try {
      final limit = await widget.store.telemetryRetention(radio, node);
      if (!mounted) return;
      final selected = await showDialog<int>(
        context: context,
        builder: (c) => SimpleDialog(
          title: Text(strings.telemetryHistoryKeepSamples),
          children: [
            for (final n in AppStore.telemetryLimits)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(c, n),
                child: Text(
                  n == limit ? strings.telemetryHistoryCurrent(n) : '$n',
                ),
              ),
          ],
        ),
      );
      if (!mounted || selected == null || selected == limit) return;
      if (selected < limit) {
        final yes = await showDialog<bool>(
          context: context,
          builder: (c) => AlertDialog(
            scrollable: true,
            title: Text(strings.telemetryHistoryKeepOnlySamples(selected)),
            content: Text(
              strings.telemetryHistoryOlderReadingsForWillBePermanently(
                widget.name,
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c),
                child: Text(strings.cancelAction),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(c, true),
                child: Text(strings.applySender),
              ),
            ],
          ),
        );
        if (yes != true || !mounted) return;
      }
      await widget.store.setTelemetryRetention(radio, node, selected);
      if (mounted) _refresh();
    } on Object catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(describeError(e))));
    }
  }

  Future<void> _clear() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text(strings.telemetryClearTitle),
        content: Text(
          strings.telemetryHistoryThisAlsoRemovesTheSensorRule(
            strings.telemetryClearBody(widget.name),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(strings.cancelAction),
          ),
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: context.palette.danger,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: Text(strings.clearHistoryConfirmAction),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    try {
      await widget.store.clearTelemetry(
        widget.radio.toLowerCase(),
        widget.node.toLowerCase(),
      );
      if (mounted) _refresh();
    } on Object catch (error) {
      if (mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(describeError(error))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.messages;
    return Scaffold(
      appBar: actionAppBar(
        context,
        title: strings.telemetryHistory,
        actions: [
          IconButton(
            tooltip: strings.telemetryHistoryHistoryRetention,
            onPressed: _retention,
            icon: const Icon(Icons.history_outlined),
          ),
          IconButton(
            tooltip: strings.refreshAction,
            onPressed: _refresh,
            icon: const Icon(Icons.refresh),
          ),
          IconButton(
            tooltip: strings.clearHistoryConfirmAction,
            onPressed: _clear,
            icon: const Icon(Icons.delete_outline),
          ),
        ],
      ),
      body: SafeArea(
        child: FutureBuilder<List<TelemetrySample>>(
          future: _readings,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done)
              return const LoadingView();
            if (snapshot.hasError)
              return LoadFailure(
                error: describeError(snapshot.error!),
                onRetry: _refresh,
              );
            final samples = snapshot.requireData;
            if (samples.isEmpty)
              return EmptyState(
                icon: Icons.show_chart,
                title: strings.telemetryNoHistory,
                body: strings.telemetryStart,
              );
            return ListView.builder(
              padding: const EdgeInsets.only(bottom: MeshbaseSpace.xxl),
              itemCount: samples.length + 1,
              itemBuilder: (context, index) {
                if (index == 0)
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(MeshbaseSpace.gutter),
                        child: Text(
                          widget.name,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: MeshbaseSpace.gutter,
                        ),
                        child: TextButton.icon(
                          onPressed: () => Navigator.push<void>(
                            context,
                            MaterialPageRoute(
                              builder: (_) => SensorDashboard(
                                peers: () => widget.store.telemetryPeers(
                                  widget.radio.toLowerCase(),
                                  widget.node.toLowerCase(),
                                ),
                                readPeer: (node) => widget.store.loadTelemetry(
                                  widget.radio.toLowerCase(),
                                  node,
                                ),
                                samples: samples,
                                name: widget.name,
                              ),
                            ),
                          ),
                          icon: const Icon(Icons.multiline_chart),
                          label: Text(
                            strings.telemetryDashboardCompareReadings,
                          ),
                        ),
                      ),
                      const SizedBox(height: MeshbaseSpace.md),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: MeshbaseSpace.gutter,
                        ),
                        child: TextButton.icon(
                          icon: const Icon(Icons.notifications_outlined),
                          label: Text(strings.telemetryHistorySensorAlert),
                          onPressed: () => editSensorRule(
                            context,
                            widget.store,
                            widget.radio.toLowerCase(),
                            widget.node.toLowerCase(),
                            widget.name,
                            samples,
                          ),
                        ),
                      ),
                      _Trends(samples: samples),
                      SectionHeader(strings.telemetryReceipts),
                    ],
                  );
                final sample = samples[index - 1];
                return MeshCard(
                  children: [
                    ListTile(
                      title: Text(
                        _stamp(sample.time),
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      subtitle: Text(
                        telemetryLines(sample.entries).join('\n'),
                        style: Theme.of(context).textTheme.bodyMedium
                            ?.copyWith(color: context.palette.textSecondary),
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

String _stamp(DateTime time) => time.toLocal().toString().split('.').first;
typedef _Reading = ({DateTime time, CayenneLppEntry entry});
typedef _Metric = ({int channel, int type});

class _Trends extends StatefulWidget {
  const _Trends({required this.samples});
  final List<TelemetrySample> samples;
  @override
  State<_Trends> createState() => _TrendsState();
}

class _TrendsState extends State<_Trends> {
  late final Map<_Metric, List<_Reading>> _series = _group();
  _Metric? _selected;

  Map<_Metric, List<_Reading>> _group() {
    final grouped = <_Metric, List<_Reading>>{};
    for (final sample in widget.samples) {
      for (final entry in sample.entries) {
        if (entry.values.length != 1 || entry.kind == CayenneLppKind.unixTime)
          continue;
        final key = (channel: entry.channel, type: entry.type);
        (grouped[key] ??= []).add((time: sample.time, entry: entry));
      }
    }
    for (final series in grouped.values) {
      series.sort((a, b) => a.time.compareTo(b.time));
    }
    return grouped;
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.messages;
    if (_series.isEmpty) return const SizedBox.shrink();
    final key = _selected ?? _series.keys.first;
    final points = _series[key]!;
    final palette = context.palette;
    final text = Theme.of(context).textTheme;
    final low = points.reduce(
      (a, b) => a.entry.values.single <= b.entry.values.single ? a : b,
    );
    final high = points.reduce(
      (a, b) => a.entry.values.single >= b.entry.values.single ? a : b,
    );
    String value(_Reading reading) => telemetryValue(reading.entry);
    return MeshCard(
      children: [
        Padding(
          padding: const EdgeInsets.all(MeshbaseSpace.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DropdownButton<_Metric>(
                key: const ValueKey('telemetry-metric'),
                value: key,
                isExpanded: true,
                itemHeight: null,
                items: [
                  for (final option in _series.entries)
                    DropdownMenuItem(
                      value: option.key,
                      child: Text(telemetryLabel(option.value.first.entry)),
                    ),
                ],
                onChanged: (metric) => setState(() => _selected = metric),
              ),
              const SizedBox(height: MeshbaseSpace.md),
              Text(value(points.last), style: text.headlineSmall),
              if (points.length == 1)
                Text(strings.telemetryNeedMore)
              else ...[
                Text(
                  strings.telemetryRange(value(low), value(high)),
                  style: text.bodyMedium?.copyWith(
                    color: palette.textSecondary,
                  ),
                ),
                const SizedBox(height: MeshbaseSpace.lg),
                Semantics(
                  label: strings.telemetryGraphDescription(
                    points.length,
                    value(points.first),
                    value(points.last),
                  ),
                  child: SizedBox(
                    height: 120,
                    child: CustomPaint(
                      key: const ValueKey('telemetry-plot'),
                      painter: _Plot(
                        points,
                        low.entry.values.single,
                        high.entry.values.single,
                        palette.accent,
                        palette.outline,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: MeshbaseSpace.sm),
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  spacing: MeshbaseSpace.sm,
                  children: [
                    for (final point in [points.first, points.last])
                      Text(_stamp(point.time), style: text.bodySmall),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _Plot extends CustomPainter {
  const _Plot(this.points, this.low, this.high, this.color, this.grid);
  final List<_Reading> points;
  final double low, high;
  final Color color, grid;
  @override
  void paint(Canvas canvas, Size size) {
    final bounds = (Offset.zero & size).deflate(MeshbaseSpace.xs);
    final guide = Paint()
      ..color = grid
      ..strokeWidth = 1;
    for (final y in [bounds.top, bounds.center.dy, bounds.bottom]) {
      canvas.drawLine(Offset(bounds.left, y), Offset(bounds.right, y), guide);
    }
    final line = Paint()
      ..color = color
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    final duration = points.last.time
        .difference(points.first.time)
        .inMilliseconds;
    Offset? previous;
    for (final point in points) {
      final t = point.time.difference(points.first.time).inMilliseconds;
      final offset = Offset(
        duration == 0
            ? bounds.center.dx
            : bounds.left + bounds.width * t / duration,
        high == low
            ? bounds.center.dy
            : bounds.bottom -
                  bounds.height *
                      (point.entry.values.single - low) /
                      (high - low),
      );
      if (previous != null) canvas.drawLine(previous, offset, line);
      canvas.drawCircle(offset, 2.5, line);
      previous = offset;
    }
  }

  @override
  bool shouldRepaint(_Plot old) =>
      old.points != points || old.color != color || old.grid != grid;
}
