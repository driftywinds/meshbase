import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'app_model.dart';
import 'chat_message.dart';
import 'chat_text_size.dart';
import 'map_state.dart';
import 'message_time.dart';
import 'toolbar_config.dart';

/// SQLite store for radio state and message history, implementing the schema in
/// `docs/message-store.md`. The radio keeps almost nothing (a 16-slot RAM
/// queue), so this is the system of record once messages are drained.
class AppStore {
  AppStore(this._db, {this.recoveryBackupPath, this.databasePath});

  final Database _db;

  /// The on-disk database path, when opened by [open]. Null for an in-memory
  /// test database.
  final String? databasePath;

  /// Where the unreadable database was moved when [open] had to start fresh.
  /// Null when the existing file opened normally.
  final String? recoveryBackupPath;

  /// Opens the on-device database, creating the v1 schema on first run.
  static Future<AppStore> open() async {
    final path = p.join(await getDatabasesPath(), 'meshbase.db');
    try {
      return AppStore(await _openAt(path), databasePath: path);
    } on DatabaseException {
      // Never delete history because of an open error: a locked file, a full
      // disk, a corrupt header and a downgrade all arrive here. Keep the
      // unreadable file beside the new one so the user can recover it.
      final backup = '$path.bak-${DateTime.now().millisecondsSinceEpoch}';
      try {
        await File(path).rename(backup);
      } on FileSystemException {
        await deleteDatabase(path);
      }
      return AppStore(
        await _openAt(path),
        recoveryBackupPath: backup,
        databasePath: path,
      );
    }
  }

  static const int schemaVersion = 6;

  static Future<Database> _openAt(String path) => openDatabase(
    path,
    version: schemaVersion,
    onCreate: (Database db, int version) => createSchema(db),
    onUpgrade: migrate,
    onOpen: (Database db) async {
      // Rewrite old rows stamped by a radio or peer whose clock was at the
      // 1970 default. received_at is this phone's receipt time and is the
      // best available truth.
      final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      final max = now + 86400;
      await db.rawUpdate(
        'UPDATE messages SET sent_at = received_at '
        'WHERE (sent_at < ? OR sent_at > ?) '
        'AND received_at >= ? AND received_at <= ?',
        <Object?>[minPlausibleUnixSeconds, max, minPlausibleUnixSeconds, max],
      );
    },
    onDowngrade: (Database db, int oldVersion, int newVersion) async {
      // Sideloading an older APK over a newer database used to delete all
      // history. Leave the schema and its rows in place.
    },
  );

  /// Upgrades an existing database in place. v1's FTS5 table is dropped
  /// (ADR-0004); v3 adds the contact flags/path/lastmod columns and the
  /// message text-type/sender-prefix columns; v4 adds the attempt byte.
  static Future<void> migrate(
    DatabaseExecutor db,
    int oldVersion,
    int newVersion,
  ) async {
    if (oldVersion < 2) {
      // v1 created an FTS5 table, which not every Android SQLite has.
      await db.execute('DROP TRIGGER IF EXISTS messages_ai');
      await db.execute('DROP TRIGGER IF EXISTS messages_ad');
      await db.execute('DROP TRIGGER IF EXISTS messages_au');
      await db.execute('DROP TABLE IF EXISTS messages_fts');
    }
    if (oldVersion < 3) {
      await db.execute(
        'ALTER TABLE contacts ADD COLUMN flags INTEGER NOT NULL DEFAULT 0',
      );
      await db.execute(
        'ALTER TABLE contacts ADD COLUMN outPathLen INTEGER NOT NULL '
        'DEFAULT 255',
      );
      await db.execute(
        "ALTER TABLE contacts ADD COLUMN outPathHex TEXT NOT NULL DEFAULT ''",
      );
      await db.execute(
        'ALTER TABLE contacts ADD COLUMN lastmod INTEGER NOT NULL DEFAULT 0',
      );
      await db.execute(
        'UPDATE contacts SET flags = (flags | 1) WHERE favourite = 1',
      );
      await db.execute(
        'ALTER TABLE messages ADD COLUMN txt_type INTEGER NOT NULL DEFAULT 0',
      );
      await db.execute('ALTER TABLE messages ADD COLUMN sender_prefix TEXT');
    }
    if (oldVersion < 4) {
      // v4 stores the firmware attempt byte so a failed direct message can be
      // retried with a new attempt and a new ACK hash.
      await db.execute(
        'ALTER TABLE messages ADD COLUMN attempt INTEGER NOT NULL DEFAULT 0',
      );
    }
    if (oldVersion < 5) {
      // v5 keeps an app-only local name for each contact; the firmware's own
      // name remains in `name` and is refreshed by adverts.
      await db.execute(
        "ALTER TABLE contacts ADD COLUMN localName TEXT NOT NULL DEFAULT ''",
      );
    }
    if (oldVersion < 6) {
      // v6 remembers the name last heard in an advert separately from the
      // radio contact-table name, which the app can now edit again.
      await db.execute(
        "ALTER TABLE contacts ADD COLUMN advertName TEXT NOT NULL DEFAULT ''",
      );
      await db.execute(
        "UPDATE contacts SET advertName = name WHERE advertName = ''",
      );
    }
  }

  /// Creates the current schema. Shared with tests that open an in-memory
  /// database.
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
        flags INTEGER NOT NULL DEFAULT 0,
        outPathLen INTEGER NOT NULL DEFAULT 255,
        outPathHex TEXT NOT NULL DEFAULT '',
        lastmod INTEGER NOT NULL DEFAULT 0,
        latE6 INTEGER,
        lonE6 INTEGER,
        localName TEXT NOT NULL DEFAULT '',
        advertName TEXT NOT NULL DEFAULT ''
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
        txt_type INTEGER NOT NULL DEFAULT 0,
        sender_prefix TEXT,
        attempt INTEGER NOT NULL DEFAULT 0,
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

  /// Copies the current radio's database beside the live one and clears the
  /// radio-owned tables so a different radio can never inherit its messages,
  /// contacts or channels. Returns the archive path, if there was a file.
  Future<String?> archiveRadioData(String radioPublicKeyHex) async {
    String? archive;
    final source = databasePath;
    if (source != null) {
      final clean = radioPublicKeyHex.replaceAll(RegExp('[^0-9a-fA-F]'), '');
      final prefix = clean.isEmpty
          ? 'unknown'
          : clean.substring(0, min(12, clean.length));
      archive =
          '${p.dirname(source)}${p.separator}meshbase-radio-$prefix-'
          '${DateTime.now().millisecondsSinceEpoch}.db';
      try {
        await _db.execute('VACUUM INTO ?', <Object?>[archive]);
      } on Object {
        // Older SQLite has no VACUUM INTO. A checked-in WAL plus a file copy
        // is the fallback; the source is not modified.
        await _db.rawQuery('PRAGMA wal_checkpoint(FULL)');
        await File(source).copy(archive);
      }
    }
    await _db.transaction((Transaction txn) async {
      await txn.delete('messages');
      await txn.delete('contacts');
      await txn.delete('channels');
      await txn.delete('thread_state');
    });
    return archive;
  }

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
      'maxTxPowerDbm': device.maxTxPowerDbm,
      'firmwareVersion': device.firmwareVersion,
    };
    await _db.insert('meta', <String, Object?>{
      'key': 'device',
      'value': jsonEncode(json),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  /// Highest contact lastmod, for an incremental GET_CONTACTS since query.
  Future<int> highestContactLastmod() async {
    final rows = await _db.rawQuery(
      'SELECT MAX(lastmod) AS lastmod FROM contacts',
    );
    return (rows.single['lastmod'] as int?) ?? 0;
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
      maxTxPowerDbm: json['maxTxPowerDbm'] as int? ?? 0,
      firmwareVersion: json['firmwareVersion'] as int? ?? 0,
    );
  }

  /// The last radio this phone connected to, so the app can try it at launch.
  /// The last Settings tab the user opened: 0 MeshCore, 1 App.
  Future<void> saveSettingsTab(int index) async {
    await _db.insert('meta', <String, Object?>{
      'key': 'settingsTab',
      'value': '$index',
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<int?> loadSettingsTab() async {
    final rows = await _db.query(
      'meta',
      columns: <String>['value'],
      where: 'key = ?',
      whereArgs: <Object?>['settingsTab'],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    final index = int.tryParse(rows.single['value']! as String);
    return index == 0 || index == 1 ? index : null;
  }

  Future<void> saveLastRadio({required String id, required String name}) async {
    await _db.insert('meta', <String, Object?>{
      'key': 'lastRadio',
      'value': jsonEncode(<String, String>{'id': id, 'name': name}),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> saveHidePreviews(bool hide) async {
    await _db.insert('meta', <String, Object?>{
      'key': 'hidePreviews',
      'value': hide ? '1' : '0',
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<bool> loadHidePreviews() async {
    final rows = await _db.query(
      'meta',
      columns: <String>['value'],
      where: 'key = ?',
      whereArgs: <Object?>['hidePreviews'],
      limit: 1,
    );
    if (rows.isEmpty) return false;
    return rows.single['value'] == '1';
  }

  Future<void> saveChatTextSize(ChatTextSize size) async {
    await _db.insert('meta', <String, Object?>{
      'key': 'chatTextSize',
      'value': size.storageKey,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  /// Missing or unrecognised stored values fall back to Default.
  Future<ChatTextSize> loadChatTextSize() async {
    final rows = await _db.query(
      'meta',
      columns: <String>['value'],
      where: 'key = ?',
      whereArgs: <Object?>['chatTextSize'],
      limit: 1,
    );
    if (rows.isEmpty) return ChatTextSize.defaultSize;
    return ChatTextSize.fromStorage(rows.single['value']);
  }

  /// Main-tab toolbar selection and order. Missing, malformed or unknown
  /// stored values fall back to the defaults.
  Future<ToolbarConfig> loadToolbarConfig() async {
    final rows = await _db.query(
      'meta',
      columns: <String>['value'],
      where: 'key = ?',
      whereArgs: <Object?>['toolbarConfig'],
      limit: 1,
    );
    if (rows.isEmpty) return ToolbarConfig.defaults;
    try {
      return ToolbarConfig.fromStorage(
        jsonDecode(rows.single['value']! as String),
      );
    } on Object {
      return ToolbarConfig.defaults;
    }
  }

  Future<void> saveToolbarConfig(ToolbarConfig config) async {
    await _db.insert('meta', <String, Object?>{
      'key': 'toolbarConfig',
      'value': jsonEncode(config.toJson()),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  /// Camera and contact filters for the Map tab; corrupt/unknown versions
  /// return null so the map starts from its normal defaults.
  Future<SavedMapState?> loadMapState() async {
    final rows = await _db.query(
      'meta',
      columns: <String>['value'],
      where: 'key = ?',
      whereArgs: <Object?>['mapState'],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    try {
      return SavedMapState.tryParse(
        jsonDecode(rows.single['value']! as String),
      );
    } on Object {
      return null;
    }
  }

  Future<void> saveMapState(SavedMapState state) async {
    await _db.insert('meta', <String, Object?>{
      'key': 'mapState',
      'value': jsonEncode(state.toJson()),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> saveContactsSort(String value) async {
    await _db.insert('meta', <String, Object?>{
      'key': 'contactsSort',
      'value': value,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<String?> loadContactsSort() async {
    final rows = await _db.query(
      'meta',
      columns: <String>['value'],
      where: 'key = ?',
      whereArgs: <Object?>['contactsSort'],
      limit: 1,
    );
    return rows.isEmpty ? null : rows.single['value'] as String?;
  }

  Future<Set<String>> loadMutedThreads() async {
    final rows = await _db.query(
      'meta',
      columns: <String>['value'],
      where: 'key = ?',
      whereArgs: <Object?>['mutedThreads'],
      limit: 1,
    );
    if (rows.isEmpty) return <String>{};
    final decoded = jsonDecode(rows.single['value']! as String);
    if (decoded is! List) return <String>{};
    return decoded.whereType<String>().toSet();
  }

  Future<void> saveMutedThreads(Set<String> threadKeys) async {
    await _db.insert('meta', <String, Object?>{
      'key': 'mutedThreads',
      'value': jsonEncode(threadKeys.toList()..sort()),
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
          'flags': c.flags,
          'outPathLen': c.outPathLen,
          'outPathHex': c.outPathHex,
          'lastmod': c.lastmod,
          'latE6': c.latE6,
          'lonE6': c.lonE6,
          'localName': c.localName,
          'advertName': c.advertName,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
    });
  }

  Future<void> upsertContact(ContactView contact) async {
    await _db.insert('contacts', <String, Object?>{
      'id': contact.id,
      'name': contact.name,
      'type': contact.type.index,
      'publicKeyHex': contact.publicKeyHex,
      'lastAdvert': contact.lastAdvert?.millisecondsSinceEpoch,
      'flags': contact.flags,
      'outPathLen': contact.outPathLen,
      'outPathHex': contact.outPathHex,
      'lastmod': contact.lastmod,
      'latE6': contact.latE6,
      'lonE6': contact.lonE6,
      'localName': contact.localName,
      'advertName': contact.advertName,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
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
        flags: row['flags'] as int? ?? 0,
        outPathLen: row['outPathLen'] as int? ?? 0xFF,
        outPathHex: row['outPathHex'] as String? ?? '',
        lastmod: row['lastmod'] as int? ?? 0,
        latE6: row['latE6'] as int?,
        lonE6: row['lonE6'] as int?,
        localName: row['localName'] as String? ?? '',
        advertName: row['advertName'] as String? ?? '',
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
        : 'in|$threadKey|${message.id}';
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
      'txt_type': message.txtType,
      'sender_prefix': message.senderPrefix,
      'attempt': message.attempt,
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

  Future<void> setMessageAttempt(String clientId, int attempt) async {
    await _db.update(
      'messages',
      <String, Object?>{'attempt': attempt},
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

  ChatMessageView _messageFromRow(Map<String, Object?> row) => ChatMessageView(
    id: row['client_id']! as String,
    text: row['text']! as String,
    isOutbound: (row['direction']! as int) == 1,
    time: storedMessageTime(row['sent_at']! as int, row['received_at']! as int),
    status: statusFromInt(row['status'] as int?),
    senderName: row['sender_name'] as String?,
    txtType: row['txt_type'] as int? ?? 0,
    senderPrefix: row['sender_prefix'] as String?,
    attempt: row['attempt'] as int? ?? 0,
  );

  /// Loads at most [perThreadLimit] newest messages for each thread. Older
  /// history stays in SQLite until the thread asks for it with
  /// [loadOlderMessages], so startup does not grow with the whole archive.
  Future<Map<String, List<ChatMessageView>>> loadThreads({
    int perThreadLimit = 200,
  }) async {
    final keyRows = await _db.query(
      'messages',
      columns: <String>['thread_key'],
      distinct: true,
      orderBy: 'thread_key ASC',
    );
    final threads = <String, List<ChatMessageView>>{};
    for (final keyRow in keyRows) {
      final key = keyRow['thread_key']! as String;
      final rows = await _db.query(
        'messages',
        where: 'thread_key = ?',
        whereArgs: <Object?>[key],
        orderBy: 'sent_at DESC, id DESC',
        limit: perThreadLimit,
      );
      if (rows.isEmpty) continue;
      threads[key] = rows.reversed.map(_messageFromRow).toList();
    }
    return threads;
  }

  /// Messages older than [beforeClientId] in [threadKey], oldest first.
  Future<List<ChatMessageView>> loadOlderMessages(
    String threadKey,
    String beforeClientId, {
    int limit = 200,
  }) async {
    final anchorRows = await _db.query(
      'messages',
      columns: <String>['sent_at', 'id'],
      where: 'thread_key = ? AND client_id = ?',
      whereArgs: <Object?>[threadKey, beforeClientId],
      limit: 1,
    );
    if (anchorRows.isEmpty) return const <ChatMessageView>[];
    final anchor = anchorRows.single;
    final rows = await _db.query(
      'messages',
      where: 'thread_key = ? AND (sent_at < ? OR (sent_at = ? AND id < ?))',
      whereArgs: <Object?>[
        threadKey,
        anchor['sent_at'],
        anchor['sent_at'],
        anchor['id'],
      ],
      orderBy: 'sent_at DESC, id DESC',
      limit: limit,
    );
    return rows.reversed.map(_messageFromRow).toList();
  }

  /// Marks everything currently in [threadKey] as read by remembering the
  /// newest row id. Unread state therefore survives a restart.
  Future<void> markThreadRead(String threadKey) async {
    await _db.rawInsert(
      '''
      INSERT INTO thread_state (thread_key, last_read_id)
      VALUES (?, COALESCE((SELECT MAX(id) FROM messages WHERE thread_key = ?), 0))
      ON CONFLICT(thread_key) DO UPDATE SET
        last_read_id = COALESCE(
          (SELECT MAX(id) FROM messages WHERE thread_key = ?), 0
        )
      ''',
      <Object?>[threadKey, threadKey, threadKey],
    );
  }

  /// Inbound messages newer than the thread's persisted read mark, per thread.
  Future<Map<String, int>> loadUnreadCounts() async {
    final rows = await _db.rawQuery('''
      SELECT m.thread_key AS thread_key, COUNT(*) AS unread
      FROM messages m
      LEFT JOIN thread_state s ON s.thread_key = m.thread_key
      WHERE m.direction = 0 AND m.id > COALESCE(s.last_read_id, 0)
      GROUP BY m.thread_key
    ''');
    return <String, int>{
      for (final row in rows)
        row['thread_key']! as String: row['unread']! as int,
    };
  }

  /// Deletes every stored message of one thread (the user's clear action).
  Future<void> clearThread(String threadKey) async {
    await _db.transaction((Transaction txn) async {
      await txn.delete(
        'messages',
        where: 'thread_key = ?',
        whereArgs: <Object?>[threadKey],
      );
      await txn.delete(
        'thread_state',
        where: 'thread_key = ?',
        whereArgs: <Object?>[threadKey],
      );
    });
  }

  /// Removes a stale persisted read mark after a history clear raced a
  /// mark-read write. Does not touch messages.
  Future<void> clearThreadReadState(String threadKey) async {
    await _db.delete(
      'thread_state',
      where: 'thread_key = ?',
      whereArgs: <Object?>[threadKey],
    );
  }

  /// Deletes all local messages and persisted read marks in one transaction.
  /// Contacts, channels, settings and other meta remain untouched.
  Future<void> clearAllHistory() async {
    await _db.transaction((Transaction txn) async {
      await txn.delete('messages');
      await txn.delete('thread_state');
    });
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
      'ORDER BY sent_at DESC LIMIT 200',
      <Object?>['%$escaped%'],
    );
    return rows
        .map((Map<String, Object?> r) => r['client_id']! as String)
        .toList();
  }

  /// Search hits with their conversation, newest first. Uses the escaped
  /// `searchMessageIds` query and keeps at most 200 rows.
  Future<List<({String threadKey, ChatMessageView message})>> searchMessages(
    String query,
  ) async {
    final ids = await searchMessageIds(query);
    if (ids.isEmpty)
      return const <({String threadKey, ChatMessageView message})>[];
    final placeholders = List<String>.filled(ids.length, '?').join(',');
    final rows = await _db.query(
      'messages',
      where: 'client_id IN ($placeholders)',
      whereArgs: ids,
      orderBy: 'sent_at DESC, id DESC',
    );
    return rows
        .map(
          (Map<String, Object?> row) => (
            threadKey: row['thread_key']! as String,
            message: _messageFromRow(row),
          ),
        )
        .toList();
  }
}
