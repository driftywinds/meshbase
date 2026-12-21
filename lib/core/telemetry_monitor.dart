import 'dart:convert';

import 'package:meshcore_protocol/meshcore_protocol.dart';
import 'package:sqflite/sqflite.dart';

import 'strings.dart';

typedef SensorAlert = Future<void> Function(
  String id,
  String title,
  String message,
);

class SensorRule {
  const SensorRule({
    required this.channel,
    required this.type,
    required this.label,
    required this.name,
    this.low,
    this.high,
    this.hours = 0,
  });
  final int channel, type, hours;
  final String label, name;
  final double? low, high;
  bool get valid =>
      (low != null || high != null || hours > 0) &&
      (low?.isFinite ?? true) &&
      (high?.isFinite ?? true) &&
      (low == null || high == null || low! < high!);
  // Preserve the stored threshold identifiers across language changes.
  String? outside(double value) {
    if (low != null && value < low!) return 'below $low';
    if (high != null && value > high!) return 'above $high';
    return null;
  }

  factory SensorRule.read(Map<String, dynamic> data) => SensorRule(
    channel: data['channel'],
    type: data['type'],
    label: data['label'],
    name: data['name'],
    low: data['low'],
    high: data['high'],
    hours: data['hours'],
  );
  Map<String, Object?> get json => {
    'channel': channel,
    'type': type,
    'name': name,
    'label': label,
    'low': low,
    'high': high,
    'hours': hours,
  };
}

class TelemetryMonitor {
  TelemetryMonitor(this.db);
  final Database db;
  SensorAlert? notify;
  static const prefix = 'sensorRule:';
  String _key(String radio, String node) => '$prefix$radio:$node';
  Future<Map<String, dynamic>?> _read(DatabaseExecutor db, String key) async {
    final rows = await db.query('meta', where: 'key=?', whereArgs: [key]);
    return rows.isEmpty
        ? null
        : jsonDecode(rows.first['value'] as String) as Map<String, dynamic>;
  }

  Future<SensorRule?> load(String radio, String node) async {
    final state = await _read(db, _key(radio, node));
    return state == null ? null : SensorRule.read(state);
  }

  Future<void> configure(
    String radio,
    String node,
    SensorRule? rule,
    DateTime now,
  ) async {
    final key = _key(radio, node);
    if (rule == null) {
      await db.delete('meta', where: 'key=?', whereArgs: [key]);
      return;
    }
    if (!rule.valid) throw ArgumentError.value(rule);
    await db.insert('meta', {
      'key': key,
      'value': jsonEncode({...rule.json, 'last': now.millisecondsSinceEpoch}),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> _write(
    DatabaseExecutor db,
    String key,
    Map<String, dynamic> state,
  ) => db.update(
    'meta',
    {'value': jsonEncode(state)},
    where: 'key=?',
    whereArgs: [key],
  );

  Future<void> receive(
    String radio,
    String node,
    int ms,
    List<CayenneLppEntry> entries,
  ) async {
    final key = _key(radio, node);
    final alert = await db.transaction((txn) async {
      final state = await _read(txn, key);
      if (state == null) return null;
      final rule = SensorRule.read(state);
      final hit = entries
          .where(
            (e) =>
                e.type == rule.type &&
                e.channel == rule.channel &&
                e.values.length == 1,
          )
          .firstOrNull;
      if (hit == null) return null;
      final value = hit.values.single;
      final side = rule.outside(value);
      final changed = state['side'] != side;
      await _write(txn, key, {...rule.json, 'last': ms, 'side': side});
      if (side == null || !changed) return null;
      return (
        rule.name,
        strings.telemetryMonitorIsObserved(
          rule.label,
          side.startsWith('below ')
              ? strings.telemetryMonitorBelow(rule.low!)
              : strings.telemetryMonitorAbove(rule.high!),
          value,
        ),
      );
    });
    if (alert != null) await notify?.call(key, alert.$1, alert.$2);
  }

  Future<void> checkStale(DateTime now) async {
    if (notify == null) return;
    final alerts = await db.transaction((txn) async {
      final messages = <(String, String, String)>[];
      for (final row in await txn.query(
        'meta',
        where: 'key LIKE ?',
        whereArgs: ['$prefix%'],
      )) {
        final key = row['key'] as String;
        try {
          final state =
              jsonDecode(row['value'] as String) as Map<String, dynamic>;
          final rule = SensorRule.read(state);
          if (rule.hours <= 0 || state['sent'] == true) continue;
          final last = DateTime.fromMillisecondsSinceEpoch(
            state['last'] as int,
          );
          if (now.difference(last) < Duration(hours: rule.hours)) continue;
          state['sent'] = true;
          await _write(txn, key, state);
          messages.add((
            key,
            rule.name,
            strings.telemetryMonitorNoNewReadingInHours(rule.label, rule.hours),
          ));
        } on FormatException {
          continue;
        } on TypeError {
          continue;
        }
      }
      return messages;
    });
    for (final m in alerts) {
      await notify?.call(m.$1, m.$2, m.$3);
    }
  }
}
