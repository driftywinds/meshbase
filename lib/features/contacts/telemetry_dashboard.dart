import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshcore_protocol/meshcore_protocol.dart';

import '../../app/theme/meshbase_theme.dart';
import '../../core/app_store.dart';
import '../../core/document_save.dart';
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
      title: Text(file ? 'Save CSV?' : 'Copy CSV?'),
      content: Text(
        file
            ? 'Save all ${samples.length} readings as a plain CSV file? This may include precise locations and timestamps. Choose a trusted destination.'
            : 'Copy all ${samples.length} saved samples for this node to the clipboard? This may include precise locations and timestamps. Other apps may be able to read your clipboard.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(c),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(c, true),
          child: Text(file ? 'Save CSV' : 'Copy CSV'),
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
      message = 'Telemetry CSV saved.';
    } else {
      await Clipboard.setData(ClipboardData(text: csv));
      message = 'Telemetry CSV copied.';
    }
  } on Object {
    message = file ? 'Could not save telemetry.' : 'Could not copy telemetry.';
  }
  if (context.mounted)
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
}

class SensorDashboard extends StatefulWidget {
  const SensorDashboard({super.key, required this.samples, required this.name});
  final List<TelemetrySample> samples;
  final String name;
  @override
  State<SensorDashboard> createState() => _DashboardState();
}

class _DashboardState extends State<SensorDashboard> {
  int days = 0;
  int hours = 24;
  final selected = <String>{};
  @override
  void initState() {
    super.initState();
    selected.addAll(MetricSeries.group(widget.samples, null).keys.take(2));
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final gap = Duration(hours: hours);
    final series = MetricSeries.group(
      widget.samples,
      days == 0 ? null : now.subtract(Duration(days: days)),
    );
    final all = MetricSeries.group(widget.samples, null).keys;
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
      appBar: AppBar(
        title: const Text('Compare readings'),
        actions: [
          IconButton(
            tooltip: 'Copy CSV',
            icon: const Icon(Icons.copy_outlined),
            onPressed: () => exportTelemetryCsv(context, widget.samples),
          ),
          IconButton(
            tooltip: 'Save CSV',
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
            Text(widget.name, style: theme.titleLarge),
            if (all.isEmpty)
              const Text('No numeric sensors in this history.')
            else ...[
              Wrap(
                spacing: 8,
                children: [
                  for (final d in [0, 1, 7, 30])
                    ChoiceChip(
                      label: Text(
                        d == 0
                            ? 'All'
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
              const Text(
                'Choose up to three sensors. Graphs align in time. Each sensor has its own scale.',
              ),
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
                      child: Text('Mark gaps after $h h'),
                    ),
                ],
                onChanged: (h) => setState(() => hours = h!),
              ),
              if (selected.isEmpty)
                const Text('Choose a sensor to compare readings.')
              else if (times.isEmpty)
                const Text('No readings in this range.')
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
                      label:
                          '$label · ${s.format(s.values.first)} to ${s.format(s.values.last)}',
                      child: SizedBox(
                        height: plotted.length == 1 ? 140 : 84,
                        child: CustomPaint(
                          key: ValueKey('sensor-plot-$label'),
                          painter: _Graph(
                            {s: plotted[s]!},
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
                            '${s.format(s.values.last)} · ${s.points.length} ${s.points.length == 1 ? 'sample' : 'samples'}',
                            style: theme.titleMedium,
                          ),
                          Text(
                            'Min ${s.format(s.low)} · Max ${s.format(s.high)}',
                          ),
                          Text('Average ${s.format(s.mean)}'),
                          if (s.points.length > 1)
                            Text(
                              'Change ${s.change > 0 ? '+' : ''}${s.format(s.change)}',
                            ),
                          if (s.stale(now, gap))
                            Text(
                              'Stale · last received ${s.points.last.time.toLocal().toString().split('.').first}',
                            ),
                          if (s.gaps(gap) > 0)
                            Text(
                              '${s.gaps(gap)} ${s.gaps(gap) == 1 ? 'gap' : 'gaps'} longer than $hours h',
                            ),
                        ],
                      ),
                    ),
                  )
                else
                  Text('$key · no samples in range'),
            ],
          ],
        ),
      ),
    );
  }
}

class _Graph extends CustomPainter {
  const _Graph(this.series, this.gap, this.first, this.last, this.grid);
  final Map<MetricSeries, Color> series;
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
    for (final s in series.keys) {
      final stroke = Paint()
        ..color = series[s]!
        ..strokeWidth = 2;
      Offset? prior;
      for (var i = 0; i < s.points.length; i++) {
        final t = s.points[i].time;
        final p = Offset(
          duration == 0
              ? box.center.dx
              : box.left +
                    box.width * t.difference(first).inMilliseconds / duration,
          s.high == s.low
              ? box.center.dy
              : box.bottom -
                    box.height * (s.values[i] - s.low) / (s.high - s.low),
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
