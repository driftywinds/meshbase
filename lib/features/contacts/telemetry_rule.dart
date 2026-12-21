import 'package:material_ui/material_ui.dart';

import '../../app/theme/meshbase_theme.dart';
import '../../app/widgets/mesh_alert_dialog.dart';
import '../../core/app_store.dart';
import '../../core/strings.dart';
import '../../core/telemetry_monitor.dart';
import 'telemetry_dashboard.dart';

Future<void> editSensorRule(
  BuildContext context,
  AppStore store,
  String radio,
  String node,
  String name,
  List<TelemetrySample> samples,
) async {
  final series = MetricSeries.group(samples, null);
  try {
    final current = await store.monitor.load(radio, node);
    if (!context.mounted) return;
    if (current != null && !series.containsKey(current.label)) {
      final remove = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          scrollable: true,
          title: Text(strings.telemetryRuleSensorUnavailable),
          content: Text(
            strings.telemetryRuleNoRetainedSamplesForRemove(current.label),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: Text(strings.telemetryRuleKeep),
            ),
            TextButton(
              onPressed: () => Navigator.pop(c, true),
              child: Text(strings.removeAction),
            ),
          ],
        ),
      );
      if (remove == true)
        await store.monitor.configure(radio, node, null, DateTime.now());
      return;
    }
    if (series.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(strings.telemetryRuleNoNumericSensorsAvailable)),
      );
      return;
    }
    final choice = await showDialog<({SensorRule? rule})>(
      context: context,
      builder: (_) =>
          SensorRuleDialog(current: current, series: series, name: name),
    );
    if (choice == null || !context.mounted) return;
    await store.monitor.configure(radio, node, choice.rule, DateTime.now());
    if (context.mounted)
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            choice.rule == null
                ? strings.telemetryRuleSensorAlertRemoved
                : strings.telemetryRuleSensorRuleSavedEnableSensorAlerts,
          ),
        ),
      );
  } on Object {
    if (context.mounted)
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(strings.telemetryRuleCouldNotUpdateTheSensorRule),
        ),
      );
  }
}

class SensorRuleDialog extends StatefulWidget {
  const SensorRuleDialog({
    required this.current,
    required this.series,
    required this.name,
    super.key,
  });
  final SensorRule? current;
  final Map<String, MetricSeries> series;
  final String name;
  @override
  State<SensorRuleDialog> createState() => _RuleState();
}

class _RuleState extends State<SensorRuleDialog> {
  late String metric = widget.series.containsKey(widget.current?.label)
      ? widget.current!.label
      : widget.series.keys.first;
  late int hours = widget.current?.hours ?? 0;
  late final low = TextEditingController(text: widget.current?.low?.toString());
  late final high = TextEditingController(
    text: widget.current?.high?.toString(),
  );
  String? error;
  @override
  void dispose() {
    low.dispose();
    high.dispose();
    super.dispose();
  }

  void _save() {
    final e = widget.series[metric]!.points.last.entry;
    final rule = SensorRule(
      name: widget.name,
      channel: e.channel,
      type: e.type,
      label: metric,
      low: double.tryParse(low.text.trim()),
      high: double.tryParse(high.text.trim()),
      hours: hours,
    );
    if (!rule.valid ||
        low.text.trim().isNotEmpty && rule.low == null ||
        high.text.trim().isNotEmpty && rule.high == null) {
      setState(() => error = strings.telemetryRuleEnterAValidRangeASingle);
      return;
    }
    Navigator.pop(context, (rule: rule));
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.messages;
    return MeshAlertDialog(
      title: Text(strings.telemetryHistorySensorAlert),
      content: SizedBox(
        width: 340,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: MeshbaseSpace.lg,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(strings.telemetryRuleOneRulePerNodeAlertsFollow),
            DropdownButton<String>(
              value: metric,
              isExpanded: true,
              items: [
                for (final key in widget.series.keys)
                  DropdownMenuItem(
                    value: key,
                    child: Text(key, overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: (key) => setState(() {
                metric = key!;
                low.clear();
                high.clear();
              }),
            ),
            Text(
              strings.telemetryRuleLatest(
                widget.series[metric]!.format(
                  widget.series[metric]!.values.last,
                ),
              ),
            ),
            for (final control in [low, high])
              TextField(
                controller: control,
                textInputAction: control == low
                    ? TextInputAction.next
                    : TextInputAction.done,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                  signed: true,
                ),
                decoration: InputDecoration(
                  floatingLabelBehavior: FloatingLabelBehavior.always,
                  labelText: control == low
                      ? strings.telemetryRuleAlertBelow
                      : strings.telemetryRuleAlertAbove,
                ),
              ),
            DropdownButton<int>(
              itemHeight: null,
              value: hours,
              isExpanded: true,
              items: [
                for (final h in [0, 1, 6, 12, 24, 48, 168])
                  DropdownMenuItem(
                    value: h,
                    child: Text(
                      h == 0
                          ? strings.telemetryRuleNoStaleAlert
                          : strings.telemetryRuleNoReadingForH(h),
                    ),
                  ),
              ],
              onChanged: (h) => setState(() => hours = h!),
            ),
            if (error != null)
              Text(
                error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
          ],
        ),
      ),
      actions: [
        if (widget.current != null)
          TextButton(
            onPressed: () => Navigator.pop(context, (rule: null)),
            child: Text(strings.removeAction),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(strings.cancelAction),
        ),
        FilledButton(onPressed: _save, child: Text(strings.saveAction)),
      ],
    );
  }
}
