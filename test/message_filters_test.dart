import 'package:flutter_test/flutter_test.dart';
import 'package:meshbase/core/app_store.dart';
import 'package:meshbase/core/chat_message.dart';
import 'package:meshbase/core/message_filters.dart';
import 'package:meshbase/core/radio/radio_controller.dart';
import 'package:meshcore_protocol/meshcore_protocol.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'fixtures.dart';
import 'radio_controller_test.dart' show scriptedTransport, channelMessageFrame;

ChatMessageView incoming({
  String? sender,
  String text = 'hello',
  bool outbound = false,
}) => ChatMessageView(
  id: 'one',
  text: text,
  isOutbound: outbound,
  senderName: sender,
  time: DateTime(2026),
);

void main() {
  sqfliteFfiInit();
  test('filters handshake and live drain before previews and supports atomic restore, discard and clear', () async {
    final db = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: AppStore.schemaVersion,
        onCreate: (db, _) => AppStore.createSchema(db),
      ),
    );
    await AppStore(db).saveFilters(MessageFilters(names: {'anne'}));
    final store = AppStore(db);
    addTearDown(store.close);
    final model = testModel();
    final alerts = <String>[];
    final controller = RadioController(
      model,
      store: store,
      onInboundNotification: (_, _, body) => alerts.add(body),
    );
    final radio = scriptedTransport(channelText: 'anne: ok');
    await controller.attach(radio);
    addTearDown(controller.disconnect);
    var sent = false;
    radio.onSend = (frame) {
      radio.emit(
        sent ? [PacketCode.noMoreMsgs] : channelMessageFrame('anne: test'),
      );
      sent = true;
    };
    await controller.refreshMessages();
    expect(alerts, isEmpty);
    expect(model.threadKeys, isEmpty);
    expect(await store.loadUnreadCounts(), isEmpty);
    expect(await store.loadThreads(), isEmpty);
    final hidden = await store.hiddenMessages();
    expect(hidden.map((e) => e.message.text), ['test', 'ok']);
    expect(await store.resolveHidden(hidden.first, restore: true), isTrue);
    expect(await store.resolveHidden(hidden.first, restore: true), isFalse);
    final restored = (await store.loadThreads())['channel:0']!.single;
    expect(restored.text, 'test');
    expect(restored.wireTimestamp, isNotNull);
    expect(restored.wireTimestamp, hidden.first.message.wireTimestamp);
    expect(await store.resolveHidden(hidden.last, restore: false), isTrue);
    expect(await store.hiddenMessages(), isEmpty);
    await store.hideInbound(
      'contact:1',
      incoming(),
      'Blocked contact',
      DateTime.now(),
    );
    await store.clearThread('contact:1');
    expect(await store.hiddenMessages(), isEmpty);
    await store.hideInbound(
      'contact:1',
      incoming(),
      'Blocked contact',
      DateTime.now(),
    );
    await store.clearAllHistory();
    expect(await store.hiddenMessages(), isEmpty);
    expect((await store.loadFilters()).names, {'anne'});
    expect(alerts, isEmpty);
    await store.saveFilters(MessageFilters());
    sent = false;
    await controller.refreshMessages();
    expect(alerts.single, contains('test'));
  });
  test('channel phrases are literal and repeats require same channel, name and receipt window', () {
    final rules = MessageFilters.decode(
      MessageFilters(phrases: {'a.b'}, repeats: true).encode(),
    );
    expect(rules.reason('contact:abc', incoming(text: 'A.B')), isNull);
    expect(
      rules.reason('channel:0', incoming(text: 'A.B!')),
      'Filtered phrase',
    );
    String? check(String key, String name, int minute) => rules.reason(
      key,
      incoming(text: 'axb', sender: name),
      receivedAt: DateTime(2026, 1, 1, 1, minute),
    );
    expect(check('channel:0', 'Alice', 0), isNull);
    expect(check('channel:1', 'Alice', 0), isNull);
    expect(check('channel:1', 'Bob', 0), isNull);
    expect(check('channel:0', 'Alice', 0), 'Repeated message');
    expect(check('channel:0', 'Alice', 1), isNull);
  });
  test('blocks contact threads and claimed channel names separately', () {
    final rules = MessageFilters.decode(
      MessageFilters(
        contacts: {'contact:abc': 'Alpha'},
        names: {'bob'},
      ).encode(),
    );
    expect(rules.reason('contact:abc', incoming()), 'Blocked contact');
    expect(rules.reason('cli:abc', incoming()), isNull);
    expect(rules.reason('channel:1', incoming(sender: 'Alpha')), isNull);
    expect(
      rules.reason('channel:1', incoming(sender: ' BOB ')),
      'Blocked channel name',
    );
    expect(rules.reason('channel:1', incoming(sender: 'Bobcat')), isNull);
    expect(rules.reason('contact:abc', incoming(outbound: true)), isNull);
  });
}
