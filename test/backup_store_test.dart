import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:meshbase/core/app_store.dart';
import 'package:meshbase/core/backup_store.dart';
import 'package:meshbase/core/chat_message.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'fixtures.dart';

void main() {
  sqfliteFfiInit();
  final device = testModel().device!;
  final key = device.publicKeyHex;
  late Database db;
  late AppStore store;
  setUp(() async {
    db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    await AppStore.createSchema(db);
    store = AppStore(db);
    await store.saveDevice(device);
  });
  tearDown(() async => store.close());
  test(
    'sensor restore skips existing histories and validates new payloads',
    () async {
      final bytes = Uint8List.fromList([
        1,
        103,
        0x02,
        0x26,
      ]); // telemetry_history_test.dart
      await store.recordTelemetry(key, 'local', 100, bytes);
      final data = {
        'radio': key,
        'telemetry': [
          ['local', 1, base64Encode(bytes)],
          ['new', 2, base64Encode(bytes)],
        ],
      };
      await store.backups.restore(key, data, {BackupSection.telemetry});
      expect(
        (await store.loadTelemetry(
          key,
          'local',
        )).single.time.millisecondsSinceEpoch,
        100,
      );
      expect(await store.loadTelemetry(key, 'new'), hasLength(1));
      await expectLater(
        store.backups.restore(
          key,
          {
            'radio': key,
            'telemetry': [
              ['bad', 3, ''],
            ],
          },
          {BackupSection.telemetry},
        ),
        throwsFormatException,
      );
    },
  );
  test(
    'restore merges selected sections without ever reviving an outbox or CLI',
    () async {
      await store.upsertContact(testModel().contacts.first);
      for (final k in ['contact:abc', 'cli:def']) {
        await store.insertMessage(
          k,
          ChatMessageView(
            id: k,
            text: k,
            time: DateTime.now(),
            isOutbound: true,
            status: MessageStatus.queued,
          ),
        );
      }
      await db.insert('meta', {'key': 'lastRadio', 'value': 'private target'});
      await db.insert('meta', {'key': 'themeMode', 'value': 'dark'});
      final data = jsonDecode(
        jsonEncode(
          await store.backups.export(key, BackupSection.values.toSet()),
        ),
      ) as Map<String, dynamic>;
      expect(jsonEncode(data), isNot(contains('cli:def')));
      expect(jsonEncode(data), isNot(contains('private target')));
      await db.delete('messages');
      await db.delete('contacts');
      await db.delete('meta', where: "key='themeMode'");
      await store.backups.restore(key, data, {BackupSection.chats});
      expect(
        (await db.query('messages')).single['status'],
        AppStore.statusToInt(MessageStatus.cancelled),
      );
      expect(await store.directory.load(key), isEmpty);
      await store.backups.restore(key, data, BackupSection.values.toSet());
      expect(await db.query('messages'), hasLength(1));
      expect(await store.directory.load(key), hasLength(1));
      expect(await db.query('contacts'), isEmpty);
      expect(
        (await db.query('meta', where: "key='themeMode'")).single['value'],
        'dark',
      );
    },
  );
  test(
    'wrong radio and malformed sections leave local state untouched',
    () async {
      await expectLater(
        store.backups.restore(key, {'radio': 'bad'}, {}),
        throwsFormatException,
      );
      await expectLater(
        store.backups.restore(
          key,
          {
            'radio': key,
            'settings': {'themeMode': 'dark'},
            'directory': {'key': 'invalid'},
          },
          {BackupSection.settings, BackupSection.directory},
        ),
        throwsFormatException,
      );
      expect(await db.query('meta', where: "key='themeMode'"), isEmpty);
    },
  );
}
