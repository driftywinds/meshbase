import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:meshbase/core/app_model.dart';
import 'package:meshbase/core/app_store.dart';
import 'package:meshbase/core/chat_message.dart';
import 'package:meshbase/core/radio/radio_controller.dart';
import 'package:meshbase/core/radio/send_clock.dart';
import 'package:meshcore_protocol/meshcore_protocol.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'radio_controller_test.dart' show scriptedTransport;
import 'reconnect_test.dart' show le32;

const contact = 'contact:010203040506';
const channel = 'channel:0';

void main() {
  sqfliteFfiInit();
  for (final thread in [contact, channel]) {
    test(
      'expiry while waiting for an unrelated radio request blocks $thread transmission',
      () async {
        final controller = RadioController(AppModel());
        final radio = scriptedTransport();
        await controller.attach(radio);
        addTearDown(controller.disconnect);
        await controller.pauseOutbox(true);
        final message = await controller.enqueueMessage(thread, 'stale');
        var writes = 0;
        radio.onSend = (frame) {
          if (++writes > 1) radio.emit([PacketCode.ok]);
        };
        final advert = controller.sendSelfAdvert(flood: false);
        await controller.setExpiry(
          message.id,
          DateTime.now().add(const Duration(milliseconds: 400)),
        );
        await controller.pauseOutbox(false);
        await pumpEventQueue();
        expect(
          controller.model.messageById(message.id)?.status,
          MessageStatus.sending,
        );
        await Future<void>.delayed(const Duration(milliseconds: 450));
        radio.emit([PacketCode.ok]);
        await advert;
        await pumpEventQueue();
        expect(writes, 1);
        expect(
          controller.model.messageById(message.id)?.status,
          MessageStatus.expired,
        );
      },
    );
  }
  test('zero disables busy retries and invalid limits are rejected', () async {
    final model = AppModel();
    final controller = RadioController(model);
    final radio = scriptedTransport();
    await controller.attach(radio);
    addTearDown(() => controller.disconnect());
    await controller.setRetryLimit(0);
    await expectLater(controller.setRetryLimit(-1), throwsRangeError);
    await expectLater(controller.setRetryLimit(4), throwsRangeError);
    var writes = 0;
    radio.onSend = (frame) {
      writes++;
      radio.emit([PacketCode.error, ErrorCode.tableFull]);
    };
    final msg = model.sendMessage(contact, 'zero');
    await controller.send(
      threadKey: contact,
      text: msg.text,
      messageId: msg.id,
    );
    expect(writes, 1);
    expect(model.messageById(msg.id)?.status, MessageStatus.rejected);
  });
  test(
    'table full refusals back off and stop after two resubmissions',
    () async {
      final model = AppModel();
      final controller = RadioController(model);
      final radio = scriptedTransport();
      await controller.attach(radio);
      addTearDown(() => controller.disconnect());
      final msg = model.sendMessage(contact, 'hello');
      int writes = 0;
      radio.onSend = (Uint8List frame) {
        writes++;
        radio.emit([PacketCode.error, ErrorCode.tableFull]);
      };
      await controller.send(
        threadKey: contact,
        text: msg.text,
        messageId: msg.id,
      );
      expect(writes, 3);
      expect(model.messageById(msg.id)?.status, MessageStatus.rejected);
    },
  );
  test('outbound statuses round trip independently of inbound null', () {
    for (final status in MessageStatus.values) {
      expect(AppStore.statusFromInt(AppStore.statusToInt(status)), status);
    }
    expect(AppStore.statusFromInt(4), isNull);
  });
  test('radio refusal is distinct from a lost confirmation', () async {
    final model = AppModel();
    final controller = RadioController(model);
    final radio = scriptedTransport();
    await controller.attach(radio);
    addTearDown(() => controller.disconnect());
    final msg = model.sendMessage(contact, 'hello');
    radio.onSend = (Uint8List frame) {
      expect(model.messageById(msg.id)?.status, MessageStatus.sending);
      radio.emit([PacketCode.error, ErrorCode.notFound]);
    };
    await controller.send(
      threadKey: contact,
      text: msg.text,
      messageId: msg.id,
    );
    expect(model.messageById(msg.id)?.status, MessageStatus.rejected);
  });
  test(
    'a reused confirmation tag never acknowledges the wrong message',
    () async {
      final model = AppModel();
      final controller = RadioController(model);
      final radio = scriptedTransport();
      await controller.attach(radio);
      addTearDown(() => controller.disconnect());
      radio.onSend = (frame) {
        if (frame.first == Command.sendTextMessage)
          radio.emit([PacketCode.msgSent, 0, ...le32(42), ...le32(0)]);
      };
      final submissions = <ChatMessageView>[];
      for (final text in ['one', 'two']) {
        final message = model.sendMessage(contact, text);
        submissions.add(message);
        await controller.send(
          threadKey: contact,
          text: text,
          messageId: message.id,
        );
      }
      radio.emit([PushCode.sendConfirmed, ...le32(42), ...le32(1)]);
      await Future<void>.delayed(Duration.zero);
      for (final message in submissions) {
        expect(model.messageById(message.id)!.status, MessageStatus.sent);
        expect(model.messageById(message.id)!.ackTripTimeMs, isNull);
      }
    },
  );

  test(
    'identical text in one thread waits only to the next wall-clock second',
    () async {
      var now = DateTime.utc(2026, 12, 20, 0, 0, 0, 925);
      final delays = <Duration>[];
      final clock = SendClock(
        now: () => now,
        wait: (delay) async {
          delays.add(delay);
          now = now.add(delay);
        },
      );
      final first = await clock.reserve(channel, 'repeat');
      expect(await clock.reserve(contact, 'repeat'), first);
      expect(await clock.reserve(channel, 'other'), first);
      expect(delays, isEmpty);
      expect(await clock.reserve(channel, 'repeat'), first + 1);
      expect(delays, [const Duration(milliseconds: 75)]);
    },
  );
  test('rapid sends keep a multipart block together while the first radio response is delayed', () async {
    final model = AppModel();
    final controller = RadioController(model);
    final radio = scriptedTransport();
    await controller.attach(radio);
    addTearDown(() => controller.disconnect());
    final first = Completer<void>();
    final last = Completer<void>();
    final writes = <String>[];
    radio.onSend = (Uint8List frame) {
      if (frame[0] != Command.sendChannelTextMessage) return;
      writes.add(String.fromCharCodes(frame.skip(7)));
      if (writes.length == 1) {
        first.complete();
        return;
      }
      radio.emit([PacketCode.ok]);
      if (writes.length == 3) last.complete();
    };
    const batch = ['[1/2] one', '[2/2] two'];
    await controller.enqueueMultipart(channel, batch);
    await first.future;
    await controller.enqueueMessage(channel, 'three');
    expect(writes, [batch.first]);
    radio.emit([PacketCode.ok]);
    await last.future;
    expect(writes, [...batch, 'three']);
  });

  // MyMesh.h and MyMesh.cpp at companion-v1.19.0 use a circular table
  // of EXPECTED_ACK_TABLE_SIZE entries, advanced on nonzero tags only.
  test(
    'the ninth DM waits for slot one, not whichever ACK arrives first',
    () async {
      final model = AppModel();
      final db = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: AppStore.schemaVersion,
          onCreate: (db, _) => AppStore.createSchema(db),
        ),
      );
      final store = AppStore(db);
      addTearDown(store.close);
      final controller = RadioController(model, store: store);
      final radio = scriptedTransport();
      addTearDown(() => controller.disconnect());
      final ninth = Completer<void>();
      final base = radio.onSend!;
      int count = 0;
      radio.onSend = (Uint8List f) {
        if (f.first != Command.sendTextMessage) {
          base(f);
          return;
        }
        count++;
        radio.emit([PacketCode.msgSent, 0, ...le32(count), ...le32(0)]);
        if (count == 9) ninth.complete();
      };
      for (var i = 0; i < 9; i++) {
        await controller.enqueueMessage(contact, 'part $i');
      }
      await controller.attach(radio);
      expect(count, 8);
      expect(model.messagesFor(contact).last.status, MessageStatus.queued);
      radio.emit([PushCode.sendConfirmed, ...le32(2), ...le32(0)]);
      await Future<void>.delayed(Duration.zero);
      expect(count, 8);
      radio.emit([PushCode.sendConfirmed, ...le32(1), ...le32(0)]);
      await ninth.future;
      expect(count, 9);
      expect(
        model
            .messagesFor(contact)
            .where((m) => m.status == MessageStatus.acknowledged),
        hasLength(2),
      );
    },
  );

  test(
    'clearing a blocked burst discards queued jobs and frees the ACK ring',
    () async {
      final model = AppModel();
      final db = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: AppStore.schemaVersion,
          onCreate: (db, _) => AppStore.createSchema(db),
        ),
      );
      final store = AppStore(db);
      addTearDown(store.close);
      final controller = RadioController(model, store: store);
      final radio = scriptedTransport();
      addTearDown(() => controller.disconnect());
      await controller.attach(radio);
      var count = 0;
      radio.onSend = (f) {
        if (f.first == Command.sendTextMessage)
          radio.emit([PacketCode.msgSent, 0, ...le32(++count), ...le32(0)]);
      };
      Future<void> send(String text) {
        final m = model.sendMessage(contact, text);
        return controller.send(threadKey: contact, text: text, messageId: m.id);
      }

      for (var i = 0; i < 9; i++) {
        await send('part $i');
      }
      expect(count, 8);
      await controller.clearAllHistory();
      await send('new');
      expect(count, 9);
      expect(model.messagesFor(contact).single.text, 'new');
    },
  );
  test('a burst of identical submissions has distinct local identities', () {
    final model = AppModel();
    final ids = {
      for (var i = 0; i < 100; i++) model.composeMessage(contact, 'same').id,
    };
    expect(ids, hasLength(100));
  });
}
