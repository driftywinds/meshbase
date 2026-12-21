import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:meshbase/core/app_store.dart';
import 'package:meshbase/core/backup_store.dart';
import 'package:meshbase/core/chat_message.dart';
import 'package:meshbase/core/mesh_insights.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  test('evidence gates are independent and extremes never imply certainty', () {
    double? probability({
      int parts = 10,
      int acks = 0,
      int hours = 24,
      int age = 72,
    }) => AckEstimate(
      parts: parts,
      acks: acks,
      span: Duration(hours: hours),
      age: Duration(hours: age),
    ).probability;
    expect(probability(parts: 9), isNull);
    expect(probability(hours: 23), isNull);
    expect(probability(age: 73), isNull);
    expect(probability(), 1 / 12);
    expect(probability(acks: 10), 11 / 12);
  });
  final now = DateTime.utc(2026, 12, 20, 12);
  const thread = 'contact:010203040506';
  late AppStore store;
  late Database db;
  var serial = 0;
  setUp(() async {
    db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    await AppStore.createSchema(db);
    store = AppStore(db);
  });
  tearDown(() => store.close());

  Future<String> send(
    MessageStatus status, {
    String key = thread,
    int? tag = 123,
    int attempt = 0,
    bool outbound = true,
    Duration age = Duration.zero,
    DateTime? created,
  }) async {
    final id = 'part-${serial++}';
    await store.insertMessage(
      key,
      ChatMessageView(
        id: id,
        text: 'part',
        isOutbound: outbound,
        status: status,
        time: created ?? now,
        wireTimestamp: now.subtract(age).millisecondsSinceEpoch ~/ 1000,
        attempt: attempt,
      ),
      ackTag: tag,
    );
    return id;
  }

  Future<AckEstimate?> read([String? key = thread]) async =>
      (await store.insights(now, contactKey: key)).estimate;
  const ack = MessageStatus.acknowledged, missed = MessageStatus.unconfirmed;

  test('off by default, local to the exact thread, reversible', () async {
    await send(ack);
    expect(await read(), isNull);
    await store.setAckEstimates(true);
    expect((await read())!.parts, 1);
    expect((await read('${thread}0'))!.parts, 0);
    expect(await read(null), isNull);
    for (final key in ['channel:1', 'cli:010203040506']) {
      await send(ack, key: key);
      expect(await read(key), isNull);
    }
    await store.setAckEstimates(false);
    expect(await read(), isNull);
  });

  test(
    'counts only resolved tagged outbound parts in the wire-time window',
    () async {
      await store.setAckEstimates(true);
      for (final status in MessageStatus.values) {
        await send(status);
        await send(status, tag: null);
        await send(status, tag: 0);
        await send(status, attempt: 1);
        await send(status, outbound: false);
        await send(status, age: const Duration(days: 7));
        await send(status, age: const Duration(seconds: -1));
      }
      await send(
        ack,
        created: now.subtract(const Duration(days: 20)),
        age: const Duration(days: 6, hours: 23, minutes: 59, seconds: 59),
      );
      final sample = (await read())!;
      expect(sample.parts, 3);
      expect(sample.acks, 2);
      expect(sample.probability, isNull);
    },
  );

  test(
    'gates small, burst-only and stale samples, updates on late ACK and clear',
    () async {
      await store.setAckEstimates(true);
      for (var i = 0; i < 8; i++) {
        await send(ack);
      }
      final id = await send(missed);
      expect((await read())!.probability, isNull);
      await send(missed, age: const Duration(hours: 24));
      expect((await read())!.probability, .75);
      await store.acknowledgeMessage(id, tripTimeMs: 900);
      expect((await read())!.probability, 10 / 12);
      await store.clearThread(thread);
      expect((await read())!.parts, 0);
      for (var i = 0; i < 10; i++) {
        await send(ack, age: const Duration(hours: 73));
      }
      expect((await read())!.probability, isNull);
      await send(ack, age: const Duration(hours: 97));
      expect((await read())!.probability, isNull);
      await send(ack, age: const Duration(hours: 72));
      expect((await read())!.probability, 13 / 14);
    },
  );

  test(
    'backup restores neither acknowledgements nor misses as evidence',
    () async {
      final owner = 'ab' * 32;
      await db.insert('meta', {
        'key': 'device',
        'value': jsonEncode({'publicKeyHex': owner}),
      });
      await store.setAckEstimates(true);
      await send(ack);
      await send(missed);
      final backups = BackupStore(db);
      const sections = {BackupSection.chats};
      final data = await backups.export(owner, sections);
      await store.clearThread(thread);
      await backups.restore(owner, data, sections);
      final summary = await store.insights(now, contactKey: thread);
      expect(summary.submitted, 2);
      expect(summary.estimate!.parts, 0);
    },
  );
}
