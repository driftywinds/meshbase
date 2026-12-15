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
        onCreate: (Database db, int version) => AppStore.createSchema(db),
      ),
    );
    store = AppStore(db);
  });

  tearDown(() async {
    await store.close();
  });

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
    );
    await store.saveDevice(device);

    final loaded = await store.loadDevice();
    expect(loaded, isNotNull);
    expect(loaded!.name, 'Heltec V3');
    expect(loaded.contactCap, 350);
    expect(loaded.batteryMv, 4150);
    expect(loaded.storageTotalKb, 1404);
  });

  test('a device that was never saved loads as null', () async {
    expect(await store.loadDevice(), isNull);
  });

  test('the last radio round trips and defaults to null', () async {
    expect(await store.loadLastRadio(), isNull);
    await store.saveLastRadio(id: 'AA:BB:CC:DD:EE:FF', name: 'Heltec V3');
    final saved = await store.loadLastRadio();
    expect(saved?.id, 'AA:BB:CC:DD:EE:FF');
    expect(saved?.name, 'Heltec V3');
  });

  test('contacts round trip, including the app-only fields', () async {
    final saved = DateTime.fromMillisecondsSinceEpoch(1700000000000);
    final contacts = <ContactView>[
      ContactView(
        id: 'a1',
        name: 'MC C',
        type: ContactType.chat,
        publicKeyHex: 'a1',
        lastAdvert: saved,
        pathDirect: false,
        hops: 2,
        latE6: -100,
        lonE6: 200,
        favourite: true,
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
    expect(mc.pathDirect, isFalse);
    expect(mc.hops, 2);
    expect(mc.latE6, -100);
    expect(mc.lonE6, 200);
    expect(mc.lastAdvert, saved);
    expect(
      loaded.firstWhere((ContactView c) => c.id == 'b2').type,
      ContactType.repeater,
    );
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
}

final DateTime _fixedTime = DateTime.fromMillisecondsSinceEpoch(1700000000000);
