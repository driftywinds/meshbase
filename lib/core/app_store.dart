import 'dart:convert';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'app_model.dart';
import 'chat_message.dart';

/// SQLite store for radio state and message history, implementing the schema in
/// `docs/message-store.md`. The radio keeps almost nothing (a 16-slot RAM
/// queue), so this is the system of record once messages are drained.
class AppStore {
  AppStore(this._db);

  final Database _db;

  /// Opens the on-device database, creating the v1 schema on first run.
  static Future<AppStore> open() async {
    final path = p.join(await getDatabasesPath(), 'meshbase.db');
    try {
      return AppStore(await _openAt(path));
    } on DatabaseException {
      // Some Android builds ship SQLite without the module an older schema
      // needed. A database that cannot open is unusable, so start over.
      await deleteDatabase(path);
      return AppStore(await _openAt(path));
    }
  }

  static Future<Database> _openAt(String path) => openDatabase(
    path,
    version: 2,
    onCreate: (Database db, int version) => createSchema(db),
    onUpgrade: (Database db, int oldVersion, int newVersion) async {
      if (oldVersion < 2) {
        // v1 created an FTS5 table, which not every Android SQLite has.
        await db.execute('DROP TRIGGER IF EXISTS messages_ai');
        await db.execute('DROP TRIGGER IF EXISTS messages_ad');
        await db.execute('DROP TRIGGER IF EXISTS messages_au');
        await db.execute('DROP TABLE IF EXISTS messages_fts');
      }
    },
  );

  /// Creates the v1 schema. Shared with tests that open an in-memory database.
  static Future<void> createSchema(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE channels (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        hash INTEGER NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE contacts (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        type INTEGER NOT NULL,
        publicKeyHex TEXT NOT NULL,
        lastAdvert INTEGER,
        pathDirect INTEGER NOT NULL DEFAULT 1,
        hops INTEGER,
        latE6 INTEGER,
        lonE6 INTEGER,
        favourite INTEGER NOT NULL DEFAULT 0
      )
    ''');
    await db.execute('''
      CREATE TABLE messages (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        client_id TEXT NOT NULL UNIQUE,
        thread_key TEXT NOT NULL,
        direction INTEGER NOT NULL,
        text TEXT NOT NULL,
        sent_at INTEGER NOT NULL,
        received_at INTEGER NOT NULL,
        status INTEGER NOT NULL,
        ack_tag INTEGER,
        sender_name TEXT,
        dedupe_key TEXT NOT NULL UNIQUE
      )
    ''');
    await db.execute(
      'CREATE INDEX messages_thread_time ON messages (thread_key, sent_at, id)',
    );
    await db.execute('CREATE INDEX messages_ack ON messages (ack_tag)');
    await db.execute('''
      CREATE TABLE thread_state (
        thread_key TEXT PRIMARY KEY,
        last_read_id INTEGER NOT NULL DEFAULT 0
      )
    ''');
    await db.execute('''
      CREATE TABLE meta (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
      )
    ''');
  }

  Future<void> close() => _db.close();

  // ---------------------------------------------------------------- device

  Future<void> saveDevice(RadioDevice device) async {
    final json = <String, Object?>{
      'name': device.name,
      'firmware': device.firmware,
      'nodeName': device.nodeName,
      'publicKeyHex': device.publicKeyHex,
      'channelSlots': device.channelSlots,
      'contactCap': device.contactCap,
      'freqKhz': device.freqKhz,
      'bwHz': device.bwHz,
      'sf': device.sf,
      'cr': device.cr,
      'txPowerDbm': device.txPowerDbm,
      'batteryMv': device.batteryMv,
      'storageUsedKb': device.storageUsedKb,
      'storageTotalKb': device.storageTotalKb,
      'pathHashMode': device.pathHashMode,
      'latE6': device.latE6,
      'lonE6': device.lonE6,
      'multiAcks': device.multiAcks,
      'advertLocationPolicy': device.advertLocationPolicy,
      'telemetryMode': device.telemetryMode,
      'manualAddContacts': device.manualAddContacts,
      'repeat': device.repeat,
    };
    await _db.insert('meta', <String, Object?>{
      'key': 'device',
      'value': jsonEncode(json),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<RadioDevice?> loadDevice() async {
    final rows = await _db.query(
      'meta',
      where: 'key = ?',
      whereArgs: <Object?>['device'],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    final json =
        jsonDecode(rows.first['value']! as String) as Map<String, dynamic>;
    return RadioDevice(
      name: json['name'] as String,
      firmware: json['firmware'] as String,
      nodeName: json['nodeName'] as String,
      publicKeyHex: json['publicKeyHex'] as String,
      channelSlots: json['channelSlots'] as int,
      contactCap: json['contactCap'] as int,
      freqKhz: json['freqKhz'] as int,
      bwHz: json['bwHz'] as int,
      sf: json['sf'] as int,
      cr: json['cr'] as int,
      txPowerDbm: json['txPowerDbm'] as int,
      batteryMv: json['batteryMv'] as int,
      storageUsedKb: json['storageUsedKb'] as int,
      storageTotalKb: json['storageTotalKb'] as int,
      pathHashMode: json['pathHashMode'] as int,
      latE6: json['latE6'] as int? ?? 0,
      lonE6: json['lonE6'] as int? ?? 0,
      multiAcks: json['multiAcks'] as int? ?? 0,
      advertLocationPolicy: json['advertLocationPolicy'] as int? ?? 0,
      telemetryMode: json['telemetryMode'] as int? ?? 0,
      manualAddContacts: json['manualAddContacts'] as bool? ?? false,
      repeat: json['repeat'] as bool? ?? false,
    );
  }

  /// The last radio this phone connected to, so the app can try it at launch.
  Future<void> saveLastRadio({required String id, required String name}) async {
    await _db.insert('meta', <String, Object?>{
      'key': 'lastRadio',
      'value': jsonEncode(<String, String>{'id': id, 'name': name}),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<({String id, String name})?> loadLastRadio() async {
    final rows = await _db.query(
      'meta',
      where: 'key = ?',
      whereArgs: <Object?>['lastRadio'],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    final json =
        jsonDecode(rows.first['value']! as String) as Map<String, dynamic>;
    return (id: json['id'] as String, name: json['name'] as String);
  }

  // -------------------------------------------------------------- contacts

  Future<void> replaceContacts(List<ContactView> contacts) async {
    await _db.transaction((Transaction txn) async {
      await txn.delete('contacts');
      for (final c in contacts) {
        await txn.insert('contacts', <String, Object?>{
          'id': c.id,
          'name': c.name,
          'type': c.type.index,
          'publicKeyHex': c.publicKeyHex,
          'lastAdvert': c.lastAdvert?.millisecondsSinceEpoch,
          'pathDirect': c.pathDirect ? 1 : 0,
          'hops': c.hops,
          'latE6': c.latE6,
          'lonE6': c.lonE6,
          'favourite': c.favourite ? 1 : 0,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
    });
  }

  Future<List<ContactView>> loadContacts() async {
    final rows = await _db.query(
      'contacts',
      orderBy: 'name COLLATE NOCASE ASC',
    );
    return rows.map((Map<String, Object?> row) {
      final typeIndex = (row['type'] as int? ?? 0).clamp(
        0,
        ContactType.values.length - 1,
      );
      return ContactView(
        id: row['id']! as String,
        name: row['name']! as String,
        type: ContactType.values[typeIndex],
        publicKeyHex: row['publicKeyHex']! as String,
        lastAdvert: row['lastAdvert'] == null
            ? null
            : DateTime.fromMillisecondsSinceEpoch(row['lastAdvert']! as int),
        pathDirect: (row['pathDirect'] as int? ?? 1) == 1,
        hops: row['hops'] as int?,
        latE6: row['latE6'] as int?,
        lonE6: row['lonE6'] as int?,
        favourite: (row['favourite'] as int? ?? 0) == 1,
      );
    }).toList();
  }

  // -------------------------------------------------------------- channels

  Future<void> replaceChannels(List<ChatChannelView> channels) async {
    await _db.transaction((Transaction txn) async {
      await txn.delete('channels');
      for (final c in channels) {
        await txn.insert('channels', <String, Object?>{
          'id': c.id,
          'name': c.name,
          'hash': c.hash,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
    });
  }

  Future<List<ChatChannelView>> loadChannels() async {
    final rows = await _db.query('channels');
    return rows
        .map(
          (Map<String, Object?> row) => ChatChannelView(
            id: row['id']! as String,
            name: row['name']! as String,
            hash: row['hash']! as int,
          ),
        )
        .toList();
  }

  // -------------------------------------------------------------- messages

  static int statusToInt(MessageStatus? status) => switch (status) {
    null => 4,
    MessageStatus.queued => 0,
    MessageStatus.sent => 1,
    MessageStatus.acknowledged => 2,
    MessageStatus.failed => 3,
  };

  static MessageStatus? statusFromInt(int? value) => switch (value) {
    0 => MessageStatus.queued,
    1 => MessageStatus.sent,
    2 => MessageStatus.acknowledged,
    3 => MessageStatus.failed,
    _ => null,
  };

  /// Inserts [message] into [threadKey]. Returns false when the dedupe key
  /// already exists, so a re-drained queue is a no-op.
  Future<bool> insertMessage(
    String threadKey,
    ChatMessageView message, {
    int? ackTag,
  }) async {
    final seconds = message.time.millisecondsSinceEpoch ~/ 1000;
    final dedupe = message.isOutbound
        ? 'out|${message.id}'
        : '$threadKey|in|$seconds|${message.senderName ?? ''}|${message.text}';
    final id = await _db.insert('messages', <String, Object?>{
      'client_id': message.id,
      'thread_key': threadKey,
      'direction': message.isOutbound ? 1 : 0,
      'text': message.text,
      'sent_at': seconds,
      'received_at': DateTime.now().millisecondsSinceEpoch ~/ 1000,
      'status': statusToInt(message.status),
      'ack_tag': ackTag,
      'sender_name': message.senderName,
      'dedupe_key': dedupe,
    }, conflictAlgorithm: ConflictAlgorithm.ignore);
    return id != 0;
  }

  Future<void> updateMessageStatus(
    String clientId,
    MessageStatus? status,
  ) async {
    await _db.update(
      'messages',
      <String, Object?>{'status': statusToInt(status)},
      where: 'client_id = ?',
      whereArgs: <Object?>[clientId],
    );
  }

  Future<void> setAckTag(String clientId, int ackTag) async {
    await _db.update(
      'messages',
      <String, Object?>{'ack_tag': ackTag},
      where: 'client_id = ?',
      whereArgs: <Object?>[clientId],
    );
  }

  /// Marks the message carrying [ackTag] acknowledged. Returns true if one
  /// matched.
  Future<bool> acknowledgeByAck(int ackTag) async {
    final count = await _db.update(
      'messages',
      <String, Object?>{'status': 2},
      where: 'ack_tag = ?',
      whereArgs: <Object?>[ackTag],
    );
    return count > 0;
  }

  Future<Map<String, List<ChatMessageView>>> loadThreads() async {
    final rows = await _db.query('messages', orderBy: 'sent_at ASC, id ASC');
    final threads = <String, List<ChatMessageView>>{};
    for (final row in rows) {
      final view = ChatMessageView(
        id: row['client_id']! as String,
        text: row['text']! as String,
        isOutbound: (row['direction']! as int) == 1,
        time: DateTime.fromMillisecondsSinceEpoch(
          (row['sent_at']! as int) * 1000,
        ),
        status: statusFromInt(row['status'] as int?),
        senderName: row['sender_name'] as String?,
      );
      (threads[row['thread_key']! as String] ??= <ChatMessageView>[]).add(view);
    }
    return threads;
  }

  /// Substring search over message text. Android's system SQLite cannot be
  /// relied on to include FTS5 (verified on the owner's device: "no such
  /// module: fts5"), so search uses a plain LIKE instead — see ADR-0004.
  Future<List<String>> searchMessageIds(String query) async {
    final escaped = query
        .replaceAll(r'\', r'\\')
        .replaceAll('%', r'\%')
        .replaceAll('_', r'\_');
    final rows = await _db.rawQuery(
      "SELECT client_id FROM messages WHERE text LIKE ? ESCAPE '\\' "
      'ORDER BY sent_at DESC',
      <Object?>['%$escaped%'],
    );
    return rows
        .map((Map<String, Object?> r) => r['client_id']! as String)
        .toList();
  }
}
