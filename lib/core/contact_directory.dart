import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import 'app_model.dart';

/// Keys always use both full public identities. Names and prefixes collide.
class DirectoryEntry {
  const DirectoryEntry(
    this.snapshot, {
    this.note = '',
    this.labels = '',
    this.archived = false,
  });
  final ContactView snapshot;
  final String note, labels;
  final bool archived;
  Set<String> get groups =>
      labels.split(',').map((s) => s.trim()).where((s) => s.isNotEmpty).toSet();

  DirectoryEntry update(
    ContactView current, {
    String? note,
    String? labels,
    bool? archived,
  }) => DirectoryEntry(
    current,
    note: note ?? this.note,
    labels: labels ?? this.labels,
    archived: archived ?? this.archived,
  );

  String encode() {
    final c = snapshot;
    return jsonEncode({
      'id': c.id,
      'key': c.publicKeyHex,
      'name': c.name,
      'type': c.type.name,
      'alias': c.localName,
      'advert': c.advertName,
      'last': c.lastAdvert?.millisecondsSinceEpoch,
      'lat': c.latE6,
      'lon': c.lonE6,
      'note': note,
      'labels': labels,
      'archived': archived,
    });
  }

  factory DirectoryEntry.decode(String raw) {
    final d = jsonDecode(raw) as Map<String, dynamic>;
    final last = d['last'] as int?;
    return DirectoryEntry(
      ContactView(
        id: d['id'] as String,
        publicKeyHex: d['key'] as String,
        name: d['name'] as String,
        type: ContactType.values.byName(d['type'] as String),
        localName: d['alias'] as String,
        advertName: d['advert'] as String,
        latE6: d['lat'] as int?,
        lonE6: d['lon'] as int?,
        lastAdvert: last == null
            ? null
            : DateTime.fromMillisecondsSinceEpoch(last),
      ),
      archived: d['archived'] as bool,
      note: d['note'] as String,
      labels: d['labels'] as String,
    );
  }
}

class ContactDirectory {
  ContactDirectory(this._db);
  final Database _db;
  static String _id(String key) {
    if (!RegExp(r'^[0-9a-fA-F]{64}$').hasMatch(key))
      throw ArgumentError('Expected a full radio or node identity');
    return key.toLowerCase();
  }

  Future<Map<String, DirectoryEntry>> load(String radio) async {
    final prefix = 'directory/${_id(radio)}/';
    final rows = await _db.query(
      'meta',
      where: 'key GLOB ?',
      whereArgs: ['$prefix*'],
    );
    final entries = <String, DirectoryEntry>{};
    for (final row in rows) {
      final item = DirectoryEntry.decode(row['value'] as String);
      final key = _id(item.snapshot.publicKeyHex);
      if (row['key'] != '$prefix$key')
        throw const FormatException('Mismatched directory key');
      entries[key] = item;
    }
    return entries;
  }

  Future<void> save(String radio, DirectoryEntry item) async {
    final key = 'directory/${_id(radio)}/${_id(item.snapshot.publicKeyHex)}';
    await _db.insert('meta', {
      'key': key,
      'value': item.encode(),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> forget(String radio, String key) async {
    await _db.delete(
      'meta',
      where: 'key = ?',
      whereArgs: ['directory/${_id(radio)}/${_id(key)}'],
    );
  }
}
