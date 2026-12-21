import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:meshbase/core/app_model.dart';
import 'package:meshbase/core/app_store.dart';
import 'package:meshbase/core/chat_message.dart';
import 'package:meshbase/core/radio/radio_controller.dart';
import 'package:meshcore_protocol/meshcore_protocol.dart';
import 'package:meshcore_protocol/testing.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'radio_controller_test.dart' show scriptedTransport;

List<int> le32(int value) => <int>[
  value & 0xFF,
  (value >> 8) & 0xFF,
  (value >> 16) & 0xFF,
  (value >> 24) & 0xFF,
];

void main() {
  sqfliteFfiInit();
  test('multipart persists once in order, then drains on reconnect', () async {
    final db = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: AppStore.schemaVersion,
        onCreate: (Database db, int version) => AppStore.createSchema(db),
      ),
    );
    final store = AppStore(db);
    final model = AppModel();
    final controller = RadioController(model, store: store);
    addTearDown(store.close);
    addTearDown(() => controller.disconnect());
    const key = 'channel:0';
    const parts = ['[1/2] first', '[2/2] second'];
    await controller.enqueueMultipart(key, parts);
    final saved = (await store.loadThreads())[key]!;
    expect(saved.map((m) => m.text), parts);
    expect(saved.map((m) => m.id).toSet(), hasLength(2));
    expect(saved.every((m) => m.status == MessageStatus.queued), isTrue);
    final transport = scriptedTransport();
    final base = transport.onSend!;
    transport.onSend = (Uint8List frame) {
      if (frame[0] == Command.sendChannelTextMessage) {
        transport.emit(<int>[0]);
      } else {
        base(frame);
      }
    };
    await controller.attach(transport);
    final frames = transport.sent.where(
      (f) => f[0] == Command.sendChannelTextMessage,
    );
    expect(frames, hasLength(2));
    expect(frames.map((f) => String.fromCharCodes(f).split(']').last), [
      ' first',
      ' second',
    ]);
    expect(
      (await store.loadThreads())[key]!
          .where((m) => parts.contains(m.text))
          .map((m) => m.status),
      [MessageStatus.sent, MessageStatus.sent],
    );
  });

  test('failure writing a later part rolls back the entire draft', () async {
    final db = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: AppStore.schemaVersion,
        onCreate: (db, _) => AppStore.createSchema(db),
      ),
    );
    final store = AppStore(db);
    addTearDown(store.close);
    final model = AppModel();
    final controller = RadioController(model, store: store);
    await db.execute(
      "CREATE TRIGGER stop_second BEFORE INSERT ON messages WHEN NEW.text = '[2/2] two' BEGIN SELECT RAISE(ABORT,'full'); END",
    );
    await expectLater(
      controller.enqueueMultipart('contact:010203040506', [
        '[1/2] one',
        '[2/2] two',
      ]),
      throwsA(isA<DatabaseException>()),
    );
    expect(await store.loadThreads(), isEmpty);
    expect(model.queuedCount, 0);
  });

  test('a dropped link reconnects and becomes connected again', () async {
    final model = AppModel();
    var connects = 0;
    final controller = RadioController(
      model,
      reconnect: (String id) async {
        connects++;
        return scriptedTransport();
      },
      reconnectDelay: (int attempt) => const Duration(milliseconds: 5),
    );
    await controller.rememberRadio(id: 'AA:BB', name: 'radio');
    final first = scriptedTransport();
    await controller.attach(first);
    expect(model.connection, RadioConnection.connected);

    await first.close();
    await Future<void>.delayed(const Duration(milliseconds: 60));

    expect(connects, 1);
    expect(model.connection, RadioConnection.connected);
    await controller.disconnect();
  });

  test('an explicit disconnect is not undone by auto-reconnect', () async {
    final model = AppModel();
    var connects = 0;
    final controller = RadioController(
      model,
      reconnect: (String id) async {
        connects++;
        return scriptedTransport();
      },
      reconnectDelay: (int attempt) => const Duration(milliseconds: 5),
    );
    await controller.rememberRadio(id: 'AA:BB', name: 'radio');
    await controller.attach(scriptedTransport());
    await controller.disconnect();
    await Future<void>.delayed(const Duration(milliseconds: 60));

    expect(connects, 0);
    expect(model.connection, RadioConnection.disconnected);
  });

  test('failed reconnect attempts back off and then succeed', () async {
    final model = AppModel();
    var connects = 0;
    final controller = RadioController(
      model,
      reconnect: (String id) async {
        connects++;
        if (connects < 3) throw StateError('radio asleep');
        return scriptedTransport();
      },
      reconnectDelay: (int attempt) => const Duration(milliseconds: 5),
    );
    await controller.rememberRadio(id: 'AA:BB', name: 'radio');
    final first = scriptedTransport();
    await controller.attach(first);
    await first.close();
    await Future<void>.delayed(const Duration(milliseconds: 150));

    expect(connects, 3);
    expect(model.connection, RadioConnection.connected);
    await controller.disconnect();
  });

  test(
    'a late reconnect result is closed instead of leaking the radio',
    () async {
      final model = AppModel();
      final lateRadio = FakeTransport();
      var lateClosed = false;
      lateRadio.inbound.listen((_) {}, onDone: () => lateClosed = true);
      final controller = RadioController(
        model,
        reconnect: (String id) async {
          await Future<void>.delayed(const Duration(milliseconds: 60));
          return lateRadio;
        },
        reconnectTimeout: const Duration(milliseconds: 20),
        reconnectDelay: (int attempt) => attempt == 0
            ? const Duration(milliseconds: 1)
            : const Duration(hours: 1),
      );
      await controller.rememberRadio(id: 'AA:BB', name: 'radio');
      final first = scriptedTransport();
      await controller.attach(first);
      await first.close();
      await Future<void>.delayed(const Duration(milliseconds: 130));

      expect(lateClosed, isTrue);
      expect(model.connection, RadioConnection.disconnected);
      await controller.disconnect();
    },
  );

  test('a scheduled reconnect exposes its countdown and Connect now', () async {
    final model = AppModel();
    final controller = RadioController(
      model,
      reconnect: (String id) async => scriptedTransport(),
      reconnectDelay: (int attempt) => attempt == 0
          ? const Duration(seconds: 5)
          : const Duration(milliseconds: 1),
    );
    await controller.rememberRadio(id: 'AA:BB', name: 'radio');
    final first = scriptedTransport();
    await controller.attach(first);
    await first.close();
    await Future<void>.delayed(const Duration(milliseconds: 50));

    expect(model.reconnectSeconds, 5);
    await controller.reconnectNow();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(model.connection, RadioConnection.connected);
    expect(model.reconnectSeconds, isNull);
    await controller.disconnect();
  });

  test('queued direct messages are sent when the link comes up', () async {
    final db = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: AppStore.schemaVersion,
        onCreate: (Database db, int version) => AppStore.createSchema(db),
      ),
    );
    final store = AppStore(db);
    await store.insertMessage(
      'contact:010203040506',
      ChatMessageView(
        id: 'queued-1',
        text: 'sent while offline',
        isOutbound: true,
        time: DateTime.now().subtract(const Duration(minutes: 1)),
        status: MessageStatus.queued,
      ),
    );
    final model = AppModel();
    final controller = RadioController(model, store: store);
    final transport = scriptedTransport();
    final base = transport.onSend!;
    transport.onSend = (Uint8List frame) {
      if (frame[0] == Command.sendTextMessage) {
        transport.emit(<int>[0x06, 0, ...le32(0x99), ...le32(1000)]);
      } else {
        base(frame);
      }
    };
    await controller.attach(transport);

    expect(
      transport.sent.where((List<int> f) => f[0] == Command.sendTextMessage),
      hasLength(1),
    );
    expect(
      model.messagesFor('contact:010203040506').single.status,
      MessageStatus.sent,
    );
    expect(
      model.messagesFor('contact:010203040506').single.ackTripTimeMs,
      isNull,
    );
    await controller.disconnect();
    await store.close();
  });

  test('a message composed offline is persisted and sent on connect', () async {
    final db = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: AppStore.schemaVersion,
        onCreate: (Database db, int version) => AppStore.createSchema(db),
      ),
    );
    final store = AppStore(db);
    final model = AppModel();
    final controller = RadioController(model, store: store);
    await controller.enqueueMessage('contact:010203040506', 'offline hello');
    expect(
      (await store.loadThreads())['contact:010203040506']!.single.status,
      MessageStatus.queued,
    );

    final transport = scriptedTransport();
    final base = transport.onSend!;
    transport.onSend = (Uint8List frame) {
      if (frame[0] == Command.sendTextMessage) {
        transport.emit(<int>[0x06, 0, ...le32(0x55), ...le32(1000)]);
      } else {
        base(frame);
      }
    };
    await controller.attach(transport);

    expect(
      transport.sent.where((Uint8List f) => f[0] == Command.sendTextMessage),
      hasLength(1),
    );
    expect(
      model.messagesFor('contact:010203040506').single.status,
      MessageStatus.sent,
    );
    expect(
      model.messagesFor('contact:010203040506').single.status,
      isNot(MessageStatus.acknowledged),
    );
    expect(
      model.messagesFor('contact:010203040506').single.ackTripTimeMs,
      isNull,
    );
    await controller.disconnect();
    await store.close();
  });

  test(
    'a channel message composed offline is persisted and sent on connect',
    () async {
      final db = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: AppStore.schemaVersion,
          onCreate: (Database db, int version) => AppStore.createSchema(db),
        ),
      );
      final store = AppStore(db);
      final model = AppModel();
      final controller = RadioController(model, store: store);
      await controller.enqueueMessage('channel:0', 'offline channel hello');
      expect(
        (await store.loadThreads())['channel:0']!.single.status,
        MessageStatus.queued,
      );

      final transport = scriptedTransport();
      final base = transport.onSend!;
      transport.onSend = (Uint8List frame) {
        if (frame[0] == Command.sendChannelTextMessage) {
          transport.emit(<int>[0x00]);
        } else {
          base(frame);
        }
      };
      await controller.attach(transport);

      expect(
        transport.sent.where(
          (List<int> f) => f[0] == Command.sendChannelTextMessage,
        ),
        hasLength(1),
      );
      final sentMessage = model
          .messagesFor('channel:0')
          .firstWhere((ChatMessageView m) => m.text == 'offline channel hello');
      expect(sentMessage.status, MessageStatus.sent);
      expect(sentMessage.ackTripTimeMs, isNull);
      expect(sentMessage.status, isNot(MessageStatus.acknowledged));
      await controller.disconnect();
      await store.close();
    },
  );

  test('retrying a failed message increments the attempt byte', () async {
    final model = AppModel();
    final controller = RadioController(model);
    final transport = scriptedTransport();
    await controller.attach(transport);
    final message = model.sendMessage('contact:010203040506', 'retry me');
    model.updateMessageStatus(message.id, MessageStatus.failed);

    final base = transport.onSend!;
    transport.onSend = (Uint8List frame) {
      if (frame[0] == Command.sendTextMessage) {
        transport.emit(<int>[0x06, 0, ...le32(0x77), ...le32(1000)]);
      } else {
        base(frame);
      }
    };
    await model.retryMessage('contact:010203040506', message.id);
    await Future<void>.delayed(const Duration(milliseconds: 20));

    final sent = transport.sent.firstWhere(
      (List<int> f) => f[0] == Command.sendTextMessage,
    );
    expect(sent[2], 1);
    expect(
      model.messagesFor('contact:010203040506').last.status,
      MessageStatus.sent,
    );
    await controller.disconnect();
  });

  test('direct sends refuse text longer than 157 bytes', () async {
    final model = AppModel();
    final controller = RadioController(model);
    await controller.attach(scriptedTransport());
    final message = model.sendMessage('contact:010203040506', 'x' * 158);
    await controller.send(
      threadKey: 'contact:010203040506',
      text: message.text,
      messageId: message.id,
      attempt: 0,
    );
    expect(
      model.messagesFor('contact:010203040506').last.status,
      MessageStatus.localFailure,
    );
    await controller.disconnect();
  });
}
