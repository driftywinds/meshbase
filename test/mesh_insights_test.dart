import 'package:flutter_test/flutter_test.dart';
import 'package:meshbase/core/app_store.dart';
import 'package:meshbase/core/chat_message.dart';
import 'package:meshbase/core/mesh_insights.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  late AppStore store;
  final now = DateTime(2026, 1, 31, 12);
  test('health separates incoming activity from uncertain delivery', () {
    final data = MeshInsights();
    for (final status in MessageStatus.values) {
      data.record(
        at: now,
        now: now,
        outgoing: true,
        direct: true,
        status: status,
        attempt: 0,
      );
    }
    expect(data.unconfirmed, 1);
    expect(data.receivedInLastDay(now), isFalse);
    data.record(
      at: now,
      now: now,
      outgoing: false,
      direct: false,
      status: null,
      attempt: 0,
    );
    expect(data.receivedInLastDay(now), isTrue);
    expect(data.receivedInLastDay(now.add(const Duration(hours: 24))), isFalse);
    expect(
      data.receivedInLastDay(now.subtract(const Duration(seconds: 1))),
      isFalse,
    );
  });
  setUp(() async {
    final db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    await AppStore.createSchema(db);
    store = AppStore(db);
  });
  tearDown(() => store.close());
  test(
    'history uses phone receipt time, exact contact and disjoint weeks',
    () async {
      for (final day in [0, 6, 7, 13, 14, -1]) {
        await store.insertMessage(
          'contact:a',
          ChatMessageView(
            id: '$day',
            text: 'x',
            isOutbound: false,
            time: now.add(const Duration(days: 1)),
          ),
          receivedAt: now.subtract(Duration(days: day)),
        );
      }
      for (final key in ['cli:a', 'contact:ab', 'channel:1']) {
        await store.insertMessage(
          key,
          ChatMessageView(id: key, text: 'x', isOutbound: false, time: now),
          receivedAt: now,
        );
      }
      final a = await store.insights(now, contactKey: 'contact:a');
      expect(a.received, 2);
      expect(a.previousReceived, 2);
      expect(a.lastReceipt, now);
      expect(a.hourly[12], 2);
      expect((await store.insights(now)).received, 4);
      expect(a.medianMs, isNull);
    },
  );
  test('direct outcomes exclude queues and channels, count retries once and use measured trips only', () async {
    var i = 0;
    for (final status in [
      MessageStatus.sent,
      MessageStatus.queued,
      MessageStatus.failed,
      ...List.filled(3, MessageStatus.acknowledged),
      MessageStatus.unconfirmed,
      MessageStatus.sending,
      MessageStatus.localFailure,
      MessageStatus.rejected,
      MessageStatus.expired,
      MessageStatus.cancelled,
    ]) {
      for (final key in ['contact:a', 'channel:1']) {
        await store.insertMessage(
          key,
          ChatMessageView(
            id: '$key$i',
            text: 'x',
            time: now,
            isOutbound: true,
            status: status,
            attempt: i == 3 ? 1 : 0,
            ackTripTimeMs: i == 3
                ? 201
                : i == 4
                ? 100
                : null,
          ),
        );
      }
      i++;
    }
    final all = await store.insights(now);
    expect(all.pending, 2);
    expect(all.submitted, 6);
    expect(all.acknowledged, 3);
    expect(all.retried, 1);
    expect(all.retryAcks, 1);
    expect(all.timed, 2);
    expect(all.medianMs, 150.5);
  });
}
