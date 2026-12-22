import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshcore_protocol/meshcore_protocol.dart';

import '../../app/theme/meshbase_theme.dart';
import '../../app/widgets/adaptive_title.dart';
import '../../app/widgets/manual_help.dart';
import '../../core/app_store.dart';
import '../../core/document_save.dart';
import '../../core/strings.dart';
import 'telemetry_format.dart';

typedef Reading = ({DateTime time, CayenneLppEntry entry});

class MetricSeries {
  MetricSeries(this.points);
  final List<Reading> points;
  static Map<String, MetricSeries> group(
    List<TelemetrySample> samples,
    DateTime? since,
  ) {
    final result = <String, MetricSeries>{};
    for (final sample in samples) {
      if (since != null && sample.time.isBefore(since)) continue;
      for (final e in sample.entries) {
        if (e.values.length != 1 || e.kind == CayenneLppKind.unixTime) continue;
        (result[telemetryLabel(e)] ??= MetricSeries(
          [],
        )).points.add((time: sample.time, entry: e));
      }
    }
    for (final series in result.values) {
      series.points.sort((a, b) => a.time.compareTo(b.time));
    }
    return result;
  }

  int get type => points.first.entry.type;
  late final values = points.map((p) => p.entry.values.single).toList();
  late final mean = values.reduce((a, b) => a + b) / values.length;
  late final change = values.last - values.first;
  late final low = values.reduce((a, b) => a < b ? a : b);
  late final high = values.reduce((a, b) => a > b ? a : b);
  String format(double value) {
    final e = points.first.entry;
    return telemetryValue(
      CayenneLppEntry(
        channel: e.channel,
        type: e.type,
        kind: e.kind,
        values: [value],
        raw: e.raw,
      ),
    );
  }

  bool stale(DateTime now, Duration gap) =>
      now.difference(points.last.time) > gap;
  int gaps(Duration gap) => [
    for (var i = 1; i < points.length; i++)
      if (points[i].time.difference(points[i - 1].time) > gap) i,
  ].length;
}

/// One row per component. Export no sender names, keys or arbitrary text.
String telemetryCsv(List<TelemetrySample> samples) {
  final out = StringBuffer(
    'received_utc,channel,type,kind,component,value,raw_hex\r\n',
  );
  for (final sample in samples) {
    for (final e in sample.entries) {
      final prefix =
          '${sample.time.toUtc().toIso8601String()},${e.channel},${e.type},${e.kind.name}';
      if (e.values.isEmpty) {
        final hex = e.raw
            .map((b) => b.toRadixString(16).padLeft(2, '0'))
            .join();
        out.write('$prefix,,,0x$hex\r\n');
      } else {
        for (var i = 0; i < e.values.length; i++) {
          out.write('$prefix,${i + 1},${e.values[i]},\r\n');
        }
      }
    }
  }
  return out.toString();
}

Future<void> exportTelemetryCsv(
  BuildContext context,
  List<TelemetrySample> samples, {
  bool file = false,
}) async {
  final yes = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      scrollable: true,
      title: Text(
        file
            ? strings.telemetryDashboardSaveCSV
            : strings.telemetryDashboardCopyCSV,
      ),
      content: Text(
        file
            ? strings.telemetryDashboardSaveAllReadingsAsAPlain(samples.length)
            : strings.telemetryDashboardCopyAllSavedSamplesForThis(
                samples.length,
              ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(c),
          child: Text(strings.cancelAction),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(c, true),
          child: Text(
            file
                ? strings.telemetryDashboardSaveCSV2
                : strings.telemetryDashboardCopyCSV2,
          ),
        ),
      ],
    ),
  );
  if (yes != true || !context.mounted) return;
  String message;
  try {
    final csv = telemetryCsv(samples);
    if (file) {
      if (!await saveDocument(
        'meshbase-telemetry.csv',
        utf8.encode(csv),
        'text/csv',
      ))
        return;
      message = strings.telemetryDashboardTelemetryCSVSaved;
    } else {
      await Clipboard.setData(ClipboardData(text: csv));
      message = strings.telemetryDashboardTelemetryCSVCopied;
    }
  } on Object {
    message = file
        ? strings.telemetryDashboardCouldNotSaveTelemetry
        : strings.telemetryDashboardCouldNotCopyTelemetry;
  }
  if (context.mounted)
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
}

class SensorDashboard extends StatefulWidget {
  const SensorDashboard({
    super.key,
    required this.samples,
    required this.name,
    this.peers,
    this.readPeer,
  });
  final Future<Map<String, String>> Function()? peers;
  final Future<List<TelemetrySample>> Function(String)? readPeer;
  final List<TelemetrySample> samples;
  final String name;
  @override
  State<SensorDashboard> createState() => _DashboardState();
}

class _DashboardState extends State<SensorDashboard> {
  int days = 0;
  int hours = 24;
  final selected = <String>{};
  bool loading = false;
  String? peer;
  List<TelemetrySample> other = [];
  Map<String, MetricSeries> _series(DateTime? since) {
    final here = MetricSeries.group(widget.samples, since);
    if (peer == null) return here;
    final types = MetricSeries.group(
      widget.samples,
      null,
    ).values.map((s) => s.points.first.entry.type).toSet();
    for (final pair in MetricSeries.group(other, since).entries) {
      if (types.contains(pair.value.points.first.entry.type))
        here['$peer · ${pair.key}'] = pair.value;
    }
    return here;
  }

  void _clearPeer() {
    selected.removeWhere((label) => label.startsWith('$peer · '));
    peer = null;
    other = [];
  }

  Future<void> _compare() async {
    setState(() => loading = true);
    try {
      final peers = await widget.peers!();
      if (!mounted) return;
      if (peers.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              strings.telemetryDashboardNoOtherNodesWithSavedReadings,
            ),
          ),
        );
        return;
      }
      setState(() => loading = false);
      final id = await showModalBottomSheet<String>(
        context: context,
        showDragHandle: true,
        builder: (c) => SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: [
              for (final row in peers.entries)
                ListTile(
                  title: Text(row.value),
                  onTap: () => Navigator.pop(c, row.key),
                ),
            ],
          ),
        ),
      );
      if (id == null || !mounted) return;
      setState(() => loading = true);
      final samples = await widget.readPeer!(id);
      if (!mounted) return;
      setState(() {
        _clearPeer();
        peer = peers[id];
        other = samples;
        final all = _series(null);
        final extra = all.entries.where((e) => e.key.startsWith('$peer · '));
        if (extra.isEmpty) {
          _clearPeer();
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                strings.telemetryDashboardNoMatchingNumericMeasurements,
              ),
            ),
          );
          return;
        }
        final local = all.entries.firstWhere(
          (e) => extra.any((p) => p.value.type == e.value.type),
        );
        final match = extra.firstWhere((p) => p.value.type == local.value.type);
        selected
          ..clear()
          ..add(local.key)
          ..add(match.key);
      });
    } on Object {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(strings.telemetryDashboardUnableToLoadComparison),
          ),
        );
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  void initState() {
    super.initState();
    selected.addAll(MetricSeries.group(widget.samples, null).keys.take(2));
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.messages;
    final now = DateTime.now();
    final gap = Duration(hours: hours);
    final series = _series(
      days == 0 ? null : now.subtract(Duration(days: days)),
    );
    final all = _series(null).keys;
    final colors = [
      context.palette.accent,
      context.palette.warning,
      context.palette.mapChat,
    ];
    final plotted = <MetricSeries, Color>{};
    for (final key in selected) {
      if (series[key] case final s?) plotted[s] = colors[plotted.length];
    }
    final times =
        plotted.keys.expand((s) => s.points.map((p) => p.time)).toList()
          ..sort();
    final theme = Theme.of(context).textTheme;
    return Scaffold(
      appBar: actionAppBar(
        context,
        title: strings.telemetryDashboardCompareReadings,
        actions: [
          IconButton(
            tooltip: strings.telemetryDashboardCopyCSV2,
            icon: const Icon(Icons.copy_outlined),
            onPressed: () => exportTelemetryCsv(context, widget.samples),
          ),
          IconButton(
            tooltip: strings.telemetryDashboardSaveCSV2,
            icon: const Icon(Icons.file_download_outlined),
            onPressed: () =>
                exportTelemetryCsv(context, widget.samples, file: true),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Row(
              children: [
                Expanded(child: Text(widget.name, style: theme.titleLarge)),
                const ManualHelpButton(ManualTopic.compareExport),
              ],
            ),
            if (all.isEmpty)
              Text(strings.telemetryDashboardNoNumericSensorsInThisHistory)
            else ...[
              if (widget.peers != null && widget.readPeer != null) ...[
                if (loading)
                  const LinearProgressIndicator()
                else if (peer == null)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: _compare,
                      icon: const Icon(Icons.compare_arrows),
                      label: Text(strings.telemetryDashboardCompareAnotherNode),
                    ),
                  )
                else
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(peer!),
                    subtitle: Text(
                      strings.telemetryDashboardCSVExportsOnly(widget.name),
                    ),
                    trailing: IconButton(
                      tooltip: strings.telemetryDashboardRemoveComparison,
                      onPressed: () => setState(_clearPeer),
                      icon: const Icon(Icons.close),
                    ),
                  ),
              ],
              Wrap(
                spacing: 8,
                children: [
                  for (final d in [0, 1, 7, 30])
                    ChoiceChip(
                      label: Text(
                        d == 0
                            ? strings.directoryAll
                            : d == 1
                            ? '24h'
                            : '${d}d',
                      ),
                      selected: days == d,
                      onSelected: (_) => setState(() => days = d),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Text(strings.telemetryDashboardChooseUpToThreeSensorsMatching),
              Wrap(
                spacing: 8,
                children: [
                  for (final key in all)
                    FilterChip(
                      label: Text(key),
                      selected: selected.contains(key),
                      onSelected:
                          !selected.contains(key) && selected.length == 3
                          ? null
                          : (value) => setState(() {
                              if (value) {
                                selected.add(key);
                              } else {
                                selected.remove(key);
                              }
                            }),
                    ),
                ],
              ),
              DropdownButton<int>(
                value: hours,
                isExpanded: true,
                items: [
                  for (final h in [1, 6, 12, 24, 48, 168])
                    DropdownMenuItem(
                      value: h,
                      child: Text(strings.telemetryDashboardMarkGapsAfterH(h)),
                    ),
                ],
                onChanged: (h) => setState(() => hours = h!),
              ),
              if (selected.isEmpty)
                Text(strings.telemetryDashboardChooseASensorToCompareReadings)
              else if (times.isEmpty)
                Text(strings.telemetryDashboardNoReadingsInThisRange)
              else ...[
                const SizedBox(height: 12),
                for (final label in selected)
                  if (series[label] case final s?) ...[
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      spacing: 12,
                      children: [
                        Text(label, style: theme.labelLarge),
                        Text(s.format(s.values.last), style: theme.labelLarge),
                      ],
                    ),
                    Semantics(
                      label: strings.telemetryDashboardTo(
                        label,
                        s.format(s.values.first),
                        s.format(s.values.last),
                      ),
                      child: SizedBox(
                        height: plotted.length == 1 ? 140 : 84,
                        child: CustomPaint(
                          key: ValueKey('sensor-plot-$label'),
                          painter: _Graph(
                            s,
                            plotted[s]!,
                            plotted.keys.where((v) => v.type == s.type),
                            gap,
                            times.first,
                            times.last,
                            context.palette.outline,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  children: [
                    for (final time in [times.first, times.last])
                      Text(
                        time.toLocal().toString().split('.').first,
                        style: theme.bodySmall,
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 12),
              for (final key in selected)
                if (series[key] case final s?)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(Icons.show_chart, color: plotted[s]),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(key, style: theme.titleMedium),
                              ),
                            ],
                          ),
                          Text(
                            strings.telemetrySamples(
                              s.format(s.values.last),
                              s.points.length,
                            ),
                            style: theme.titleMedium,
                          ),
                          Text(
                            strings.telemetryDashboardMinMax(
                              s.format(s.low),
                              s.format(s.high),
                            ),
                          ),
                          Text(
                            strings.telemetryDashboardAverage(s.format(s.mean)),
                          ),
                          if (s.points.length > 1)
                            Text(
                              strings.telemetryDashboardChange(
                                s.change > 0 ? '+' : '',
                                s.format(s.change),
                              ),
                            ),
                          if (s.stale(now, gap))
                            Text(
                              strings.telemetryDashboardStaleLastReceived(
                                s.points.last.time
                                    .toLocal()
                                    .toString()
                                    .split('.')
                                    .first,
                              ),
                            ),
                          if (s.gaps(gap) > 0)
                            Text(
                              strings.telemetryDashboardLongerThanH(
                                s.gaps(gap),
                                hours,
                              ),
                            ),
                        ],
                      ),
                    ),
                  )
                else
                  Text(strings.telemetryDashboardNoSamplesInRange(key)),
            ],
          ],
        ),
      ),
    );
  }
}

class _Graph extends CustomPainter {
  _Graph(
    this.series,
    this.color,
    Iterable<MetricSeries> sameType,
    this.gap,
    this.first,
    this.last,
    this.grid,
  ) : low = sameType.map((s) => s.low).reduce((a, b) => a < b ? a : b),
      high = sameType.map((s) => s.high).reduce((a, b) => a > b ? a : b);
  final MetricSeries series;
  final Color color;
  final double low, high;
  final Duration gap;
  final DateTime first, last;
  final Color grid;
  @override
  void paint(Canvas canvas, Size size) {
    final box = (Offset.zero & size).deflate(5);
    final duration = last.difference(first).inMilliseconds;
    for (final y in [box.top, box.center.dy, box.bottom]) {
      canvas.drawLine(
        Offset(box.left, y),
        Offset(box.right, y),
        Paint()..color = grid,
      );
    }
    {
      final s = series;
      final stroke = Paint()
        ..color = color
        ..strokeWidth = 2;
      Offset? prior;
      for (var i = 0; i < s.points.length; i++) {
        final t = s.points[i].time;
        final p = Offset(
          duration == 0
              ? box.center.dx
              : box.left +
                    box.width * t.difference(first).inMilliseconds / duration,
          high == low
              ? box.center.dy
              : box.bottom - box.height * (s.values[i] - low) / (high - low),
        );
        if (prior != null && t.difference(s.points[i - 1].time) <= gap)
          canvas.drawLine(prior, p, stroke);
        canvas.drawCircle(p, 2.5, stroke);
        prior = p;
      }
    }
  }

  @override
  bool shouldRepaint(_Graph old) => true;
}
