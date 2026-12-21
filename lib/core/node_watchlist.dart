import 'package:crypto/crypto.dart';
import 'package:sqflite/sqflite.dart';

import 'notifications/alert_rules.dart';

enum WatchDecision { normal, suppress, notify }

/// Watch membership and the last alert receipt are local to a full radio/node
/// pair. Names and location data are deliberately absent from these records.
class NodeWatchlist {
  NodeWatchlist(this.db);
  final Database db;
  static final _hex = RegExp(r'^[0-9a-f]{64}$');
  static bool valid(String key) => _hex.hasMatch(key.toLowerCase());
  static String notificationId(String radio) =>
      'alert:watch:${sha256.convert(_prefix(radio).codeUnits)}';

  static String _prefix(String radio) {
    if (!valid(radio)) throw const FormatException();
    return 'nodeWatch:${radio.toLowerCase()}:';
  }

  static String _id(String radio, String key) {
    if (!valid(key) || key.toLowerCase() == radio.toLowerCase())
      throw const FormatException();
    return '${_prefix(radio)}${key.toLowerCase()}';
  }

  // Missing = unwatched. A silent entry has no alerts. Otherwise retain the
  // last notification time for deduplication across reconnects and app restarts.
  Future<Map<String, bool>> list(String radio) async {
    final prefix = _prefix(radio);
    final rows = await db.query(
      'meta',
      where: 'key GLOB ?',
      whereArgs: ['$prefix*'],
    );
    return {
      for (final row in rows)
        (row['key'] as String).substring(prefix.length):
            row['value'] != 'silent',
    };
  }

  /// Clear cooldown timestamps alongside Heard rows. An archive clears all
  /// radios from the live database, whereas Heard clears only one.
  static Future<void> clearReceipts(
    DatabaseExecutor txn, {
    String? radio,
  }) async {
    final prefix = radio == null ? 'nodeWatch:' : _prefix(radio);
    await txn.update(
      'meta',
      {'value': 'on'},
      where: "key GLOB ? AND value NOT IN ('silent', 'on')",
      whereArgs: ['$prefix*'],
    );
  }

  Future<void> set(String radio, String key, {required bool? alerts}) async {
    final id = _id(radio, key);
    if (alerts == null) {
      await db.delete('meta', where: 'key=?', whereArgs: [id]);
    } else {
      await db.insert('meta', {
        'key': id,
        'value': alerts ? 'on' : 'silent',
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    }
  }

  /// Called only for actual advert pushes. A watched alert replaces, rather
  /// than duplicates, a favourite/repeater alert for the same observation.
  Future<WatchDecision> claim(
    String radio,
    String node,
    DateTime now,
    AlertRules rules,
  ) async {
    final id = _id(radio, node);
    return db.transaction((txn) async {
      final rows = await txn.query('meta', where: 'key=?', whereArgs: [id]);
      if (rows.isEmpty || rows.single['value'] == 'silent')
        return WatchDecision.normal;
      if (rules.quiet(now)) return WatchDecision.suppress;
      final last = int.tryParse(rows.single['value'] as String);
      final ms = now.millisecondsSinceEpoch;
      final delay = Duration(minutes: rules.cooldown < 5 ? 5 : rules.cooldown);
      if (last != null && ms >= last && ms - last < delay.inMilliseconds)
        return WatchDecision.suppress;
      await txn.update(
        'meta',
        {'value': ms.toString()},
        where: 'key=?',
        whereArgs: [id],
      );
      return WatchDecision.notify;
    });
  }
}
