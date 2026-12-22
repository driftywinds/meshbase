import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:meshcore_protocol/meshcore_protocol.dart';

import '../../app/theme/meshbase_theme.dart';
import '../../app/widgets/adaptive_title.dart';
import '../../app/widgets/mesh_widgets.dart';
import '../../core/app_model.dart';
import '../../core/radio/radio_controller.dart';
import '../../core/strings.dart';

typedef RadioReading = ({DateTime time, int? noise, int? battery});

/// Missing values are gaps, never zeroes or repeats of the last sample.
({int low, int high, double mean})? trendSummary(Iterable<int?> samples) {
  final values = samples.whereType<int>().toList();
  if (values.isEmpty) return null;
  return (
    low: values.reduce(math.min),
    high: values.reduce(math.max),
    mean: values.reduce((a, b) => a + b) / values.length,
  );
}

class RadioTrendsPage extends StatefulWidget {
  const RadioTrendsPage({super.key, required this.controller});
  final RadioController controller;
  @override
  State<RadioTrendsPage> createState() => _RadioTrendsPageState();
}

class _RadioTrendsPageState extends State<RadioTrendsPage>
    with WidgetsBindingObserver {
  // Display cadence only. The session owns command timeouts and serialisation.
  static const interval = Duration(seconds: 10);
  final readings = <RadioReading>[];
  late final MeshcoreSession? session;
  Timer? timer;
  int generation = 0;
  bool active = false, pending = false;
  String? notice;
  bool get connected =>
      session != null &&
      identical(widget.controller.session, session) &&
      widget.controller.model.connection == RadioConnection.connected;

  @override
  void initState() {
    super.initState();
    session = widget.controller.session;
    WidgetsBinding.instance.addObserver(this);
    widget.controller.model.addListener(_linkChanged);
  }

  void _linkChanged() {
    if (!connected &&
        mounted &&
        notice != strings.radioTrendsConnectionChangedReopenStatistics) {
      setState(
        () => _stop(strings.radioTrendsConnectionChangedReopenStatistics),
      );
    }
  }

  void _stop([String? reason]) {
    generation++;
    active = false;
    timer?.cancel();
    notice = reason;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (ModalRoute.isCurrentOf(context) == false && active)
      _stop(strings.radioTrendsStoppedWhenYouLeftThisScreen);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed && active)
      setState(() => _stop(strings.radioTrendsStoppedWhenTheAppBecameInactive));
  }

  @override
  void dispose() {
    _stop();
    widget.controller.model.removeListener(_linkChanged);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _start() {
    if (!connected ||
        active ||
        pending ||
        WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed)
      return;
    setState(() {
      readings.clear();
      notice = null;
      active = true;
    });
    unawaited(_sample(++generation));
  }

  Future<void> _sample(int token) async {
    bool valid() => mounted && active && generation == token && connected;
    if (!valid()) return;
    pending = true;
    try {
      int? noise, battery;
      try {
        final link = await widget.controller.getStats(1);
        if (link is LinkStats) noise = link.noiseFloor;
      } on Object {
        // Older firmware may support only one stats group.
      }
      if (!valid()) return;
      try {
        final core = await widget.controller.getStats(0);
        if (core is CoreStats && core.batteryMv > 0) battery = core.batteryMv;
      } on Object {
        // Leave an actual gap rather than reusing a previous voltage.
      }
      if (!valid()) return;
      if (noise == null && battery == null) {
        _stop(strings.radioTrendsNoReadingsAvailableCheckTheRadio);
        return;
      }
      readings.add((time: DateTime.now(), noise: noise, battery: battery));
      if (readings.length > 120) readings.removeAt(0);
      timer = Timer(interval, () => unawaited(_sample(token)));
    } finally {
      pending = false;
      if (mounted) setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.messages;
    return Scaffold(
      appBar: AppBar(title: AdaptiveTitle(strings.radioTrendsLiveRadioTrends)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.symmetric(vertical: 16),
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(strings.radioTrendsSampleTheConnectedRadioAboutEvery),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: active
                        ? () => setState(() => _stop())
                        : pending || !connected
                        ? null
                        : _start,
                    icon: Icon(active ? Icons.stop : Icons.play_arrow),
                    label: Text(
                      active
                          ? strings.radioTrendsStopSampling
                          : readings.isEmpty
                          ? strings.radioTrendsStartSampling
                          : strings.radioTrendsStartNewSession,
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (notice != null)
                    Text(notice!)
                  else if (active && readings.isEmpty)
                    Text(strings.radioTrendsWaitingForTheRadio),
                  if (readings.isNotEmpty)
                    Text(
                      strings.radioTrendsReadingsS(
                        active
                            ? strings.samplingActive
                            : strings.samplingStopped,
                        readings.length,
                        readings.last.time
                            .difference(readings.first.time)
                            .inSeconds,
                      ),
                    ),
                ],
              ),
            ),
            for (final noise in [true, false]) ...[
              SectionHeader(
                noise
                    ? strings.radioTrendsRadioNoiseFloor
                    : strings.radioTrendsRadioBatteryVoltage,
              ),
              _Metric(readings: readings, noise: noise),
            ],
          ],
        ),
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({required this.readings, required this.noise});
  final List<RadioReading> readings;
  final bool noise;
  @override
  Widget build(BuildContext context) {
    final strings = context.messages;
    final values = [for (final r in readings) noise ? r.noise : r.battery];
    final summary = trendSummary(values);
    final unit = noise ? 'dBm' : 'mV';
    return MeshCard(
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                readings.isEmpty
                    ? strings.radioTrendsNoSamplesYet
                    : values.last == null
                    ? strings.radioTrendsLatestReadingUnavailable
                    : '${values.last} $unit',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              if (summary != null) ...[
                const SizedBox(height: 12),
                SizedBox(
                  height: 88,
                  child: CustomPaint(
                    painter: _TrendPlot(
                      values,
                      [for (final r in readings) r.time],
                      summary.low,
                      summary.high,
                      context.palette.accent,
                      context.palette.outline,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  strings.radioTrendsLowHighMean(
                    summary.low,
                    summary.high,
                    summary.mean.toStringAsFixed(1),
                    unit,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _TrendPlot extends CustomPainter {
  _TrendPlot(
    this.values,
    this.times,
    this.low,
    this.high,
    this.color,
    this.grid,
  );
  final List<int?> values;
  final List<DateTime> times;
  final int low, high;
  final Color color, grid;
  @override
  void paint(Canvas canvas, Size size) {
    final box = (Offset.zero & size).deflate(4);
    final span = times.last.difference(times.first).inMilliseconds;
    for (final y in [box.top, box.center.dy, box.bottom]) {
      canvas.drawLine(
        Offset(box.left, y),
        Offset(box.right, y),
        Paint()..color = grid,
      );
    }
    final brush = Paint()
      ..color = color
      ..strokeWidth = 2;
    Offset? previous;
    for (final (i, value) in values.indexed) {
      if (value == null) {
        previous = null;
        continue;
      }
      final point = Offset(
        span <= 0
            ? box.center.dx
            : box.left +
                  box.width *
                      (times[i].difference(times.first).inMilliseconds / span)
                          .clamp(0, 1),
        high == low
            ? box.center.dy
            : box.bottom - box.height * (value - low) / (high - low),
      );
      if (previous != null) canvas.drawLine(previous, point, brush);
      canvas.drawCircle(point, 2.5, brush);
      previous = point;
    }
  }

  @override
  bool shouldRepaint(_TrendPlot old) => true;
}
