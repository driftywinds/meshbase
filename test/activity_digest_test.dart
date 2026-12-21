import 'package:flutter_test/flutter_test.dart';
import 'package:meshbase/core/app_store.dart';
import 'package:meshbase/core/chat_message.dart';
import 'package:meshbase/core/notifications/activity_digest.dart';
import 'package:meshbase/core/notifications/alert_rules.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  test(
    'complete calendar weeks cross year boundaries and quiet hours defer',
    () {
      final now = DateTime(2027, 1, 4, 10);
      final period = DigestPeriod.previous(now, weekly: true);
      expect(period.start, DateTime(2026, 12, 28));
      expect(period.end, DateTime(2027, 1, 4));
      final rules = AlertRules()
        ..digest = 'week'
        ..enabled.add('quiet')
        ..start = 22
        ..end = 11;
      expect(AlertRules.parse(rules.encode()).digest, 'week');
      expect(ActivityDigest().next(now, rules), DateTime(2027, 1, 4, 11));
      expect(AlertRules().digest, 'off');
    },
  );
  test('activity counts use receipt time, skip muted, CLI and unsent rows, and claim once', () async {
    final db = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: AppStore.schemaVersion,
        onCreate: (db, _) => AppStore.createSchema(db),
      ),
    );
    final store = AppStore(db);
    addTearDown(store.close);
    final begin = DateTime(2026, 12, 20);
    final end = DateTime(2026, 12, 21);
    var id = 0;
    Future<void> add(
      String thread, {
      MessageStatus? status,
      DateTime? received,
    }) async {
      await store.insertMessage(
        thread,
        ChatMessageView(
          id: '${id++}',
          text: 'example',
          time: begin,
          isOutbound: status != null,
          status: status,
        ),
        receivedAt: received ?? begin,
      );
    }

    await add('channel:0');
    await add('channel:0', received: end);
    await add('contact:a', status: MessageStatus.acknowledged);
    await add('contact:a', status: MessageStatus.unconfirmed);
    await add('contact:b');
    await add('cli:a');
    final results = await Future.wait([
      for (var i = 0; i < 2; i++)
        store.claimDigest('day', begin, end, (key) => key == 'contact:b'),
    ]);
    expect(results, unorderedEquals([(1, 1), null]));
    expect(await store.claimDigest('week', begin, end, (_) => true), (0, 0));
  });
}
