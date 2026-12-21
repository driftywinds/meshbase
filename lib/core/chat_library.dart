import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';

/// Phone-only metadata attached to the live history database.
class ChatLibrary extends ChangeNotifier {
  ChatLibrary([this._db]);
  final Database? _db;
  final _values = <String, String>{};
  static const _prefix = 'chat/';

  Future<void> restore() async {
    final rows = await _db?.query('meta', where: "key GLOB 'chat/*'");
    if (rows == null) return;
    for (final row in rows) {
      if (row['value'] case final String value) {
        _values.putIfAbsent(row['key'] as String, () => value);
      }
    }
  }

  String? draft(String key) => _values['$_prefix$key/draft'];

  void writeDraft(String key, String text) {
    final name = '$_prefix$key/draft';
    if ((_values[name] ?? '') == text) return;
    if (text.isEmpty) {
      _values.remove(name);
    } else {
      _values[name] = text;
    }
    // CLI commands can contain credentials. Keep them only in memory.
    if (!key.startsWith('cli:')) unawaited(_save(name, text));
  }

  Future<void> _save(String name, String text) async {
    try {
      if (text.isEmpty) {
        await _db?.delete('meta', where: 'key = ?', whereArgs: [name]);
      } else {
        await _db?.insert('meta', {
          'key': name,
          'value': text,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
    } on Object {
      // Preserve the draft in memory without logging user text or SQL.
      debugPrint('Meshbase: draft retained in memory only');
    }
  }

  static Future<void> deleteRows(Transaction txn, [String? key]) async {
    final prefix = key == null ? _prefix : '$_prefix$key/';
    await txn.delete(
      'meta',
      where: 'substr(key, 1, ?) = ?',
      whereArgs: [prefix.length, prefix],
    );
  }

  void forget([String? key]) {
    _values.removeWhere(
      (name, _) => key == null || name.startsWith('$_prefix$key/'),
    );
  }
}
