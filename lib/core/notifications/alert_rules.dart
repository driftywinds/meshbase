import 'dart:async';
import 'dart:convert';

import '../notifications.dart';
import '../strings.dart';

class AlertRules {
  AlertRules();
  final Set<String> enabled = {};
  final Set<String> priority = {};
  int start = 22, end = 7, cooldown = 0, disconnect = 5, battery = 3500;
  final Set<String> repeaters = {};
  bool matchesRepeater(String id) =>
      !enabled.contains('selectedRepeaters') || repeaters.contains(id);
  final Map<String, String> channelWords = {};
  static String scope(String key, String name, int hash) =>
      jsonEncode([key, name, hash]);
  String digest = 'off';
  String words = '';
  final _last = <String, DateTime>{};

  String encode() => jsonEncode({
    'enabled': enabled.toList(),
    'priority': priority.toList(),
    'repeaters': repeaters.toList(),
    'start': start,
    'end': end,
    'cooldown': cooldown,
    'disconnect': disconnect,
    'battery': battery,
    'digest': digest,
    'words': words,
    'channelWords': channelWords,
  });
  factory AlertRules.parse(String? raw) {
    if (raw == null) return AlertRules();
    final data = jsonDecode(raw) as Map;
    return AlertRules()
      ..repeaters.addAll(List<String>.from(data['repeaters'] as List? ?? []))
      ..enabled.addAll(List<String>.from(data['enabled'] as List))
      ..priority.addAll(List<String>.from(data['priority'] as List))
      ..start = data['start'] as int
      ..end = data['end'] as int
      ..cooldown = data['cooldown'] as int
      ..disconnect = data['disconnect'] as int
      ..battery = data['battery'] as int
      ..channelWords.addAll(
        Map<String, String>.from(data['channelWords'] as Map? ?? {}),
      )
      ..digest = const ['day', 'week'].contains(data['digest'])
          ? data['digest'] as String
          : 'off'
      ..words = data['words'] as String;
  }
  bool quiet(DateTime time) =>
      enabled.contains('quiet') &&
      (start < end
          ? time.hour >= start && time.hour < end
          : time.hour >= start || time.hour < end);
  bool allows(
    String id,
    DateTime now, {
    String? channelText,
    String? channelScope,
    String? peer,
  }) {
    if (channelText != null && enabled.contains('keywords')) {
      final keys = (channelWords[channelScope] ?? words)
          .toLowerCase()
          .split(',')
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty);
      if (keys.isNotEmpty && !keys.any(channelText.toLowerCase().contains))
        return false;
    }
    if (peer != null && priority.contains(peer)) return true;
    if (quiet(now)) return false;
    if (cooldown == 0) return true;
    final last = _last[id];
    if (last != null &&
        now.isBefore(last.add(Duration(minutes: cooldown))) &&
        !now.isBefore(last))
      return false;
    _last.removeWhere(
      (_, at) => now.difference(at) >= Duration(minutes: cooldown),
    );
    _last[id] = now;
    return true;
  }

  Future<void> alert(
    String event,
    String id,
    String title,
    String message,
  ) async {
    if (!enabled.contains(event) || !allows('$event:$id', DateTime.now()))
      return;
    await ChatNotifications.show(
      threadKey: 'alert:$event:$id',
      title: title,
      body: message,
    );
  }

  void checkBattery(int mv) {
    if (mv > 0 && mv <= battery)
      unawaited(
        alert(
          'battery',
          'radio',
          strings.alertRulesLowRadioBattery,
          strings.alertRulesLastReportedVoltageMV(mv),
        ),
      );
  }
}
