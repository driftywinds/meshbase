import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';

import 'strings.dart';

/// Phone-only metadata attached to the live history database.
class ChatLibrary extends ChangeNotifier {
  ChatLibrary([this._db]);
  final Database? _db;
  final _values = <String, String>{};
  static const _prefix = 'chat/';

  bool _focusComposer = false;
  bool _capitalize = true;
  bool get focusComposer => _focusComposer;
  bool get capitalize => _capitalize;
  Future<void> setFocusComposer(bool value) async {
    await _persist('focusComposer', value ? '1' : '');
    _focusComposer = value;
    notifyListeners();
  }

  Future<void> setCapitalize(bool value) async {
    await _persist('lowercaseComposer', value ? '' : '1');
    _capitalize = value;
    notifyListeners();
  }

  List<String>? _templates;
  List<String> get templates => _templates ?? strings.quickReplies;
  Future<void> setTemplates(List<String> values) async {
    if (values.any((v) => v.trim().isEmpty)) throw ArgumentError();
    final next = List<String>.unmodifiable(values);
    await _persist('quickReplies', jsonEncode(next));
    _templates = next;
    notifyListeners();
  }

  Future<void> restore() async {
    final rows = await _db?.query(
      'meta',
      where: "key GLOB 'chat/*' OR key IN ('quickReplies','focusComposer','lowercaseComposer')",
    );
    if (rows == null) return;
    for (final row in rows) {
      if (row['value'] case final String value) {
        if (row['key'] == 'focusComposer') {
          _focusComposer = value == '1';
          continue;
        }
        if (row['key'] == 'lowercaseComposer') {
          _capitalize = value != '1';
          continue;
        }
        if (row['key'] == 'quickReplies') {
          try {
            final parsed = jsonDecode(value);
            if (parsed is List &&
                parsed.every((v) => v is String && v.trim().isNotEmpty)) {
              _templates = List<String>.unmodifiable(parsed);
            }
          } on FormatException {
            // Malformed optional preferences must never block opening chats.
          }
          continue;
        }
        _values.putIfAbsent(row['key'] as String, () => value);
      }
    }
  }

  bool starred(String key, String id) =>
      _values.containsKey('$_prefix$key/star/$id');
  Future<void> toggleStar(String key, String id) => _toggle(key, 'star/$id');

  List<MapEntry<String, String>> get notes =>
      _values.entries.where((e) => e.key.startsWith('chat/notes/')).toList()
        ..sort((a, b) => b.key.compareTo(a.key));
  Future<void> saveNote(String text, {String? id}) async {
    final name = id ?? 'chat/notes/${DateTime.now().microsecondsSinceEpoch}';
    if (!name.startsWith('chat/notes/')) throw ArgumentError.value(id);
    await _persist(name, text);
    if (text.isEmpty) {
      _values.remove(name);
    } else {
      _values[name] = text;
    }
    notifyListeners();
  }

  bool compact(String key) => _values.containsKey('$_prefix$key/compact');
  Future<void> toggleCompact(String key) => _toggle(key, 'compact');

  int? tone(String key) => int.tryParse(_values['$_prefix$key/tone'] ?? '');
  Future<void> setTone(String key, int? index) async {
    final name = '$_prefix$key/tone';
    await _persist(name, index?.toString() ?? '');
    if (index == null) {
      _values.remove(name);
    } else {
      _values[name] = index.toString();
    }
    notifyListeners();
  }

  bool marked(String key) => _values.containsKey('$_prefix$key/unread');
  Future<void> toggleMarked(String key) => _toggle(key, 'unread');
  Future<void> opened(String key) async {
    if (!marked(key)) return;
    try {
      await toggleMarked(key);
    } on Object {
      debugPrint('Meshbase: could not clear the local unread reminder');
    }
  }

  bool archived(String key) => _values.containsKey('$_prefix$key/archived');
  Future<void> toggleArchive(String key) => _toggle(key, 'archived');

  bool get reactionsAccepted => _values.containsKey('chat/reactions');
  Future<void> acceptReactions() async {
    await _persist('chat/reactions', '1');
    _values['chat/reactions'] = '1';
  }

  bool pinned(String key) => _values.containsKey('$_prefix$key/pinned');

  Future<void> togglePin(String key) => _toggle(key, 'pinned');

  Future<void> _toggle(String key, String flag) async {
    final name = '$_prefix$key/$flag';
    final enable = !_values.containsKey(name);
    await _persist(name, enable ? '1' : '');
    if (enable) {
      _values[name] = '1';
    } else {
      _values.remove(name);
    }
    notifyListeners();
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
      await _persist(name, text);
    } on Object {
      // Preserve the draft in memory without logging user text or SQL.
      debugPrint('Meshbase: draft retained in memory only');
    }
  }

  Future<void> _persist(String name, String text) async {
    if (text.isEmpty) {
      await _db?.delete('meta', where: 'key = ?', whereArgs: [name]);
    } else {
      await _db?.insert('meta', {
        'key': name,
        'value': text,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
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
    notifyListeners();
  }
}
