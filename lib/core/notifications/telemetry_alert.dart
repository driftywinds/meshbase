import 'alert_rules.dart';

AlertRules? activeRules;

Future<void> notifyTelemetry(
  String nodeKey,
  String title,
  String message,
) async {
  await activeRules?.alert('telemetry', nodeKey, title, message);
}
