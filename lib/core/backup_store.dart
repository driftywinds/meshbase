import 'dart:convert';
import 'dart:typed_data';

import 'package:meshcore_protocol/meshcore_protocol.dart' show parseCayenneLpp;
import 'package:sqflite/sqflite.dart';

import 'app_model.dart';
import 'app_store.dart';
import 'chat_message.dart';
import 'contact_directory.dart';
import 'strings.dart';

enum BackupSection {
  chats,
  directory,
  settings,
  telemetry;

  String get label => switch (this) {
    chats => strings.backupChats,
    directory => strings.backupDirectory,
    settings => strings.backupAppearance,
    telemetry => strings.backupTelemetry,
  };
}

class BackupStore {
  BackupStore(this.db);
  final Database db;
  static const _settings = {
    'themeMode',
    'themeAccent',
    'chatTextSize',
    'deliveryStatusDisplay',
    'toolbarConfig',
    'contactsSort',
  };
  static const _columns = [
    'client_id',
    'thread_key',
    'direction',
    'text',
    'sent_at',
    'received_at',
    'status',
    'sender_name',
    'txt_type',
    'sender_prefix',
    'attempt',
    'snr',
    'path_length',
    'ack_trip_ms',
    'dedupe_key',
  ];
  static bool _chat(String key) =>
      key.startsWith('contact:') || key.startsWith('channel:');
  static bool _metadata(String key) =>
      key.startsWith('chat/notes/') ||
      key.startsWith('chat/contact:') ||
      key.startsWith('chat/channel:');
  Future<void> _sameRadio(Transaction txn, String owner) async {
    final row = await txn.query('meta', where: 'key=?', whereArgs: ['device']);
    if (!RegExp(r'^[a-fA-F0-9]{64}$').hasMatch(owner) ||
        row.isEmpty ||
        jsonDecode(row.first['value'] as String)['publicKeyHex'] != owner)
      throw const FormatException('Radio mismatch');
  }

  Future<Map<String, Object?>> export(
    String owner,
    Set<BackupSection> sections,
  ) => db.transaction((txn) async {
    await _sameRadio(txn, owner);
    final data = <String, Object?>{'radio': owner};
    final meta = await txn.query('meta');
    Map<String, String> values(bool Function(String) include) => {
      for (final row in meta)
        if (include(row['key'] as String))
          row['key'] as String: row['value'] as String,
    };
    if (sections.contains(BackupSection.settings))
      data['settings'] = values(_settings.contains);
    if (sections.contains(BackupSection.chats)) {
      data['chats'] = await txn.query(
        'messages',
        columns: _columns,
        where: "(thread_key LIKE 'contact:%' OR thread_key LIKE 'channel:%') AND txt_type NOT IN (1,3)",
        orderBy: 'id',
      );
      data['chatExtras'] = values(_metadata);
    }
    if (sections.contains(BackupSection.directory)) {
      final prefix = 'directory/${owner.toLowerCase()}/';
      final entries = values((key) => key.startsWith(prefix));
      for (final row in await txn.query('contacts')) {
        final key = row['publicKeyHex'] as String;
        final id = '$prefix${key.toLowerCase()}';
        final old = entries[id];
        final c = ContactView(
          id: row['id'] as String,
          name: row['name'] as String,
          type: ContactType.values[row['type'] as int],
          publicKeyHex: key,
          localName: row['localName'] as String,
          advertName: row['advertName'] as String,
          latE6: row['latE6'] as int?,
          lonE6: row['lonE6'] as int?,
          lastAdvert: row['lastAdvert'] == null
              ? null
              : DateTime.fromMillisecondsSinceEpoch(row['lastAdvert'] as int),
        );
        entries[id] =
            (old == null
                    ? DirectoryEntry(c)
                    : DirectoryEntry.decode(old).update(c, archived: false))
                .encode();
      }
      data['directory'] = entries;
    }
    if (sections.contains(BackupSection.telemetry)) {
      data['telemetry'] = [
        for (final row in await txn.query(
          'telemetry',
          where: 'radio=?',
          whereArgs: [owner],
          orderBy: 'id',
        ))
          [
            row['node'],
            row['received_ms'],
            base64Encode(row['payload'] as Uint8List),
          ],
      ];
    }
    return data;
  });

  /// Additive only. Imported history must never be transmitted, claim an
  /// outstanding ACK, issue a CLI command, or replace a live contact.
  Future<void> restore(
    String owner,
    Map<String, dynamic> data,
    Set<BackupSection> sections,
  ) => db.transaction((txn) async {
    await _sameRadio(txn, owner);
    if (data['radio'] != owner) throw const FormatException();
    Future<void> add(String key, String value) async {
      await txn.insert('meta', {
        'key': key,
        'value': value,
      }, conflictAlgorithm: ConflictAlgorithm.ignore);
    }

    for (final section in sections) {
      final content = data[section.name];
      if (content == null) continue;
      switch (section) {
        case BackupSection.chats:
          for (final item in content as List) {
            final map = item as Map;
            final key = map['thread_key'] as String;
            if (!_chat(key) || ![0, 2].contains(map['txt_type']))
              throw const FormatException();
            final row = <String, Object?>{
              for (final column in _columns) column: map[column],
            };
            final status = AppStore.statusFromInt(map['status'] as int?);
            if (status == MessageStatus.queued ||
                status == MessageStatus.sending) {
              row['status'] = AppStore.statusToInt(MessageStatus.cancelled);
            } else if (status == MessageStatus.sent &&
                key.startsWith('contact:')) {
              row['status'] = AppStore.statusToInt(MessageStatus.unconfirmed);
            }
            await txn.insert(
              'messages',
              row,
              conflictAlgorithm: ConflictAlgorithm.ignore,
            );
          }
          for (final e in (data['chatExtras'] as Map).entries) {
            final key = e.key as String;
            if (_metadata(key)) await add(key, e.value as String);
          }
        case BackupSection.directory:
          for (final raw in (content as Map).values) {
            final entry = DirectoryEntry.decode(raw as String);
            final key = entry.snapshot.publicKeyHex.toLowerCase();
            if (!RegExp(r'^[a-f0-9]{64}$').hasMatch(key))
              throw const FormatException();
            await add('directory/${owner.toLowerCase()}/$key', entry.encode());
          }
        case BackupSection.settings:
          for (final e in (content as Map).entries) {
            if (_settings.contains(e.key))
              await add(e.key as String, e.value as String);
          }
        case BackupSection.telemetry:
          final existing = (await txn.query(
            'telemetry',
            distinct: true,
            columns: ['node'],
            where: 'radio=?',
            whereArgs: [owner],
          )).map((e) => e['node']).toSet();
          final nodes = <String>{};
          for (final sample in content as List) {
            final values = sample as List;
            final node = values[0] as String;
            if (existing.contains(node)) continue;
            final time = values[1] as int;
            final bytes = base64Decode(values[2] as String);
            if (bytes.length > 255 || parseCayenneLpp(bytes).isEmpty)
              throw const FormatException();
            nodes.add(node);
            await txn.rawInsert(
              'INSERT INTO telemetry(radio,node,received_ms,payload) SELECT ?,?,?,? WHERE NOT EXISTS (SELECT 1 FROM telemetry WHERE radio=? AND node=? AND received_ms=? AND payload=?)',
              [owner, node, time, bytes, owner, node, time, bytes],
            );
          }
          for (final node in nodes) {
            final pref = await txn.query(
              'meta',
              where: 'key=?',
              whereArgs: ['telemetryLimit:$owner:$node'],
            );
            final limit = int.tryParse(
              pref.firstOrNull?['value']?.toString() ?? '',
            );
            await txn.rawDelete(
              'DELETE FROM telemetry WHERE radio=? AND node=? AND id NOT IN (SELECT id FROM telemetry WHERE radio=? AND node=? ORDER BY received_ms DESC,id DESC LIMIT ?)',
              [
                owner,
                node,
                owner,
                node,
                AppStore.telemetryLimits.contains(limit)
                    ? limit
                    : AppStore.telemetryLimit,
              ],
            );
          }
      }
    }
  });
}
