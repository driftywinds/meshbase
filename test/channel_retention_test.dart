import 'package:flutter_test/flutter_test.dart';
import 'package:meshbase/core/app_model.dart';
import 'package:meshbase/core/app_store.dart';

import 'package:meshbase/core/chat_message.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  late Database db;
  late AppStore store;
  setUp(() async {
    db = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, _) => AppStore.createSchema(db),
      ),
    );
    store = AppStore(db);
  });
  tearDown(() => store.close());

  const channel = ChatChannelView(id: '1', name: 'Ops', hash: 3);
  final now = DateTime.utc(2026, 12, 21);
  Future<void> add(
    String id,
    int age, {
    String key = 'channel:1',
    MessageStatus? status,
  }) async {
    await store.insertMessage(
      key,
      ChatMessageView(
        id: id,
        text: id,
        time: DateTime.utc(2000),
        isOutbound: status != null,
        status: status,
      ),
      receivedAt: now.subtract(Duration(days: age)),
    );
  }

  test('retention is opt-in, scoped, validated and reversible', () async {
    await store.replaceChannels([channel]);
    await add('old', 31);
    expect(await store.expireChannelHistory(now: now), 0);
    await expectLater(
      store.setChannelRetention(channel, -1),
      throwsArgumentError,
    );
    await store.setChannelRetention(channel, 30);
    expect(await store.channelRetention(channel), 30);
    const replacement = ChatChannelView(id: '1', name: 'Other', hash: 3);
    await store.replaceChannels([replacement]);
    expect(await store.channelRetention(replacement), 0);
    expect(await store.expireChannelHistory(now: now), 0);
    await store.setChannelRetention(channel, 0);
    expect(await store.channelRetention(channel), 0);
  });

  test('expiry uses receipt time, preserves saved and active sends, and rebases unread', () async {
    await store.replaceChannels([channel]);
    await store.setChannelRetention(channel, 7);
    await add('expired', 8);
    await add('saved', 9);
    await store.library.toggleStar(channel.key, 'saved');
    await add('edge', 7);
    await add('recent', 2);
    await add('queued', 10, status: MessageStatus.queued);
    await add('sending', 10, status: MessageStatus.sending);
    await add('sent', 10, status: MessageStatus.sent);
    await add('direct', 90, key: 'contact:a');
    await add('another', 90, key: 'channel:2');
    expect(await store.expireChannelHistory(now: now), 2);
    final state = await store.loadUnreadState();
    expect(state.counts, {'channel:1': 3, 'contact:a': 1, 'channel:2': 1});
    expect(state.boundaries[channel.key], 'saved');
    expect(
      (await store.loadThreads())[channel.key]!.map((m) => m.id),
      unorderedEquals(['saved', 'edge', 'recent', 'queued', 'sending']),
    );
    expect(await store.expireChannelHistory(now: now), 0);
  });
  test(
    'empty history drops stale read state and does not delete drafts',
    () async {
      await store.replaceChannels([channel]);
      await store.setChannelRetention(channel, 7);
      await add('expired', 8);
      await db.insert('thread_state', {
        'thread_key': channel.key,
        'last_read_id': 1,
      });
      await db.insert('meta', {
        'key': 'chat/channel:1/draft',
        'value': 'pending',
      });
      expect(await store.expireChannelHistory(now: now), 1);
      expect(await db.query('thread_state'), isEmpty);
      expect(
        await db.query('meta', where: "key = 'chat/channel:1/draft'"),
        isNotEmpty,
      );
      await add('fresh', 0);
      expect((await store.loadUnreadState()).boundaries[channel.key], 'fresh');
    },
  );
  test(
    'expiry includes only old hidden messages in the chosen channel',
    () async {
      await store.replaceChannels([channel]);
      await store.setChannelRetention(channel, 7);
      for (final (key, id, age) in [
        ('channel:1', 'old', 8),
        ('channel:1', 'new', 1),
        ('channel:10', 'other', 8),
        ('contact:1', 'dm', 9),
      ]) {
        await store.hideInbound(
          key,
          ChatMessageView(id: id, text: id, isOutbound: false, time: now),
          'filtered',
          now.subtract(Duration(days: age)),
        );
      }
      expect(await store.expireChannelHistory(now: now), 1);
      expect(
        (await store.hiddenMessages()).map((m) => m.message.id),
        unorderedEquals(['new', 'other', 'dm']),
      );
    },
  );
}
