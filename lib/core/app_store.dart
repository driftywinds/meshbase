import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:meshcore_protocol/meshcore_protocol.dart'
    show CayenneLppEntry, parseCayenneLpp;

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'app_model.dart';
import 'backup_store.dart';
import 'chat_library.dart';
import 'chat_message.dart';
import 'chat_text_size.dart';
import 'contact_directory.dart';
import 'delivery_status_display.dart';
import 'heard_node.dart';
import 'map_state.dart';
import 'mesh_insights.dart';
import 'message_filters.dart';
import 'message_time.dart';
import 'node_watchlist.dart';
import 'onboarding.dart';
import 'strings.dart';
import 'telemetry_monitor.dart';
import 'theme_preference.dart';
import 'toolbar_config.dart';
import 'tuning_profile.dart';

typedef HiddenMessage = ({
  String thread,
  String reason,
  ChatMessageView message,
});
typedef TelemetrySample = ({DateTime time, List<CayenneLppEntry> entries});

/// SQLite store for radio state and message history, implementing the schema in
/// `docs/message-store.md`. The radio keeps almost nothing (a 16-slot RAM
/// queue), so this is the system of record once messages are drained.
class AppStore {
  AppStore(this._db, {this.recoveryBackupPath, this.databasePath});

  late final backups = BackupStore(_db);
  final Database _db;
  late final directory = ContactDirectory(_db);
  late final profiles = RadioProfiles(_db);
  late final library = ChatLibrary(_db);
  late final monitor = TelemetryMonitor(_db);
  late final watchlist = NodeWatchlist(_db);
  MessageFilters? _filters;
  Future<MessageFilters> loadFilters() async {
    if (_filters case final rules?) return rules;
    final rows = await _db.query('meta', where: "key = 'messageFilters'");
    return _filters ??= rows.isEmpty
        ? MessageFilters()
        : MessageFilters.decode(rows.single['value'] as String);
  }

  Future<void> saveFilters(MessageFilters rules) async {
    await _db.insert('meta', {
      'key': 'messageFilters',
      'value': rules.encode(),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    _filters = rules;
  }

  /// Filter at receipt so previews, unread counts and alerts cannot expose hidden text.
  String? filterReason(
    String thread,
    ChatMessageView message,
    DateTime receipt,
  ) => _filters?.reason(thread, message, receivedAt: receipt);
  static const hiddenLimit = 200;
  Future<void> hideInbound(
    String thread,
    ChatMessageView m,
    String reason,
    DateTime receipt,
  ) => _db.transaction((txn) async {
    await txn.insert('meta', {
      'key': 'hidden:$thread:${m.id}',
      'value': jsonEncode({
        'thread_key': thread,
        'reason': reason,
        'client_id': m.id,
        'text': m.text,
        'direction': 0,
        'received_at': receipt.millisecondsSinceEpoch ~/ 1000,
        'sent_at': m.time.millisecondsSinceEpoch ~/ 1000,
        'wire_timestamp': m.wireTimestamp,
        'sender_name': m.senderName,
        'sender_prefix': m.senderPrefix,
        'txt_type': m.txtType,
        'snr': m.snr,
        'path_length': m.pathLength,
      }),
    });
    await txn.rawDelete(
      "DELETE FROM meta WHERE rowid IN (SELECT rowid FROM meta WHERE key GLOB 'hidden:*' ORDER BY rowid DESC LIMIT -1 OFFSET ?)",
      [hiddenLimit],
    );
  });

  Future<List<HiddenMessage>> hiddenMessages() async {
    final rows = await _db.query(
      'meta',
      where: "key GLOB 'hidden:*'",
      orderBy: 'rowid DESC',
    );
    return rows.map((row) {
      final data = jsonDecode(row['value'] as String) as Map<String, dynamic>;
      return (
        thread: data['thread_key'] as String,
        reason: data['reason'] as String,
        message: _messageFromRow(data),
      );
    }).toList();
  }

  Future<bool> resolveHidden(HiddenMessage item, {required bool restore}) =>
      _db.transaction((txn) async {
        final count = await txn.delete(
          'meta',
          where: 'key = ?',
          whereArgs: ['hidden:${item.thread}:${item.message.id}'],
        );
        if (count == 0) return false;
        if (restore)
          return _insertMessage(
            txn,
            item.thread,
            item.message,
            receivedAt: item.message.receivedAt,
          );
        return true;
      });

  /// The on-disk database path, when opened by [open]. Null for an in-memory
  /// test database.
  final String? databasePath;

  /// Test seam for the directory that holds the live database and the archive
  /// and recovery-backup files written beside it. Null uses sqflite's
  /// [getDatabasesPath], the directory [open] and [archiveRadioData] write to.
  static String? databaseDirectoryOverride;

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

  static const int schemaVersion = 10;

  static Future<Database> _openAt(String path) => openDatabase(
    path,
    version: schemaVersion,
    onCreate: (Database db, int version) => createSchema(db),
    onUpgrade: migrate,
    onOpen: (Database db) async {
      // Process death after handoff must never replay an uncertain submission.
      await db.update(
        'messages',
        {'status': statusToInt(MessageStatus.unconfirmed)},
        where: "direction = 1 AND (status = ? OR (status = ? AND thread_key LIKE 'contact:%' AND ack_tag IS NOT NULL))",
        whereArgs: [
          statusToInt(MessageStatus.sending),
          statusToInt(MessageStatus.sent),
        ],
      );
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
  /// message text-type/sender-prefix columns; v4 adds the attempt byte;
  /// v7 adds the radio-scoped heard-device table and seeds it from contacts;
  /// v8 adds nullable truthful RF and delivery metadata per message.
  static Future<void> migrate(
    DatabaseExecutor db,
    int oldVersion,
    int newVersion, {
    int? nowSeconds,
  }) async {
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
    if (oldVersion < 7) {
      // v7 keeps every accepted advert observation per radio + full pubkey.
      // Contacts the radio retained (nonzero advert timestamp) are the only
      // seed: they are radio-retained, never claimed as app-observed.
      await _createHeardNodesTable(db);
      await _seedHeardFromLegacyContacts(
        db,
        nowSeconds ?? DateTime.now().millisecondsSinceEpoch ~/ 1000,
      );
    }
    if (oldVersion < 8) {
      // v8 keeps the radio-reported metadata nullable. Existing rows stay
      // null, which the UI shows as "Not reported" rather than inventing a
      // zero SNR, hop count or RTT.
      await db.execute('ALTER TABLE messages ADD COLUMN snr REAL');
      await db.execute('ALTER TABLE messages ADD COLUMN path_length INTEGER');
      await db.execute('ALTER TABLE messages ADD COLUMN ack_trip_ms INTEGER');
    }
    if (oldVersion < 9 && newVersion >= 9) await _createTelemetry(db);
    if (oldVersion < 10 && newVersion >= 10)
      await db.execute(
        "ALTER TABLE messages ADD COLUMN wire_timestamp INTEGER",
      );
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
        snr REAL,
        path_length INTEGER,
        ack_trip_ms INTEGER,
        wire_timestamp INTEGER,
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
    await _createHeardNodesTable(db);
    await _createTelemetry(db);
  }

  static Future<void> _createTelemetry(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS telemetry (
        id INTEGER PRIMARY KEY,
        radio TEXT NOT NULL,
        node TEXT NOT NULL,
        received_ms INTEGER NOT NULL,
        payload BLOB NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS telemetry_node ON telemetry (radio, node, id DESC)',
    );
  }

  /// Local retention policy. Receipt order remains stable across clock changes.
  static const telemetryLimit = 250;

  static const telemetryLimits = [25, 100, telemetryLimit];
  static String _retentionKey(String radio, String node) =>
      'telemetryLimit:$radio:$node';
  Future<int> telemetryRetention(String radio, String node) =>
      _retention(_db, radio, node);
  Future<int> _retention(DatabaseExecutor db, String radio, String node) async {
    final rows = await db.query(
      'meta',
      where: 'key=?',
      whereArgs: [_retentionKey(radio, node)],
    );
    final value = int.tryParse(rows.firstOrNull?['value']?.toString() ?? '');
    return value != null && telemetryLimits.contains(value)
        ? value
        : telemetryLimit;
  }

  Future<void> setTelemetryRetention(
    String radio,
    String node,
    int limit,
  ) async {
    if (!telemetryLimits.contains(limit)) throw ArgumentError.value(limit);
    await _db.transaction((txn) async {
      await txn.insert('meta', {
        'key': _retentionKey(radio, node),
        'value': '$limit',
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      await _trimTelemetry(txn, radio, node, limit);
    });
  }

  Future<void> _trimTelemetry(
    DatabaseExecutor txn,
    String radio,
    String node,
    int limit,
  ) async {
    await txn.rawDelete(
      'DELETE FROM telemetry WHERE radio=? AND node=? AND id <= '
      '(SELECT id FROM telemetry WHERE radio=? AND node=? ORDER BY id DESC LIMIT 1 OFFSET ?)',
      [radio, node, radio, node, limit],
    );
  }

  Future<void> recordTelemetry(
    String radio,
    String node,
    int receivedMs,
    Uint8List payload,
  ) async {
    final List<CayenneLppEntry> readings;
    try {
      readings = parseCayenneLpp(payload);
      if (readings.isEmpty) return;
    } on FormatException {
      // The live result sheet can still show the raw bytes.
      return;
    }
    await _db.transaction((txn) async {
      await txn.insert('telemetry', {
        'radio': radio,
        'node': node,
        'received_ms': receivedMs,
        'payload': payload,
      });
      await _trimTelemetry(
        txn,
        radio,
        node,
        await _retention(txn, radio, node),
      );
    });
    try {
      await monitor.receive(radio, node, receivedMs, readings);
    } on Object {
      // Notification failures must never invalidate a saved reading.
    }
  }

  /// Only the selected peer's history is loaded after the picker closes.
  Future<Map<String, String>> telemetryPeers(String radio, String node) async {
    final rows = await _db.rawQuery(
      "SELECT DISTINCT t.node, COALESCE(NULLIF(c.localName,''),c.name,'') AS name "
      "FROM telemetry t LEFT JOIN contacts c ON LOWER(c.publicKeyHex)=t.node "
      "WHERE t.radio=? AND t.node<>? ORDER BY name COLLATE NOCASE,t.node",
      [radio, node],
    );
    final peers = <String, String>{};
    for (final row in rows) {
      final id = row['node'] as String;
      final title = id == radio
          ? strings.telemetryThisRadio
          : row['name'] as String;
      final suffix = id.substring(0, min(12, id.length));
      peers[id] = title.isEmpty ? suffix : '$title · $suffix';
    }
    return peers;
  }

  Future<List<TelemetrySample>> loadTelemetry(String radio, String node) async {
    final rows = await _db.query(
      'telemetry',
      where: 'radio=? AND node=?',
      whereArgs: [radio, node],
      orderBy: 'id DESC',
      limit: telemetryLimit,
    );
    return [
      for (final row in rows)
        (
          time: DateTime.fromMillisecondsSinceEpoch(row['received_ms']! as int),
          entries: parseCayenneLpp(row['payload']! as Uint8List),
        ),
    ];
  }

  Future<void> clearTelemetry(String radio, String node) async {
    await _db.transaction((txn) async {
      await txn.delete(
        'telemetry',
        where: 'radio=? AND node=?',
        whereArgs: [radio, node],
      );
      await txn.delete(
        'meta',
        where: 'key=?',
        whereArgs: ['sensorRule:$radio:$node'],
      );
    });
  }

  static const String _heardTable = 'heard_nodes';

  static Future<void> _createHeardNodesTable(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE $_heardTable (
        radioPublicKeyHex TEXT NOT NULL,
        publicKeyHex TEXT NOT NULL,
        name TEXT NOT NULL DEFAULT '',
        type INTEGER NOT NULL DEFAULT 0,
        advertTimestamp INTEGER NOT NULL DEFAULT 0,
        lastmod INTEGER NOT NULL DEFAULT 0,
        latE6 INTEGER,
        lonE6 INTEGER,
        outPathLen INTEGER NOT NULL DEFAULT 255,
        outPathHex TEXT NOT NULL DEFAULT '',
        inPathHex TEXT,
        radioRetained INTEGER NOT NULL DEFAULT 0,
        appObserved INTEGER NOT NULL DEFAULT 0,
        saved INTEGER NOT NULL DEFAULT 0,
        firstObservedAt INTEGER NOT NULL DEFAULT 0,
        lastObservedAt INTEGER NOT NULL DEFAULT 0,
        PRIMARY KEY (radioPublicKeyHex, publicKeyHex)
      )
    ''');
    await db.execute(
      'CREATE INDEX heard_nodes_radio_time '
      'ON $_heardTable (radioPublicKeyHex, lastObservedAt DESC)',
    );
  }

  /// v7 seed from the contact table that v6 kept. Only contacts with a
  /// nonzero advert timestamp and a full 32-byte key qualify; contacts added
  /// by hand (no advert) are not heard devices. A missing or unreadable device
  /// summary leaves the new table empty: without the radio's full identity
  /// there is no truthful radio scope to seed under. The next successful
  /// connect seeds from the live contact table instead.
  static Future<void> _seedHeardFromLegacyContacts(
    DatabaseExecutor db,
    int nowSeconds,
  ) async {
    String? radioId;
    try {
      final rows = await db.query(
        'meta',
        columns: <String>['value'],
        where: 'key = ?',
        whereArgs: <Object?>['device'],
        limit: 1,
      );
      if (rows.isEmpty) return;
      final decoded = jsonDecode(rows.single['value']! as String);
      if (decoded is Map) {
        final key = decoded['publicKeyHex'];
        if (key is String && _isFullKeyHex(key.toLowerCase())) {
          radioId = key.toLowerCase();
        }
      }
    } on Object {
      return;
    }
    if (radioId == null) return;
    await db.rawInsert(
      '''
      INSERT OR IGNORE INTO $_heardTable (
        radioPublicKeyHex, publicKeyHex, name, type, advertTimestamp, lastmod,
        latE6, lonE6, outPathLen, outPathHex, inPathHex, radioRetained,
        appObserved, saved, firstObservedAt, lastObservedAt
      )
      SELECT ?, lower(publicKeyHex),
             CASE WHEN trim(advertName) <> '' THEN advertName
                  WHEN name = substr(publicKeyHex, 1, 12) THEN ''
                  ELSE name END,
             type, lastAdvert / 1000, lastmod,
             latE6, lonE6, outPathLen, lower(outPathHex), NULL, 1, 0, 1, ?, ?
      FROM contacts
      WHERE length(publicKeyHex) = 64
        AND lastAdvert IS NOT NULL AND lastAdvert > 0
    ''',
      <Object?>[radioId, nowSeconds, nowSeconds],
    );
  }

  static bool _isFullKeyHex(String value) =>
      RegExp(r'^[0-9a-f]{64}$').hasMatch(value);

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
      await txn.delete('meta', where: "key GLOB 'hidden:*'");
      await txn.delete('contacts');
      await txn.delete('meta', where: "key = 'messageFilters'");
      await txn.delete('channels');
      await txn.delete('meta', where: "key GLOB 'channelRetention/*'");
      await txn.delete('thread_state');
      await ChatLibrary.deleteRows(txn);
      // Heard rows belong to the radio that heard them; the archive above
      // already holds them. A different radio must never inherit them.
      await txn.delete(_heardTable);
      await NodeWatchlist.clearReceipts(txn);
      await txn.delete('telemetry');
      await txn.delete('meta', where: "key LIKE 'sensorRule:%'");
      await txn.delete('meta', where: "key LIKE 'telemetryLimit:%'");
    });
    library.forget();
    _filters = null;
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
  /// Claim a completed period once, even after a restart. Query only counts,
  /// grouped by thread so the caller can suppress muted conversations.
  Future<(int, int)?> claimDigest(
    String id,
    DateTime start,
    DateTime end,
    bool Function(String) muted,
  ) => _db.transaction((txn) async {
    final key = 'digest:$id';
    final stamp = end.toIso8601String().split('T').first;
    final rows = await txn.query(
      'meta',
      columns: ['value'],
      where: 'key = ?',
      whereArgs: [key],
    );
    if (rows.isNotEmpty &&
        (rows.first['value'] as String).compareTo(stamp) >= 0)
      return null;
    final a = start.millisecondsSinceEpoch ~/ 1000;
    final b = end.millisecondsSinceEpoch ~/ 1000;
    final totals = await txn.rawQuery(
      """
SELECT thread_key,direction,COUNT(*) AS total FROM messages
WHERE (thread_key LIKE 'contact:%' OR thread_key LIKE 'channel:%')
AND ((direction=0 AND received_at>=? AND received_at<?)
OR (direction=1 AND thread_key LIKE 'contact:%' AND status=? AND sent_at>=? AND sent_at<?))
GROUP BY thread_key,direction
""",
      [a, b, statusToInt(MessageStatus.acknowledged), a, b],
    );
    int incoming = 0, acks = 0;
    for (final row in totals) {
      if (muted(row['thread_key'] as String)) continue;
      if (row['direction'] == 0) {
        incoming += row['total'] as int;
      } else {
        acks += row['total'] as int;
      }
    }
    await txn.insert('meta', {
      'key': key,
      'value': stamp,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    return (incoming, acks);
  });

  Future<String?> loadAlertRules() async {
    final rows = await _db.query(
      'meta',
      columns: ['value'],
      where: 'key = ?',
      whereArgs: ['alertRules'],
    );
    return rows.isEmpty ? null : rows.single['value'] as String;
  }

  Future<void> saveAlertRules(String value) async {
    await _db.insert('meta', {
      'key': 'alertRules',
      'value': value,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<String?> loadOutboxPlan() async {
    final rows = await _db.query(
      'meta',
      columns: ['value'],
      where: 'key = ?',
      whereArgs: ['outbox'],
    );
    return rows.isEmpty ? null : rows.single['value'] as String;
  }

  Future<void> saveOutboxPlan(String value) async {
    await _db.insert('meta', {
      'key': 'outbox',
      'value': value,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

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

  Future<void> forgetLastRadio() async {
    await _db.delete('meta', where: 'key = ?', whereArgs: ['lastRadio']);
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

  /// The app theme mode (ADR-0007). Missing or unrecognised values fall back
  /// to [AppThemeMode.dark], the default appearance.
  Future<void> saveThemeMode(AppThemeMode mode) async {
    await _db.insert('meta', <String, Object?>{
      'key': 'themeMode',
      'value': mode.storageKey,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<AppThemeMode> loadThemeMode() async {
    final rows = await _db.query(
      'meta',
      columns: <String>['value'],
      where: 'key = ?',
      whereArgs: <Object?>['themeMode'],
      limit: 1,
    );
    if (rows.isEmpty) return AppThemeMode.dark;
    return AppThemeMode.fromStorage(rows.single['value'] as String?);
  }

  /// The curated accent choice (ADR-0007). Unknown values fall back to the
  /// original green accent.
  Future<void> saveSystemAccent(bool value) async {
    await _db.insert('meta', {
      'key': 'systemAccent',
      'value': value ? '1' : '0',
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<bool> loadSystemAccent() async {
    final rows = await _db.query(
      'meta',
      columns: ['value'],
      where: 'key = ?',
      whereArgs: ['systemAccent'],
    );
    return rows.isNotEmpty && rows.first['value'] == '1';
  }

  Future<void> saveAccent(MeshbaseAccent accent) async {
    await _db.insert('meta', <String, Object?>{
      'key': 'themeAccent',
      'value': accent.storageKey,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<MeshbaseAccent> loadAccent() async {
    final rows = await _db.query(
      'meta',
      columns: <String>['value'],
      where: 'key = ?',
      whereArgs: <Object?>['themeAccent'],
      limit: 1,
    );
    if (rows.isEmpty) return MeshbaseAccent.green;
    return MeshbaseAccent.fromStorage(rows.single['value'] as String?);
  }

  /// Persisted guided-onboarding progress/skip/completion, decoupled from
  /// `meta.device` (issue #138 / research #134).
  Future<void> saveOnboarding(OnboardingState state) async {
    await _db.insert('meta', <String, Object?>{
      'key': 'onboarding',
      'value': state.toStorage(),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  /// Null means absent/unreadable; the controller applies the first-run
  /// decision (empty install starts onboarding, an existing radio is done).
  Future<OnboardingState?> loadOnboarding() async {
    final rows = await _db.query(
      'meta',
      columns: <String>['value'],
      where: 'key = ?',
      whereArgs: <Object?>['onboarding'],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return OnboardingState.tryParse(rows.single['value'] as String?);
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

  Future<void> saveDeliveryStatusDisplay(DeliveryStatusDisplay display) async {
    await _db.insert('meta', <String, Object?>{
      'key': 'deliveryStatusDisplay',
      'value': display.storageKey,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  /// Missing or unrecognised stored values fall back to Compact.
  Future<DeliveryStatusDisplay> loadDeliveryStatusDisplay() async {
    final rows = await _db.query(
      'meta',
      columns: <String>['value'],
      where: 'key = ?',
      whereArgs: <Object?>['deliveryStatusDisplay'],
      limit: 1,
    );
    if (rows.isEmpty) return DeliveryStatusDisplay.compact;
    return DeliveryStatusDisplay.fromStorage(rows.single['value']);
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

  /// Channel threads whose local notification mode is Mentions only. A thread
  /// in neither this set nor [loadMutedThreads] uses the default All mode.
  Future<Set<String>> loadMentionsOnlyThreads() async {
    final rows = await _db.query(
      'meta',
      columns: <String>['value'],
      where: 'key = ?',
      whereArgs: <Object?>['mentionsOnlyThreads'],
      limit: 1,
    );
    if (rows.isEmpty) return <String>{};
    try {
      final decoded = jsonDecode(rows.single['value']! as String);
      if (decoded is! List) return <String>{};
      return decoded.whereType<String>().toSet();
    } on Object {
      return <String>{};
    }
  }

  Future<void> saveMentionsOnlyThreads(Set<String> threadKeys) async {
    await _db.insert('meta', <String, Object?>{
      'key': 'mentionsOnlyThreads',
      'value': jsonEncode(threadKeys.toList()..sort()),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  /// Replaces both thread-notification preference rows in one SQLite
  /// transaction, so a kill cannot persist half of a mode change (for example
  /// a channel muted and mentions-only at the same time). The individual
  /// writers above remain for reading/migrating legacy data.
  Future<void> saveThreadNotificationState({
    required Set<String> mutedThreads,
    required Set<String> mentionsOnlyThreads,
  }) async {
    await _db.transaction((Transaction txn) async {
      await txn.insert('meta', <String, Object?>{
        'key': 'mutedThreads',
        'value': jsonEncode(mutedThreads.toList()..sort()),
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      await txn.insert('meta', <String, Object?>{
        'key': 'mentionsOnlyThreads',
        'value': jsonEncode(mentionsOnlyThreads.toList()..sort()),
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    });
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
      // The heard rows stay; only their live "in contacts" state follows the
      // radio contact table.
      await _refreshHeardSaved(txn);
    });
  }

  Future<void> upsertContact(ContactView contact) async {
    await _db.transaction((Transaction txn) async {
      await txn.insert('contacts', <String, Object?>{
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
      await txn.rawUpdate(
        'UPDATE $_heardTable SET saved = 1 WHERE publicKeyHex = ?',
        <Object?>[contact.publicKeyHex.toLowerCase()],
      );
    });
  }

  /// Recomputes `saved` for every heard row against the contact table. The
  /// contact table mirrors the current radio's contacts only.
  Future<void> _refreshHeardSaved(DatabaseExecutor db) async {
    await db.rawUpdate('''
      UPDATE $_heardTable SET saved = EXISTS (
        SELECT 1 FROM contacts c
        WHERE length(c.publicKeyHex) = 64
          AND lower(c.publicKeyHex) = $_heardTable.publicKeyHex
      )
    ''');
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

  // ----------------------------------------------------------- heard nodes

  /// All heard-device rows for [radioPublicKeyHex], newest last-heard first.
  /// Corrupt rows (bad key, bad value type, no observation time) are skipped
  /// rather than failing the whole screen; an unreadable table reads as empty.
  Future<List<HeardNode>> loadHeardNodes(String radioPublicKeyHex) async {
    final radioId = radioPublicKeyHex.toLowerCase();
    if (!_isFullKeyHex(radioId)) return const <HeardNode>[];
    final List<Map<String, Object?>> rows;
    try {
      rows = await _db.query(
        _heardTable,
        where: 'radioPublicKeyHex = ?',
        whereArgs: <Object?>[radioId],
        orderBy: 'lastObservedAt DESC',
      );
    } on Object {
      return const <HeardNode>[];
    }
    final nodes = <HeardNode>[];
    for (final row in rows) {
      final node = _heardFromRow(row);
      if (node != null) nodes.add(node);
    }
    nodes.sort(compareHeardNodes);
    return nodes;
  }

  HeardNode? _heardFromRow(Map<String, Object?> row) {
    try {
      final radioId = (row['radioPublicKeyHex'] as String).toLowerCase();
      final publicKeyHex = (row['publicKeyHex'] as String).toLowerCase();
      if (!_isFullKeyHex(radioId) || !_isFullKeyHex(publicKeyHex)) return null;
      final firstObservedAt = row['firstObservedAt'] as int? ?? 0;
      final lastObservedAt = row['lastObservedAt'] as int? ?? 0;
      if (firstObservedAt <= 0 || lastObservedAt <= 0) return null;
      final typeIndex = row['type'] as int? ?? 0;
      final type = typeIndex >= 0 && typeIndex < ContactType.values.length
          ? ContactType.values[typeIndex]
          : ContactType.unknown;
      var outPathLen = row['outPathLen'] as int? ?? 0xFF;
      var outPathHex = (row['outPathHex'] as String? ?? '').toLowerCase();
      if (outPathLen < 0 ||
          outPathLen > 0xFF ||
          !_isHexBytes(outPathHex) ||
          outPathHex.length > 128) {
        outPathLen = 0xFF;
        outPathHex = '';
      }
      if (outPathLen == 0xFF) outPathHex = '';
      final rawInPath = row['inPathHex'] as String?;
      final inPath = rawInPath != null && _isHexBytes(rawInPath.toLowerCase())
          ? rawInPath.toLowerCase()
          : null;
      var latE6 = row['latE6'] as int?;
      var lonE6 = row['lonE6'] as int?;
      if (latE6 == null ||
          lonE6 == null ||
          latE6.abs() > 90000000 ||
          lonE6.abs() > 180000000 ||
          (latE6 == 0 && lonE6 == 0)) {
        latE6 = null;
        lonE6 = null;
      }
      var advertTimestamp = row['advertTimestamp'] as int? ?? 0;
      if (advertTimestamp < 0) advertTimestamp = 0;
      var lastmod = row['lastmod'] as int? ?? 0;
      if (lastmod < 0) lastmod = 0;
      return HeardNode(
        radioId: radioId,
        publicKeyHex: publicKeyHex,
        name: row['name'] as String? ?? '',
        type: type,
        advertTimestamp: advertTimestamp,
        lastmod: lastmod,
        latE6: latE6,
        lonE6: lonE6,
        outPathLen: outPathLen,
        outPathHex: outPathHex,
        inPathHex: inPath,
        radioRetained: (row['radioRetained'] as int? ?? 0) != 0,
        appObserved: (row['appObserved'] as int? ?? 0) != 0,
        saved: (row['saved'] as int? ?? 0) != 0,
        firstObservedAt: firstObservedAt,
        lastObservedAt: lastObservedAt,
      );
    } on Object {
      return null;
    }
  }

  static bool _isHexBytes(String value) =>
      value.length.isEven && RegExp(r'^[0-9a-f]*$').hasMatch(value);

  Map<String, Object?> _heardToRow(HeardNode node) => <String, Object?>{
    'radioPublicKeyHex': node.radioId.toLowerCase(),
    'publicKeyHex': node.publicKeyHex.toLowerCase(),
    'name': node.name,
    'type': node.type.index,
    'advertTimestamp': node.advertTimestamp,
    'lastmod': node.lastmod,
    'latE6': node.latE6,
    'lonE6': node.lonE6,
    'outPathLen': node.outPathLen,
    'outPathHex': node.outPathHex.toLowerCase(),
    'inPathHex': node.inPathHex?.toLowerCase(),
    'radioRetained': node.radioRetained ? 1 : 0,
    'appObserved': node.appObserved ? 1 : 0,
    'saved': node.saved ? 1 : 0,
    'firstObservedAt': node.firstObservedAt,
    'lastObservedAt': node.lastObservedAt,
  };

  /// Coalesces one observation into `heard_nodes` (radio + full pubkey) and
  /// returns the stored row. Invalid radio/node keys are ignored (null).
  Future<HeardNode?> recordHeardObservation(
    HeardObservation observation,
  ) async {
    final radioId = observation.radioId.toLowerCase();
    final publicKeyHex = observation.publicKeyHex.toLowerCase();
    if (!_isFullKeyHex(radioId) || !_isFullKeyHex(publicKeyHex)) return null;
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final observedAt = observation.observedAt > 0
        ? observation.observedAt
        : now;
    final normalized = HeardObservation(
      radioId: radioId,
      publicKeyHex: publicKeyHex,
      observedAt: observedAt,
      name: observation.name,
      type: observation.type,
      advertTimestamp: observation.advertTimestamp,
      lastmod: observation.lastmod,
      latE6: observation.latE6,
      lonE6: observation.lonE6,
      outPathLen: observation.outPathLen,
      outPathHex: observation.outPathHex.toLowerCase(),
      hasDetails: observation.hasDetails,
      appObserved: observation.appObserved,
      radioRetained: observation.radioRetained,
    );
    return _db.transaction((Transaction txn) async {
      final rows = await txn.query(
        _heardTable,
        where: 'radioPublicKeyHex = ? AND publicKeyHex = ?',
        whereArgs: <Object?>[radioId, publicKeyHex],
        limit: 1,
      );
      final existing = rows.isEmpty ? null : _heardFromRow(rows.first);
      var merged = mergeHeardObservation(existing, normalized);
      final saved = await txn.query(
        'contacts',
        columns: <String>['id'],
        where: 'length(publicKeyHex) = 64 AND lower(publicKeyHex) = ?',
        whereArgs: <Object?>[publicKeyHex],
        limit: 1,
      );
      merged = merged.copyWith(saved: saved.isNotEmpty);
      await txn.insert(
        _heardTable,
        _heardToRow(merged),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      return merged;
    });
  }

  /// Seeds/refreshes radio-retained heard rows from the radio's contact table
  /// and recomputes `saved`. Only contacts with a full 32-byte key and a
  /// nonzero advert timestamp contribute details; other existing heard rows
  /// only get their `saved` state updated. Returns all rows for the radio.
  Future<List<HeardNode>> syncHeardFromContacts({
    required String radioPublicKeyHex,
    required List<ContactView> contacts,
    int? nowSeconds,
  }) async {
    final radioId = radioPublicKeyHex.toLowerCase();
    if (!_isFullKeyHex(radioId)) return const <HeardNode>[];
    final now = nowSeconds ?? DateTime.now().millisecondsSinceEpoch ~/ 1000;
    await _db.transaction((Transaction txn) async {
      final rows = await txn.query(
        _heardTable,
        where: 'radioPublicKeyHex = ?',
        whereArgs: <Object?>[radioId],
      );
      final byKey = <String, HeardNode>{};
      for (final row in rows) {
        final node = _heardFromRow(row);
        if (node != null) byKey[node.publicKeyHex] = node;
      }
      final savedKeys = <String>{};
      for (final contact in contacts) {
        if (contact.publicKeyHex.length != 64) continue;
        final key = contact.publicKeyHex.toLowerCase();
        if (!_isFullKeyHex(key)) continue;
        savedKeys.add(key);
        final advert = contact.lastAdvert;
        if (advert == null || advert.millisecondsSinceEpoch <= 0) continue;
        final observation = HeardObservation(
          radioId: radioId,
          publicKeyHex: key,
          observedAt: now,
          name: claimedAdvertName(contact),
          type: contact.type,
          advertTimestamp: advert.millisecondsSinceEpoch ~/ 1000,
          lastmod: contact.lastmod,
          latE6: contact.latE6,
          lonE6: contact.lonE6,
          outPathLen: contact.outPathLen,
          outPathHex: contact.outPathHex.toLowerCase(),
          hasDetails: true,
          radioRetained: true,
        );
        byKey[key] = mergeHeardObservation(byKey[key], observation);
      }
      for (final entry in byKey.entries) {
        final node = entry.value.copyWith(saved: savedKeys.contains(entry.key));
        await txn.insert(
          _heardTable,
          _heardToRow(node),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
    return loadHeardNodes(radioId);
  }

  /// Deletes the heard-device history for one radio. Returns rows removed.
  /// Resets watch alert cooldowns but preserves membership and alert choices.
  Future<int> clearHeardNodes(String radioPublicKeyHex) async {
    final radioId = radioPublicKeyHex.toLowerCase();
    if (!_isFullKeyHex(radioId)) return 0;
    return _db.transaction((txn) async {
      await NodeWatchlist.clearReceipts(txn, radio: radioId);
      try {
        return await txn.delete(
          _heardTable,
          where: 'radioPublicKeyHex = ?',
          whereArgs: <Object?>[radioId],
        );
      } on DatabaseException catch (error) {
        if (error.toString().contains('no such table: $_heardTable')) return 0;
        rethrow;
      }
    });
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

  // Local-only policy, deliberately outside chat/* so importing a backup
  // cannot enable automatic deletion. A reused slot must match the stored
  // label and channel hash as well as the slot.
  static const channelPeriods = [0, 7, 30, 90, 365];
  static String _periodKey(ChatChannelView channel) =>
      'channelRetention/${channel.id}';

  static Future<int> _period(
    DatabaseExecutor db,
    ChatChannelView channel,
  ) async {
    final rows = await db.query(
      'meta',
      columns: ['value'],
      where: 'key = ?',
      whereArgs: [_periodKey(channel)],
    );
    if (rows.isEmpty) return 0;
    final saved = rows.single['value'];
    for (final days in channelPeriods) {
      if (saved == jsonEncode([channel.hash, channel.name, days])) return days;
    }
    return 0;
  }

  Future<int> channelRetention(ChatChannelView channel) =>
      _period(_db, channel);

  Future<void> setChannelRetention(ChatChannelView channel, int days) async {
    if (!channelPeriods.contains(days)) throw ArgumentError.value(days);
    if (days == 0) {
      await _db.delete(
        'meta',
        where: 'key = ?',
        whereArgs: [_periodKey(channel)],
      );
      return;
    }
    await _db.insert('meta', {
      'key': _periodKey(channel),
      'value': jsonEncode([channel.hash, channel.name, days]),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  /// Run before reading history and unread boundaries, never while paging
  /// through live conversations. Use the phone clock even for inbound rows.
  Future<int> expireChannelHistory({DateTime? now}) async {
    final instant = now ?? DateTime.now();
    return _db.transaction((txn) async {
      var count = 0;
      final configured = await txn.rawQuery('''
      SELECT c.* FROM channels c JOIN meta m ON m.key='channelRetention/' || c.id
      ''');
      for (final row in configured) {
        final channel = ChatChannelView(
          id: row['id']! as String,
          name: row['name']! as String,
          hash: row['hash']! as int,
        );
        final days = await _period(txn, channel);
        if (days == 0) continue;
        final cutoff =
            instant.subtract(Duration(days: days)).millisecondsSinceEpoch ~/
            1000;
        // The separate hidden review list is bounded by hiddenLimit.
        // Avoid a dependency on SQLite JSON functions on older Android phones.
        final prefix = 'hidden:${channel.key}:';
        final hidden = await txn.query(
          'meta',
          where: "key GLOB 'hidden:*' AND substr(key,1,?)=?",
          whereArgs: [prefix.length, prefix],
        );
        for (final row in hidden) {
          final data = jsonDecode(row['value'] as String);
          if (data is Map &&
              data['thread_key'] == channel.key &&
              data['received_at'] is int &&
              (data['received_at'] as int) < cutoff) {
            count += await txn.delete(
              'meta',
              where: 'key=?',
              whereArgs: [row['key']],
            );
          }
        }
        final deleted = await txn.delete(
          'messages',
          where: '''
          thread_key = ? AND received_at < ?
          AND (direction = 0 OR status NOT IN (?, ?))
          AND NOT EXISTS (SELECT 1 FROM meta
            WHERE key = 'chat/' || messages.thread_key || '/star/' || messages.client_id)
        ''',
          whereArgs: [
            channel.key,
            cutoff,
            statusToInt(MessageStatus.queued),
            statusToInt(MessageStatus.sending),
          ],
        );
        if (deleted == 0) continue;
        count += deleted;
        // Keep a non-empty thread's high-water mark even when its exact
        // row expired. Otherwise a saved read message can become unread.
        await txn.delete(
          'thread_state',
          where: 'thread_key = ? AND NOT EXISTS (SELECT 1 FROM messages WHERE thread_key = ?)',
          whereArgs: [channel.key, channel.key],
        );
      }
      return count;
    });
  }

  // -------------------------------------------------------------- messages

  Future<void> setAckEstimates(bool enabled) async {
    await _db.insert('meta', {
      'key': 'ackEstimates',
      'value': enabled ? '1' : '0',
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<AckEstimate?> _ackEstimate(DateTime now, String thread) async {
    final enabled = await _db.query(
      'meta',
      columns: ['value'],
      where: "key = 'ackEstimates' AND value = '1'",
    );
    if (enabled.isEmpty) return null;

    // A send can sit in the outbox for days. Use the phone timestamp
    // reserved at submission. Require an ACK tag on BOTH outcomes so
    // backup restores (which omit tags) cannot skew the sample.
    final end = now.millisecondsSinceEpoch ~/ 1000;
    final row = (await _db.rawQuery(
      '''
      SELECT count(*) AS parts, count(CASE WHEN status = ? THEN 1 END) AS acks,
        min(wire_timestamp) AS oldest, max(wire_timestamp) AS newest
      FROM messages WHERE thread_key = ? AND direction = 1 AND attempt = 0
        AND ack_tag > 0 AND status IN (?, ?)
        AND wire_timestamp > ? AND wire_timestamp <= ?
    ''',
      [
        statusToInt(MessageStatus.acknowledged),
        thread,
        statusToInt(MessageStatus.acknowledged),
        statusToInt(MessageStatus.unconfirmed),
        end - AckEstimate.window.inSeconds,
        end,
      ],
    )).single;
    final newest = row['newest'] as int?;
    return AckEstimate(
      parts: row['parts'] as int,
      acks: row['acks'] as int,
      span: newest == null
          ? Duration.zero
          : Duration(seconds: newest - (row['oldest'] as int)),
      age: newest == null ? null : Duration(seconds: end - newest),
    );
  }

  /// Insights need metadata across pages, never message bodies or keys.
  Future<MeshInsights> insights(DateTime now, {String? contactKey}) async {
    final summary = MeshInsights(
      estimate: contactKey != null && contactKey.startsWith('contact:')
          ? await _ackEstimate(now, contactKey)
          : null,
    );
    final start =
        now.subtract(const Duration(days: 14)).millisecondsSinceEpoch ~/ 1000;
    final rows = await _db.rawQuery(
      """
      SELECT direction, sent_at, received_at, status, attempt, ack_trip_ms,
        thread_key LIKE 'contact:%' AS direct
      FROM messages
      WHERE ${contactKey == null ? "(thread_key LIKE 'contact:%' OR thread_key LIKE 'channel:%')" : 'thread_key = ?'}
        AND ((direction = 1 AND sent_at >= ?) OR (direction = 0 AND received_at >= ?))
    """,
      [?contactKey, start, start],
    );
    for (final row in rows) {
      final outgoing = row['direction'] == 1;
      final seconds = row[outgoing ? 'sent_at' : 'received_at'] as int;
      summary.record(
        at: DateTime.fromMillisecondsSinceEpoch(seconds * 1000),
        now: now,
        outgoing: outgoing,
        direct: row['direct'] == 1,
        status: statusFromInt(row['status'] as int?),
        attempt: row['attempt'] as int? ?? 0,
        tripMs: row['ack_trip_ms'] as int?,
      );
    }
    return summary;
  }

  static int statusToInt(MessageStatus? status) => switch (status) {
    null => 4,
    MessageStatus.queued => 0,
    MessageStatus.sent => 1,
    MessageStatus.acknowledged => 2,
    MessageStatus.failed => 3,
    MessageStatus.sending => 5,
    MessageStatus.unconfirmed => 6,
    MessageStatus.localFailure => 7,
    MessageStatus.rejected => 8,
    MessageStatus.cancelled => 9,
    MessageStatus.expired => 10,
  };

  static MessageStatus? statusFromInt(int? value) => switch (value) {
    0 => MessageStatus.queued,
    1 => MessageStatus.sent,
    2 => MessageStatus.acknowledged,
    3 => MessageStatus.failed,
    5 => MessageStatus.sending,
    6 => MessageStatus.unconfirmed,
    7 => MessageStatus.localFailure,
    8 => MessageStatus.rejected,
    9 => MessageStatus.cancelled,
    10 => MessageStatus.expired,
    _ => null,
  };

  /// Inserts [message] into [threadKey]. Returns false when the dedupe key
  /// already exists, so a re-drained queue is a no-op. [receivedAt] is this
  /// phone's receipt time when the caller already recorded it (a live push);
  /// otherwise the current clock. It is stored in `received_at` and never
  /// taken from the sender's timestamp.
  Future<bool> insertMessage(
    String threadKey,
    ChatMessageView message, {
    int? ackTag,
    DateTime? receivedAt,
  }) => _insertMessage(
    _db,
    threadKey,
    message,
    ackTag: ackTag,
    receivedAt: receivedAt,
  );

  /// Treat an offline multipart send as one user action. A failed insert
  /// must leave no partial queue behind when the composer retains the text.
  Future<void> insertMultipart(String threadKey, List<ChatMessageView> parts) =>
      _db.transaction((txn) async {
        for (final part in parts) {
          if (!await _insertMessage(txn, threadKey, part)) {
            throw StateError('Message part was not saved');
          }
        }
      });

  Future<bool> _insertMessage(
    DatabaseExecutor db,
    String threadKey,
    ChatMessageView message, {
    int? ackTag,
    DateTime? receivedAt,
  }) async {
    final seconds = message.time.millisecondsSinceEpoch ~/ 1000;
    final receivedSeconds =
        (receivedAt ?? DateTime.now()).millisecondsSinceEpoch ~/ 1000;
    final dedupe = message.isOutbound
        ? 'out|${message.id}'
        : 'in|$threadKey|${message.id}';
    final id = await db.insert('messages', <String, Object?>{
      'client_id': message.id,
      'thread_key': threadKey,
      'direction': message.isOutbound ? 1 : 0,
      'text': message.text,
      'sent_at': seconds,
      'wire_timestamp': message.wireTimestamp,
      'received_at': receivedSeconds,
      'status': statusToInt(message.status),
      'ack_tag': ackTag,
      'sender_name': message.senderName,
      'txt_type': message.txtType,
      'sender_prefix': message.senderPrefix,
      'attempt': message.attempt,
      'snr': message.snr,
      'path_length': message.pathLength,
      'ack_trip_ms': message.ackTripTimeMs,
      'dedupe_key': dedupe,
    }, conflictAlgorithm: ConflictAlgorithm.ignore);
    return id != 0;
  }

  Future<void> updateMessageStatus(
    String clientId,
    MessageStatus? status, {
    int? wireTimestamp,
  }) async {
    await _db.update(
      'messages',
      <String, Object?>{
        'status': statusToInt(status),
        'wire_timestamp': ?wireTimestamp,
      },
      where: 'client_id = ? AND status != ?',
      whereArgs: <Object?>[clientId, statusToInt(MessageStatus.acknowledged)],
    );
  }

  /// Persist retry state in one write, even without an active radio link.
  Future<void> queueRetry(String threadKey, ChatMessageView message) async {
    final count = await _db.update(
      'messages',
      {
        'status': statusToInt(MessageStatus.queued),
        'attempt': message.attempt,
        'ack_tag': null,
      },
      where: 'thread_key = ? AND client_id = ? AND status != ?',
      whereArgs: [
        threadKey,
        message.id,
        statusToInt(MessageStatus.acknowledged),
      ],
    );
    if (count == 0) throw StateError('Message no longer available for retry');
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

  /// Marks [clientId] acknowledged with the radio-reported ACK trip time.
  Future<void> acknowledgeMessage(
    String clientId, {
    required int tripTimeMs,
  }) async {
    await _db.update(
      'messages',
      <String, Object?>{
        'status': statusToInt(MessageStatus.acknowledged),
        'ack_trip_ms': tripTimeMs,
      },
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

  /// The phone's own receipt time for a stored row. Legacy rows stamped by a
  /// radio or peer with an unset clock were rewritten to `received_at` on
  /// open (`onOpen`), and edges outside the plausible range fall back to the
  /// display time rather than putting a conversation at 1970.
  static DateTime? _receivedAtFromRow(Map<String, Object?> row) {
    final receivedAt = row['received_at'];
    if (receivedAt is! int || !isPlausibleUnixSeconds(receivedAt)) return null;
    return DateTime.fromMillisecondsSinceEpoch(receivedAt * 1000);
  }

  ChatMessageView _messageFromRow(Map<String, Object?> row) => ChatMessageView(
    id: row['client_id']! as String,
    text: row['text']! as String,
    isOutbound: (row['direction']! as int) == 1,
    time: storedMessageTime(row['sent_at']! as int, row['received_at']! as int),
    receivedAt: _receivedAtFromRow(row),
    wireTimestamp: row['wire_timestamp'] as int?,
    status: statusFromInt(row['status'] as int?),
    senderName: row['sender_name'] as String?,
    txtType: row['txt_type'] as int? ?? 0,
    senderPrefix: row['sender_prefix'] as String?,
    attempt: row['attempt'] as int? ?? 0,
    snr: (row['snr'] as num?)?.toDouble(),
    pathLength: row['path_length'] as int?,
    ackTripTimeMs: row['ack_trip_ms'] as int?,
  );

  /// Load a recent page, extending through the oldest pending send so the
  /// reconnect loop sees the full outbox and the paging anchor stays valid.
  Future<Map<String, List<ChatMessageView>>> loadThreads({
    int perThreadLimit = 200,
  }) async {
    final keyRows = await _db.rawQuery(
      'SELECT thread_key, MIN(CASE WHEN direction = 1 AND status = ? '
      'THEN sent_at END) AS oldest_pending FROM messages GROUP BY thread_key',
      <Object?>[statusToInt(MessageStatus.queued)],
    );
    final threads = <String, List<ChatMessageView>>{};
    for (final keyRow in keyRows) {
      final key = keyRow['thread_key']! as String;
      final oldest = keyRow['oldest_pending'] as int?;
      final rows = await _db.query(
        'messages',
        where: 'thread_key = ?',
        whereArgs: <Object?>[key],
        orderBy: 'sent_at DESC, id DESC',
        limit: perThreadLimit,
      );
      if (oldest != null &&
          rows.isNotEmpty &&
          (rows.last['sent_at']! as int) >= oldest) {
        final anchor = rows.last;
        final earlier = await _db.query(
          'messages',
          where: 'thread_key = ? AND sent_at >= ? AND (sent_at < ? OR (sent_at = ? AND id < ?))',
          whereArgs: [
            key,
            oldest,
            anchor['sent_at'],
            anchor['sent_at'],
            anchor['id'],
          ],
          orderBy: 'sent_at DESC, id DESC',
        );
        threads[key] = [
          ...rows,
          ...earlier,
        ].reversed.map(_messageFromRow).toList();
        continue;
      }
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

  /// Per-thread unread counts and the earliest unread inbound message (by row
  /// id) above the persisted read mark. The boundary is selected by row id,
  /// never by the sender's timestamp, so a slow peer clock cannot move it.
  Future<({Map<String, int> counts, Map<String, String> boundaries})>
  loadUnreadState() async {
    final rows = await _db.rawQuery('''
      WITH unread AS (
        SELECT m.id AS id, m.thread_key AS thread_key,
               m.client_id AS client_id
        FROM messages m
        LEFT JOIN thread_state s ON s.thread_key = m.thread_key
        WHERE m.direction = 0 AND m.id > COALESCE(s.last_read_id, 0)
      ),
      bounds AS (
        SELECT thread_key, MIN(id) AS first_id, COUNT(*) AS unread
        FROM unread
        GROUP BY thread_key
      )
      SELECT b.thread_key AS thread_key, b.unread AS unread,
             u.client_id AS client_id
      FROM bounds b
      JOIN unread u ON u.id = b.first_id
    ''');
    final counts = <String, int>{};
    final boundaries = <String, String>{};
    for (final row in rows) {
      final key = row['thread_key']! as String;
      counts[key] = row['unread']! as int;
      boundaries[key] = row['client_id']! as String;
    }
    return (counts: counts, boundaries: boundaries);
  }

  /// Inbound messages newer than the thread's persisted read mark, per thread.
  Future<Map<String, int>> loadUnreadCounts() async =>
      (await loadUnreadState()).counts;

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
      await txn.delete(
        'meta',
        where: 'instr(key, ?) = 1',
        whereArgs: ['hidden:$threadKey:'],
      );
      await ChatLibrary.deleteRows(txn, threadKey);
    });
    library.forget(threadKey);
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

  /// Deletes all local messages and persisted read marks in one transaction,
  /// then the plaintext history left in archive and recovery-backup files.
  /// Contacts, channels, settings and other meta remain untouched.
  Future<void> clearAllHistory() async {
    await _db.transaction((Transaction txn) async {
      await txn.delete('messages');
      await txn.delete('meta', where: "key GLOB 'hidden:*'");
      await txn.delete('thread_state');
      await ChatLibrary.deleteRows(txn);
    });
    library.forget();
    await deleteArchives();
  }

  /// File name prefixes of the copies [archiveRadioData] and [open]'s
  /// recovery path write into the database directory. Both are plaintext
  /// SQLite files holding message history.
  static const String _archivePrefix = 'meshbase-radio-';
  static const String _recoveryBackupPrefix = 'meshbase.db.bak-';

  /// Deletes the archives and recovery backups in the database directory:
  /// `meshbase-radio-*.db` written by [archiveRadioData] and
  /// `meshbase.db.bak-*` written by [open] when the database was unreadable.
  /// Only files matching those exact prefixes with a single path segment are
  /// removed; backups are a user-recoverable copy the clear action must not
  /// leave behind. A missing directory or file is not an error.
  static Future<void> deleteArchives() async {
    final String dirPath;
    try {
      dirPath = databaseDirectoryOverride ?? await getDatabasesPath();
    } on Object {
      // No database directory on this platform: there is nothing beside the
      // live database to remove.
      return;
    }
    final dir = Directory(dirPath);
    if (!await dir.exists()) return;
    await for (final entity in dir.list(followLinks: false)) {
      if (entity is! File) continue;
      final name = p.basename(entity.path);
      if (!_isHistoryFile(name)) continue;
      try {
        await entity.delete();
      } on FileSystemException {
        // Keep going: one locked or already-removed file must not stop the
        // rest of the history from being erased.
      }
    }
  }

  /// Files this build has ever written beside the live database that hold
  /// plaintext message history: the archive created on a radio swap, and the
  /// copy kept when the database failed to open.
  static bool _isHistoryFile(String name) =>
      _isArchiveFile(name) || _isRecoveryBackupFile(name);

  /// Whether [name] is an archive written by [archiveRadioData]:
  /// `meshbase-radio-<key>-<millis>.db`, where `<key>` is the radio's
  /// 12-digit public-key prefix (or `unknown`) and `<millis>` is the clock at
  /// which the swap archived it.
  static bool _isArchiveFile(String name) {
    if (!name.startsWith(_archivePrefix) || !name.endsWith('.db')) {
      return false;
    }
    final rest = name.substring(
      _archivePrefix.length,
      name.length - '.db'.length,
    );
    final dash = rest.lastIndexOf('-');
    if (dash == -1) return false;
    final key = rest.substring(0, dash);
    final keyOk =
        key == 'unknown' || RegExp(r'^[0-9a-fA-F]{12}$').hasMatch(key);
    return keyOk && _isMillis(rest.substring(dash + 1));
  }

  /// [open]'s recovery backup: `<millis>` after `meshbase.db.bak-`, with no
  /// key component.
  static bool _isRecoveryBackupFile(String name) =>
      name.startsWith(_recoveryBackupPrefix) &&
      _isMillis(name.substring(_recoveryBackupPrefix.length));

  static bool _isMillis(String value) =>
      RegExp(r'^[0-9]{1,20}$').hasMatch(value);

  /// Read a small, consistent window without changing the live thread's
  /// pagination, read marks or queued messages.
  Future<List<ChatMessageView>> messageContext(
    String threadKey,
    String clientId,
  ) => _db.transaction((txn) async {
    final rows = await txn.query(
      'messages',
      where: 'thread_key = ? AND client_id = ?',
      whereArgs: [threadKey, clientId],
    );
    if (rows.isEmpty) return const <ChatMessageView>[];
    final anchor = rows.single;
    Future<List<ChatMessageView>> neighbours({required bool earlier}) async {
      final op = earlier ? '<' : '>';
      final order = earlier ? 'DESC' : 'ASC';
      final nearby = await txn.query(
        'messages',
        where:
            'thread_key = ? AND (sent_at $op ? OR (sent_at = ? AND id $op ?))',
        whereArgs: [
          threadKey,
          anchor['sent_at'],
          anchor['sent_at'],
          anchor['id'],
        ],
        orderBy: 'sent_at $order, id $order',
        limit: 10,
      );
      return nearby.map(_messageFromRow).toList();
    }

    return <ChatMessageView>[
      ...(await neighbours(earlier: true)).reversed,
      _messageFromRow(anchor),
      ...await neighbours(earlier: false),
    ];
  });

  /// Substring search over message text. Android's system SQLite cannot be
  /// relied on to include FTS5 (verified on the owner's device: "no such
  /// module: fts5"), so search uses a plain LIKE instead — see ADR-0004.
  Future<List<String>> searchMessageIds(String query) async =>
      (await searchMessages(query)).map((hit) => hit.message.id).toList();

  static const searchPageSize = 200;

  /// A keyset cursor prevents new arrivals from shifting later pages.
  Future<List<({String threadKey, ChatMessageView message})>> searchMessages(
    String query, {
    String? beforeId,
    int limit = searchPageSize,
  }) => filteredMessages(query, beforeId: beforeId, limit: limit);

  Future<List<({String threadKey, ChatMessageView message})>> filteredMessages(
    String query, {
    String? beforeId,
    int limit = searchPageSize,
    bool starred = false,
    String? thread,
    String? sender,
    DateTime? day,
  }) async {
    final escaped = query
        .replaceAll(r'\', r'\\')
        .replaceAll('%', r'\%')
        .replaceAll('_', r'\_');
    final rows = await _db.rawQuery(
      "SELECT m.* FROM messages m "
      "${beforeId == null ? '' : 'JOIN messages cursor ON cursor.client_id = ? AND (m.sent_at < cursor.sent_at OR (m.sent_at = cursor.sent_at AND m.id < cursor.id)) '}"
      "WHERE m.text LIKE ? ESCAPE '\\' "
      "${starred ? "AND EXISTS (SELECT 1 FROM meta WHERE key = 'chat/' || m.thread_key || '/star/' || m.client_id) " : ''}"
      "${thread != null ? 'AND m.thread_key = ? ' : ''}"
      "${sender != null ? 'AND m.direction = 0 AND m.sender_name = ? COLLATE NOCASE ' : ''}"
      "${day != null ? 'AND m.sent_at >= ? AND m.sent_at < ? ' : ''}"
      'ORDER BY m.sent_at DESC, m.id DESC LIMIT ?',
      <Object?>[
        ?beforeId,
        '%$escaped%',
        ?thread,
        ?sender,
        if (day != null) ...[
          DateTime(day.year, day.month, day.day).millisecondsSinceEpoch ~/ 1000,
          DateTime(day.year, day.month, day.day + 1).millisecondsSinceEpoch ~/
              1000,
        ],
        limit,
      ],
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
