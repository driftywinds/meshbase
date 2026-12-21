import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:meshbase/core/app_model.dart';
import 'package:meshbase/core/app_store.dart';
import 'package:meshbase/core/chat_message.dart';
import 'package:meshbase/core/chat_text_size.dart';
import 'package:meshbase/core/delivery_status_display.dart';
import 'package:meshbase/core/map_state.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'fixtures.dart';

void main() {
  sqfliteFfiInit();

  late Database db;
  late AppStore store;

  setUp(() async {
    db = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (Database db, int version) => AppStore.createSchema(db),
      ),
    );
    store = AppStore(db);
  });

  tearDown(() async {
    await store.close();
  });

  test('startup includes a queued row beyond the page without a gap', () async {
    final model = AppModel();
    const key = 'channel:0';
    for (final text in ['pending', 'middle', 'latest']) {
      final message = model.sendMessage(key, text);
      await store.insertMessage(key, message);
      if (text != 'pending')
        await store.updateMessageStatus(message.id, MessageStatus.sent);
    }
    final loaded = (await store.loadThreads(perThreadLimit: 1))[key]!;
    expect(loaded.map((m) => m.text), ['pending', 'middle', 'latest']);
    await store.updateMessageStatus(loaded.first.id, MessageStatus.sent);
    expect((await store.loadThreads(perThreadLimit: 1))[key], hasLength(1));
  });

  test(
    'wire timestamp survives ACK and restore without changing queue time',
    () async {
      final m = AppModel().sendMessage('contact:1', 'test');
      await store.insertMessage('contact:1', m);
      await store.updateMessageStatus(
        m.id,
        MessageStatus.sending,
        wireTimestamp: 1700000000,
      );
      await store.updateMessageStatus(m.id, MessageStatus.acknowledged);
      final restored = (await store.loadThreads())['contact:1']!.single;
      expect(restored.wireTimestamp, 1700000000);
      expect(
        restored.time.millisecondsSinceEpoch ~/ 1000,
        m.time.millisecondsSinceEpoch ~/ 1000,
      );
    },
  );
  test('device round trip', () async {
    const device = RadioDevice(
      name: 'Heltec V3',
      firmware: 'v1.19.0',
      nodeName: 'drifty',
      publicKeyHex: 'aa',
      channelSlots: 40,
      contactCap: 350,
      freqKhz: 867200,
      bwHz: 62500,
      sf: 7,
      cr: 5,
      txPowerDbm: 22,
      batteryMv: 4150,
      storageUsedKb: 2,
      storageTotalKb: 1404,
      pathHashMode: 0,
      firmwareVersion: 14,
    );
    await store.saveDevice(device);

    final loaded = await store.loadDevice();
    expect(loaded, isNotNull);
    expect(loaded!.name, 'Heltec V3');
    expect(loaded.contactCap, 350);
    expect(loaded.batteryMv, 4150);
    expect(loaded.storageTotalKb, 1404);
    expect(loaded.firmwareVersion, 14);
  });

  test('a device that was never saved loads as null', () async {
    expect(await store.loadDevice(), isNull);
  });

  test(
    'the Settings tab preference defaults to null and round trips',
    () async {
      expect(await store.loadSettingsTab(), isNull);
      await store.saveSettingsTab(1);
      expect(await store.loadSettingsTab(), 1);
      await store.saveSettingsTab(0);
      expect(await store.loadSettingsTab(), 0);
    },
  );

  test('the last radio round trips and defaults to null', () async {
    expect(await store.loadLastRadio(), isNull);
    await store.saveLastRadio(id: 'AA:BB:CC:DD:EE:FF', name: 'Heltec V3');
    final saved = await store.loadLastRadio();
    expect(saved?.id, 'AA:BB:CC:DD:EE:FF');
    expect(saved?.name, 'Heltec V3');
  });

  test('the hide-previews preference round trips and defaults off', () async {
    expect(await store.loadHidePreviews(), isFalse);
    await store.saveHidePreviews(true);
    expect(await store.loadHidePreviews(), isTrue);
    await store.saveHidePreviews(false);
    expect(await store.loadHidePreviews(), isFalse);
  });

  test(
    'chat text size round trips and missing or corrupt values are Default',
    () async {
      Future<void> write(Object? value) => db.insert('meta', <String, Object?>{
        'key': 'chatTextSize',
        'value': value,
      }, conflictAlgorithm: ConflictAlgorithm.replace);

      expect(await store.loadChatTextSize(), ChatTextSize.defaultSize);
      for (final size in ChatTextSize.values) {
        await store.saveChatTextSize(size);
        expect(await store.loadChatTextSize(), size);
      }

      for (final corrupt in <Object?>['', 'huge', 'small ', '{"size":1}', 42]) {
        await write(corrupt);
        expect(
          await store.loadChatTextSize(),
          ChatTextSize.defaultSize,
          reason: 'stored value $corrupt',
        );
      }
    },
  );

  test('delivery status display round trips and missing or corrupt values are Compact', () async {
    Future<void> write(Object? value) => db.insert('meta', <String, Object?>{
      'key': 'deliveryStatusDisplay',
      'value': value,
    }, conflictAlgorithm: ConflictAlgorithm.replace);

    expect(
      await store.loadDeliveryStatusDisplay(),
      DeliveryStatusDisplay.compact,
    );
    for (final display in DeliveryStatusDisplay.values) {
      await store.saveDeliveryStatusDisplay(display);
      expect(await store.loadDeliveryStatusDisplay(), display);
    }

    for (final corrupt in <Object?>[
      '',
      'huge',
      'compact ',
      'Descriptive',
      '{"display":1}',
      42,
    ]) {
      await write(corrupt);
      expect(
        await store.loadDeliveryStatusDisplay(),
        DeliveryStatusDisplay.compact,
        reason: 'stored value $corrupt',
      );
    }
  });

  test('muted conversations round trip', () async {
    expect(await store.loadMutedThreads(), isEmpty);
    await store.saveMutedThreads(<String>{'contact:abc', 'channel:0'});
    expect(await store.loadMutedThreads(), <String>{
      'contact:abc',
      'channel:0',
    });
  });

  test(
    'mentions-only channels round trip and corrupt values read as empty',
    () async {
      expect(await store.loadMentionsOnlyThreads(), isEmpty);
      await store.saveMentionsOnlyThreads(<String>{'channel:2', 'channel:0'});
      expect(await store.loadMentionsOnlyThreads(), <String>{
        'channel:0',
        'channel:2',
      });
      await db.insert('meta', <String, Object?>{
        'key': 'mentionsOnlyThreads',
        'value': '{"channel:0":true}',
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      expect(await store.loadMentionsOnlyThreads(), isEmpty);
    },
  );

  test('contacts round trip, including the app-only fields', () async {
    final saved = DateTime.fromMillisecondsSinceEpoch(1700000000000);
    final contacts = <ContactView>[
      ContactView(
        id: 'a1',
        name: 'MC C',
        type: ContactType.chat,
        publicKeyHex: 'a1',
        lastAdvert: saved,
        flags: 0x01,
        outPathLen: 0x02,
        outPathHex: 'a1b2',
        lastmod: 123,
        latE6: -100,
        lonE6: 200,
        localName: 'Work',
        advertName: 'MC C',
      ),
      const ContactView(
        id: 'b2',
        name: 'Repeater',
        type: ContactType.repeater,
        publicKeyHex: 'b2',
      ),
    ];
    await store.replaceContacts(contacts);

    final loaded = await store.loadContacts();
    expect(loaded.length, 2);
    final mc = loaded.firstWhere((ContactView c) => c.id == 'a1');
    expect(mc.name, 'MC C');
    expect(mc.type, ContactType.chat);
    expect(mc.favourite, isTrue);
    expect(mc.pathDirect, isTrue);
    expect(mc.hopCount, 2);
    expect(mc.pathHashSize, 1);
    expect(mc.outPathHex, 'a1b2');
    expect(mc.lastmod, 123);
    expect(mc.latE6, -100);
    expect(mc.lonE6, 200);
    expect(mc.lastAdvert, saved);
    expect(mc.localName, 'Work');
    expect(mc.advertName, 'MC C');
    expect(mc.displayName, 'Work');
    expect(
      loaded.firstWhere((ContactView c) => c.id == 'b2').type,
      ContactType.repeater,
    );
    expect(await store.highestContactLastmod(), 123);
  });

  test('channels round trip', () async {
    await store.replaceChannels(<ChatChannelView>[
      const ChatChannelView(id: '0', name: 'Public', hash: 0x0B),
      const ChatChannelView(id: '1', name: 'Ops', hash: 0x4D),
    ]);

    final loaded = await store.loadChannels();
    expect(loaded.length, 2);
    expect(
      loaded.firstWhere((ChatChannelView c) => c.id == '0').name,
      'Public',
    );
  });

  test('the same inbound message inserted twice is stored once', () async {
    final message = ChatMessageView(
      id: 'rx-1',
      text: 'hello',
      isOutbound: false,
      senderName: 'anne',
      time: DateTime.fromMillisecondsSinceEpoch(1700000000000),
    );
    expect(await store.insertMessage('channel:0', message), isTrue);
    expect(await store.insertMessage('channel:0', message), isFalse);

    final threads = await store.loadThreads();
    expect(threads['channel:0']!.length, 1);
    expect(threads['channel:0']!.single.senderName, 'anne');
  });

  test('the same text at a different second is a different message', () async {
    final message = ChatMessageView(
      id: 'rx-1',
      text: 'hello',
      isOutbound: false,
      time: DateTime.fromMillisecondsSinceEpoch(1700000000000),
    );
    final later = ChatMessageView(
      id: 'rx-2',
      text: 'hello',
      isOutbound: false,
      time: DateTime.fromMillisecondsSinceEpoch(1700000003000),
    );
    await store.insertMessage('channel:0', message);
    await store.insertMessage('channel:0', later);
    final threads = await store.loadThreads();
    expect(threads['channel:0']!.length, 2);
  });

  test('identical inbound texts in the same second both survive', () async {
    // A stuck radio clock or two people saying "ok" at once is not proof the
    // frames are the same message. Each drained frame has its own client id.
    for (final id in <String>['in-1-0', 'in-1-1']) {
      expect(
        await store.insertMessage(
          'channel:0',
          ChatMessageView(
            id: id,
            text: 'ok',
            isOutbound: false,
            senderName: 'anne',
            time: DateTime.fromMillisecondsSinceEpoch(1700000000000),
          ),
        ),
        isTrue,
      );
    }
    expect((await store.loadThreads())['channel:0'], hasLength(2));
  });

  test('a room-server message survives a different author prefix', () async {
    for (final (id, prefix) in <(String, String?)>[
      ('in-2-0', 'aa11bb22'),
      ('in-2-1', 'cc33dd44'),
    ]) {
      expect(
        await store.insertMessage(
          'contact:room',
          ChatMessageView(
            id: id,
            text: 'ok',
            isOutbound: false,
            time: DateTime.fromMillisecondsSinceEpoch(1700000000000),
            senderPrefix: prefix,
          ),
        ),
        isTrue,
      );
    }
    expect((await store.loadThreads())['contact:room'], hasLength(2));
  });

  test(
    'outbound acknowledgement by ack tag updates the stored status',
    () async {
      final message = ChatMessageView(
        id: 'local-1',
        text: 'hi',
        isOutbound: true,
        status: MessageStatus.queued,
        time: _fixedTime,
      );
      await store.insertMessage('contact:abc', message, ackTag: 0xAABBCCDD);

      expect(await store.acknowledgeByAck(0x01020304), isFalse);
      expect(await store.acknowledgeByAck(0xAABBCCDD), isTrue);

      final threads = await store.loadThreads();
      final stored = threads['contact:abc']!.single;
      expect(stored.status, MessageStatus.acknowledged);
      expect(stored.isOutbound, isTrue);
      expect(stored.text, 'hi');
    },
  );

  test('status updates by client id, including to failed', () async {
    final message = ChatMessageView(
      id: 'local-2',
      text: 'oops',
      isOutbound: true,
      status: MessageStatus.queued,
      time: _fixedTime,
    );
    await store.insertMessage('contact:abc', message);
    await store.updateMessageStatus('local-2', MessageStatus.failed);
    final threads = await store.loadThreads();
    expect(threads['contact:abc']!.single.status, MessageStatus.failed);
  });

  test('threads come back ordered by time', () async {
    for (final entry in <(int, String)>[
      (3, 'third'),
      (1, 'first'),
      (2, 'second'),
    ]) {
      await store.insertMessage(
        'channel:0',
        ChatMessageView(
          id: 'rx-${entry.$1}',
          text: entry.$2,
          isOutbound: false,
          time: DateTime.fromMillisecondsSinceEpoch(entry.$1 * 1000000),
        ),
      );
    }
    final threads = await store.loadThreads();
    expect(
      threads['channel:0']!.map((ChatMessageView m) => m.text).toList(),
      <String>['first', 'second', 'third'],
    );
  });

  test('a 1970 radio timestamp is shown at receipt time', () async {
    await store.insertMessage(
      'channel:0',
      ChatMessageView(
        id: 'old-clock',
        text: 'OK - Advert sent',
        isOutbound: false,
        time: DateTime.utc(1970),
      ),
    );
    final loaded = (await store.loadThreads())['channel:0']!.single;
    expect(loaded.time.year, greaterThanOrEqualTo(2020));
  });

  test(
    'startup loads the newest page per thread and pages older history',
    () async {
      for (var i = 0; i < 205; i++) {
        await store.insertMessage(
          'channel:0',
          ChatMessageView(
            id: 'in-page-$i',
            text: 'message-$i',
            isOutbound: false,
            time: DateTime.fromMillisecondsSinceEpoch((1700000000 + i) * 1000),
          ),
        );
      }
      final loaded = (await store.loadThreads())['channel:0']!;
      expect(loaded, hasLength(200));
      expect(loaded.first.text, 'message-5');
      expect(loaded.last.text, 'message-204');

      final older = await store.loadOlderMessages('channel:0', loaded.first.id);
      expect(older, hasLength(5));
      expect(older.first.text, 'message-0');
      expect(older.last.text, 'message-4');
    },
  );

  test('full-text search finds a message by a word in its text', () async {
    await store.insertMessage(
      'channel:0',
      ChatMessageView(
        id: 'rx-9',
        text: 'the repeater is loud tonight',
        isOutbound: false,
        time: _fixedTime,
      ),
    );
    final ids = await store.searchMessageIds('repeater');
    expect(ids, <String>['rx-9']);
  });

  test('the retry attempt byte round trips and updates', () async {
    await store.insertMessage(
      'contact:a1',
      ChatMessageView(
        id: 'rx-attempt',
        text: 'try again',
        isOutbound: true,
        time: _fixedTime,
        status: MessageStatus.failed,
        attempt: 2,
      ),
    );
    expect((await store.loadThreads())['contact:a1']!.single.attempt, 2);
    await store.setMessageAttempt('rx-attempt', 3);
    expect((await store.loadThreads())['contact:a1']!.single.attempt, 3);
  });

  test(
    'message RF and delivery metadata round trips; null means not reported',
    () async {
      await store.insertMessage(
        'contact:a1',
        ChatMessageView(
          id: 'meta-1',
          text: 'reported',
          isOutbound: false,
          time: _fixedTime,
          snr: -1.25,
          pathLength: 0x41,
        ),
      );
      await store.insertMessage(
        'contact:a1',
        ChatMessageView(
          id: 'meta-2',
          text: 'old row',
          isOutbound: false,
          time: _fixedTime,
        ),
      );
      await store.insertMessage(
        'contact:a1',
        ChatMessageView(
          id: 'meta-3',
          text: 'acked',
          isOutbound: true,
          status: MessageStatus.queued,
          time: _fixedTime,
        ),
      );
      await store.acknowledgeMessage('meta-3', tripTimeMs: 321);

      final messages = (await store.loadThreads())['contact:a1']!;
      final reported = messages.firstWhere((m) => m.id == 'meta-1');
      expect(reported.snr, -1.25);
      expect(reported.pathLength, 0x41);
      expect(reported.pathHopCount, 1);
      expect(reported.pathHashSize, 2);
      expect(reported.ackTripTimeMs, isNull);

      final old = messages.firstWhere((m) => m.id == 'meta-2');
      expect(old.snr, isNull);
      expect(old.pathLength, isNull);
      expect(old.ackTripTimeMs, isNull);

      final acked = messages.firstWhere((m) => m.id == 'meta-3');
      expect(acked.status, MessageStatus.acknowledged);
      expect(acked.ackTripTimeMs, 321);
      expect(acked.snr, isNull);
      expect(acked.pathLength, isNull);

      await store.acknowledgeMessage('meta-3', tripTimeMs: 0);
      final zeroTrip = (await store.loadThreads())['contact:a1']!.firstWhere(
        (m) => m.id == 'meta-3',
      );
      expect(zeroTrip.ackTripTimeMs, 0);
    },
  );

  test('an unreadable database is preserved beside the fresh one', () async {
    final dir = Directory.systemTemp.createTempSync('meshbase_open_');
    final originalFactory = databaseFactoryOrNull;
    addTearDown(() async {
      databaseFactoryOrNull = originalFactory;
      dir.deleteSync(recursive: true);
    });
    databaseFactory = databaseFactoryFfi;
    await databaseFactoryFfi.setDatabasesPath(dir.path);
    final path = p.join(dir.path, 'meshbase.db');
    File(path).writeAsStringSync('not a sqlite database');

    final opened = await AppStore.open();
    addTearDown(opened.close);

    expect(opened.recoveryBackupPath, isNotNull);
    expect(File(opened.recoveryBackupPath!).readAsStringSync(), isNotEmpty);
    expect(await opened.loadDevice(), isNull);
  });

  test(
    'a database from a newer schema keeps its history on downgrade',
    () async {
      final dir = Directory.systemTemp.createTempSync('meshbase_downgrade_');
      final originalFactory = databaseFactoryOrNull;
      addTearDown(() async {
        databaseFactoryOrNull = originalFactory;
        dir.deleteSync(recursive: true);
      });
      databaseFactory = databaseFactoryFfi;
      await databaseFactoryFfi.setDatabasesPath(dir.path);
      final path = p.join(dir.path, 'meshbase.db');
      final newer = await databaseFactoryFfi.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: AppStore.schemaVersion + 1,
          onCreate: (Database db, int version) => AppStore.createSchema(db),
        ),
      );
      await newer.insert('messages', <String, Object?>{
        'client_id': 'newer-1',
        'thread_key': 'channel:0',
        'direction': 0,
        'text': 'still here',
        'sent_at': 1700000000,
        'received_at': 1700000000,
        'status': 4,
        'dedupe_key': 'newer-dedupe',
      });
      await newer.close();

      final opened = await AppStore.open();
      addTearDown(opened.close);

      expect(opened.recoveryBackupPath, isNull);
      expect(
        (await opened.loadThreads())['channel:0']!.single.text,
        'still here',
      );
    },
  );

  test(
    'switching radios archives the old history before clearing it',
    () async {
      final dir = Directory.systemTemp.createTempSync('meshbase_archive_');
      final originalFactory = databaseFactoryOrNull;
      addTearDown(() async {
        databaseFactoryOrNull = originalFactory;
        dir.deleteSync(recursive: true);
      });
      databaseFactoryOrNull = databaseFactoryFfi;
      final path = p.join(dir.path, 'meshbase.db');
      final db = await databaseFactoryFfi.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: AppStore.schemaVersion,
          onCreate: (Database db, int version) => AppStore.createSchema(db),
        ),
      );
      final fileStore = AppStore(db, databasePath: path);
      await fileStore.insertMessage(
        'channel:0',
        ChatMessageView(
          id: 'old-1',
          text: 'from the old radio',
          isOutbound: false,
          time: _fixedTime,
        ),
      );

      final archive = await fileStore.archiveRadioData('aa' * 32);
      addTearDown(fileStore.close);

      expect(archive, isNotNull);
      expect(File(archive!).existsSync(), isTrue);
      expect(await fileStore.loadThreads(), isEmpty);
      final archived = await databaseFactoryFfi.openDatabase(
        archive,
        options: OpenDatabaseOptions(readOnly: true),
      );
      final messages = await archived.query('messages');
      expect(messages.single['text'], 'from the old radio');
      await archived.close();
    },
  );

  test('message text type and signed sender prefix round trip', () async {
    await store.insertMessage(
      'contact:a1',
      ChatMessageView(
        id: 'rx-1',
        text: 'signed hello',
        isOutbound: false,
        time: _fixedTime,
        txtType: 2,
        senderPrefix: 'a1b2c3d4',
      ),
    );
    final loaded = (await store.loadThreads())['contact:a1']!.single;
    expect(loaded.txtType, 2);
    expect(loaded.senderPrefix, 'a1b2c3d4');
  });

  test(
    'a stored inbound row keeps its receipt time apart from the sender clock',
    () async {
      // A peer-dated future timestamp is stored as the sender clock; the
      // phone's own receipt time is stored separately in received_at.
      final future = DateTime.now().add(const Duration(hours: 23));
      await store.insertMessage(
        'contact:a1',
        ChatMessageView(
          id: 'future-1',
          text: 'claimed tomorrow',
          isOutbound: false,
          time: future,
        ),
      );
      final loaded = (await store.loadThreads())['contact:a1']!.single;
      // sent_at stores whole Unix seconds, so the displayed sender clock is
      // uture truncated to the second.
      expect(future.difference(loaded.time).inMilliseconds, lessThan(1000));
      expect(loaded.receivedAt, isNotNull);
      expect(loaded.receivedAt!.isBefore(future), isTrue);
      expect(
        future.difference(loaded.receivedAt!).inHours,
        greaterThanOrEqualTo(22),
      );
    },
  );

  test('unread counts survive a read mark and a restart', () async {
    await store.insertMessage(
      'channel:0',
      ChatMessageView(
        id: 'in-1',
        text: 'one',
        isOutbound: false,
        time: _fixedTime,
      ),
    );
    expect(await store.loadUnreadCounts(), <String, int>{'channel:0': 1});

    await store.markThreadRead('channel:0');
    expect(await store.loadUnreadCounts(), isEmpty);

    await store.insertMessage(
      'channel:0',
      ChatMessageView(
        id: 'in-2',
        text: 'two',
        isOutbound: false,
        time: _fixedTime.add(const Duration(seconds: 1)),
      ),
    );
    expect(await store.loadUnreadCounts(), <String, int>{'channel:0': 1});

    await store.insertMessage(
      'contact:a1',
      ChatMessageView(
        id: 'out-1',
        text: 'mine',
        isOutbound: true,
        status: MessageStatus.sent,
        time: _fixedTime,
      ),
    );
    expect((await store.loadUnreadCounts())['contact:a1'], isNull);
  });

  test('a v2 database upgrades in place and keeps its rows', () async {
    final dir = Directory.systemTemp.createTempSync('meshbase_migration_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final legacy = await databaseFactoryFfi.openDatabase(
      '${dir.path}/legacy.db',
      options: OpenDatabaseOptions(
        version: 2,
        onCreate: (Database db, int version) async {
          await db.execute(
            'CREATE TABLE channels (id TEXT PRIMARY KEY, name TEXT NOT NULL, '
            'hash INTEGER NOT NULL)',
          );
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
            'CREATE TABLE thread_state (thread_key TEXT PRIMARY KEY, '
            'last_read_id INTEGER NOT NULL DEFAULT 0)',
          );
          await db.execute(
            'CREATE TABLE meta (key TEXT PRIMARY KEY, value TEXT NOT NULL)',
          );
        },
      ),
    );
    await legacy.insert('contacts', <String, Object?>{
      'id': 'a1',
      'name': 'Starred',
      'type': ContactType.chat.index,
      'publicKeyHex': 'a1',
      'lastAdvert': null,
      'pathDirect': 1,
      'hops': null,
      'latE6': null,
      'lonE6': null,
      'favourite': 1,
    });
    await legacy.insert('messages', <String, Object?>{
      'client_id': 'old-1',
      'thread_key': 'contact:a1',
      'direction': 0,
      'text': 'kept',
      'sent_at': 1700000000,
      'received_at': 1700000000,
      'status': 4,
      'ack_tag': null,
      'sender_name': null,
      'dedupe_key': 'k',
    });

    await AppStore.migrate(legacy, 2, AppStore.schemaVersion);

    final upgraded = AppStore(legacy);
    final contact = (await upgraded.loadContacts()).single;
    expect(contact.name, 'Starred');
    expect(contact.favourite, isTrue);
    expect(contact.outPathLen, 0xFF);
    expect(contact.pathUnknown, isTrue);
    expect(contact.localName, '');
    expect(contact.advertName, 'Starred');
    final message = (await upgraded.loadThreads())['contact:a1']!.single;
    expect(message.text, 'kept');
    expect(message.txtType, 0);
    expect(message.senderPrefix, isNull);
    expect(message.attempt, 0);
    expect(message.snr, isNull);
    expect(message.pathLength, isNull);
    expect(message.ackTripTimeMs, isNull);
    await upgraded.close();
  });

  test('a v7 database upgrades to v8 with nullable metadata and keeps old rows null', () async {
    final dir = Directory.systemTemp.createTempSync('meshbase_v7_migration_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final legacy = await databaseFactoryFfi.openDatabase(
      '${dir.path}/legacy.db',
      options: OpenDatabaseOptions(
        version: 7,
        onCreate: (Database db, int version) async {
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
        },
      ),
    );
    await legacy.insert('messages', <String, Object?>{
      'client_id': 'old-meta',
      'thread_key': 'contact:a1',
      'direction': 0,
      'text': 'kept without metadata',
      'sent_at': 1700000000,
      'received_at': 1700000000,
      'status': 4,
      'ack_tag': null,
      'sender_name': null,
      'txt_type': 0,
      'sender_prefix': null,
      'attempt': 0,
      'dedupe_key': 'old-meta-key',
    });

    await AppStore.migrate(legacy, 7, AppStore.schemaVersion);

    final columns = await legacy.rawQuery('PRAGMA table_info(messages)');
    expect(
      columns.map((Map<String, Object?> row) => row['name']),
      containsAll(<String>['snr', 'path_length', 'ack_trip_ms']),
    );
    final upgraded = AppStore(legacy);
    final message = (await upgraded.loadThreads())['contact:a1']!.single;
    expect(message.text, 'kept without metadata');
    expect(message.snr, isNull);
    expect(message.pathLength, isNull);
    expect(message.ackTripTimeMs, isNull);
    await upgraded.close();
  });

  test('map state round trips and missing values return null', () async {
    const state = SavedMapState(
      lat: 12.5,
      lon: 77.25,
      zoom: 14.5,
      visibleKinds: <String>{'chat', 'unknown'},
      maxAgeHours: 168,
      keyPrefixEnabled: true,
      keyPrefix: 'aa11',
    );
    expect(await store.loadMapState(), isNull);
    await store.saveMapState(state);
    final loaded = await store.loadMapState();
    expect(loaded, isNotNull);
    expect(loaded!.lat, 12.5);
    expect(loaded.lon, 77.25);
    expect(loaded.zoom, 14.5);
    expect(loaded.visibleKinds, <String>{'chat', 'unknown'});
    expect(loaded.maxAgeHours, 168);
    expect(loaded.keyPrefixEnabled, isTrue);
    expect(loaded.keyPrefix, 'aa11');
  });

  test('contacts sort preference round trips and defaults to null', () async {
    expect(await store.loadContactsSort(), isNull);
    await store.saveContactsSort('name:asc');
    expect(await store.loadContactsSort(), 'name:asc');
  });

  test(
    'clear all history removes messages and read marks but keeps app data',
    () async {
      final model = testModel();
      await store.replaceContacts(model.contacts);
      await store.replaceChannels(model.channels);
      await store.saveMutedThreads(<String>{'channel:ops'});
      await store.saveMentionsOnlyThreads(<String>{'channel:public'});
      await store.saveContactsSort('name:asc');
      await store.insertMessage(
        'channel:public',
        ChatMessageView(
          id: 'in-clear',
          text: 'clear me',
          isOutbound: false,
          time: DateTime.now(),
        ),
      );
      await store.insertMessage(
        'contact:mc-c',
        ChatMessageView(
          id: 'out-clear',
          text: 'clear me too',
          isOutbound: true,
          time: DateTime.now(),
        ),
      );
      await store.markThreadRead('channel:public');
      expect(await store.loadUnreadCounts(), isEmpty);

      await store.clearAllHistory();

      expect(await store.loadThreads(), isEmpty);
      expect(await store.loadUnreadCounts(), isEmpty);
      final raw = await db.rawQuery('SELECT COUNT(*) AS n FROM thread_state');
      expect(raw.single['n'], 0);
      expect(await store.loadContacts(), hasLength(model.contacts.length));
      expect(await store.loadChannels(), hasLength(model.channels.length));
      expect(await store.loadMutedThreads(), <String>{'channel:ops'});
      expect(await store.loadMentionsOnlyThreads(), <String>{'channel:public'});
      expect(await store.loadContactsSort(), 'name:asc');
    },
  );

  test('clearing one thread also removes its persisted read mark', () async {
    await store.insertMessage(
      'channel:public',
      ChatMessageView(
        id: 'in-thread-clear',
        text: 'hello',
        isOutbound: false,
        time: DateTime.now(),
      ),
    );
    await store.markThreadRead('channel:public');
    await store.clearThread('channel:public');
    expect(await store.loadThreads(), isEmpty);
    final raw = await db.rawQuery('SELECT COUNT(*) AS n FROM thread_state');
    expect(raw.single['n'], 0);
  });

  test(
    'clear all history also deletes radio archives and recovery backups',
    () async {
      final dir = Directory.systemTemp.createTempSync('meshbase_cleardata_');
      final originalOverride = AppStore.databaseDirectoryOverride;
      addTearDown(() async {
        AppStore.databaseDirectoryOverride = originalOverride;
        dir.deleteSync(recursive: true);
      });
      AppStore.databaseDirectoryOverride = dir.path;
      final path = p.join(dir.path, 'meshbase.db');
      final db = await databaseFactoryFfi.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: AppStore.schemaVersion,
          onCreate: (Database db, int version) => AppStore.createSchema(db),
        ),
      );
      final fileStore = AppStore(db, databasePath: path);
      addTearDown(fileStore.close);
      await fileStore.insertMessage(
        'channel:0',
        ChatMessageView(
          id: 'live-1',
          text: 'live history',
          isOutbound: false,
          time: _fixedTime,
        ),
      );

      // A previous radio's archive, as written on a radio swap, and a recovery
      // backup, as written when the database failed to open; both hold
      // plaintext messages.
      final archive = await fileStore.archiveRadioData('aa' * 32);
      expect(archive, isNotNull);
      expect(File(archive!).existsSync(), isTrue);
      final backup = '$path.bak-${DateTime.now().millisecondsSinceEpoch}';
      File(backup).writeAsStringSync('unreadable database backup');
      // Another radio's archive: the 12-digit key prefix and the clock it
      // was archived at.
      File('${dir.path}${p.separator}meshbase-radio-bb0011223344-2.db')
          .writeAsStringSync('another archive');
      // Unrelated files in the same directory are not history and stay.
      final keepDb = File('${dir.path}${p.separator}other.db')
        ..writeAsStringSync('keep');
      final keepText = File('${dir.path}${p.separator}meshbase-radio-note.txt')
        ..writeAsStringSync('keep');
      final keepBak = File('${dir.path}${p.separator}meshbase.db.bak')
        ..writeAsStringSync('keep');
      // A name in the same family but not a file the app writes.
      final keepOdd = File('${dir.path}${p.separator}meshbase-radio-notes.db')
        ..writeAsStringSync('keep');

      await fileStore.clearAllHistory();

      expect(await fileStore.loadThreads(), isEmpty);
      expect(File(archive).existsSync(), isFalse);
      expect(File(backup).existsSync(), isFalse);
      expect(
        File('${dir.path}${p.separator}meshbase-radio-bb0011223344-2.db')
            .existsSync(),
        isFalse,
      );
      expect(keepDb.existsSync(), isTrue);
      expect(keepText.existsSync(), isTrue);
      expect(keepBak.existsSync(), isTrue);
      expect(keepOdd.existsSync(), isTrue);
      expect(File(path).existsSync(), isTrue);
    },
  );

  test('corrupt or unsupported map state falls back to null', () async {
    Future<void> write(String value) => db.insert('meta', <String, Object?>{
      'key': 'mapState',
      'value': value,
    }, conflictAlgorithm: ConflictAlgorithm.replace);

    await write('{not json');
    expect(await store.loadMapState(), isNull);
    await write('[]');
    expect(await store.loadMapState(), isNull);
    await write(
      jsonEncode(<String, Object?>{
        'version': 99,
        'center': <String, double>{'lat': 1, 'lon': 2},
        'zoom': 12,
        'filters': <String, Object?>{
          'visibleKinds': <String>['chat'],
          'maxAgeHours': 0,
        },
      }),
    );
    expect(await store.loadMapState(), isNull);
    await write(
      jsonEncode(<String, Object?>{
        'version': 1,
        'center': <String, double>{'lat': 95, 'lon': 2},
        'zoom': 12,
        'filters': <String, Object?>{
          'visibleKinds': <String>['chat'],
          'maxAgeHours': 0,
        },
      }),
    );
    expect(await store.loadMapState(), isNull);
    await write(
      jsonEncode(<String, Object?>{
        'version': 1,
        'center': <String, double>{'lat': 1, 'lon': 2},
        'zoom': 99,
        'filters': <String, Object?>{
          'visibleKinds': <String>[],
          'maxAgeHours': 0,
        },
      }),
    );
    expect(await store.loadMapState(), isNull);
  });
}

final DateTime _fixedTime = DateTime.fromMillisecondsSinceEpoch(1700000000000);
