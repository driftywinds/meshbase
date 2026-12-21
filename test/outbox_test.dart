import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/core/app_model.dart';
import 'package:meshbase/core/app_store.dart';
import 'package:meshbase/core/chat_message.dart';
import 'package:meshbase/core/radio/radio_controller.dart';
import 'package:meshbase/core/strings.dart';
import 'package:meshbase/features/chats/outbox_page.dart';
import 'package:meshcore_protocol/meshcore_protocol.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'radio_controller_test.dart' show scriptedTransport;

const thread = 'channel:0';

void main() {
  sqfliteFfiInit();
  testWidgets(
    'repeated failures offer a route preview without automatic retry or apply',
    (tester) async {
      final model = AppModel();
      final controller = RadioController(model);
      final radio = scriptedTransport();
      await controller.attach(radio);
      final writes = <int>[];
      radio.onSend = (frame) {
        writes.add(frame[0]);
        radio.emit([PacketCode.msgSent, 0, 85, 0, 0, 0, 232, 3, 0, 0]);
        radio.emit([
          PushCode.pathDiscoveryResponse,
          0,
          1,
          2,
          3,
          4,
          5,
          6,
          2,
          17,
          34,
          0,
        ]);
      };
      void reject(String text) {
        final msg = model.sendMessage('contact:010203040506', text);
        model.updateMessageStatus(msg.id, MessageStatus.rejected);
      }

      reject('first');
      await tester.pumpWidget(MaterialApp(home: OutboxPage(radio: controller)));
      await tester.pumpAndSettle();
      expect(find.text('Discover route'), findsNothing);
      reject('second');
      await tester.pumpAndSettle();
      expect(writes, isEmpty);
      await tester.tap(find.text('Discover route'));
      await tester.pumpAndSettle();
      expect(find.text(strings.applyPathAction), findsOneWidget);
      await tester.tap(find.text(strings.cancelAction));
      await tester.pumpAndSettle();
      expect(writes, [Command.sendPathDiscoveryReq]);
    },
  );
  testWidgets('outbox empty, paused, expiry and cancellation controls', (
    tester,
  ) async {
    final controller = RadioController(AppModel());
    await tester.pumpWidget(MaterialApp(home: OutboxPage(radio: controller)));
    await tester.pumpAndSettle();
    expect(find.text('No pending messages'), findsOneWidget);
    await tester.tap(find.text('Pause chat sends'));
    await tester.pumpAndSettle();
    expect(controller.paused, isTrue);
    await controller.enqueueMessage(thread, 'hello');
    await tester.pumpAndSettle();
    expect(find.text('Queue position 1'), findsOneWidget);
    await tester.tap(find.byTooltip('Message options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Expire in 15 min'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Expires'), findsOneWidget);
    await tester.tap(find.byTooltip('Message options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel send'));
    await tester.pumpAndSettle();
    expect(find.text('No pending messages'), findsOneWidget);
  });
  test('paused batch survives restart and moves as one block', () async {
    final db = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: AppStore.schemaVersion,
        onCreate: (db, _) => AppStore.createSchema(db),
      ),
    );
    final store = AppStore(db);
    addTearDown(store.close);
    final controller = RadioController(AppModel(), store: store);
    await controller.attach(scriptedTransport());
    await controller.pauseOutbox(true);
    await controller.setRetryLimit(1);
    await controller.enqueueMessage(thread, 'tail');
    await controller.enqueueMultipart(thread, ['[1/2] first', '[2/2] second']);
    await controller.moveFirst(controller.waiting.last.$2.id);
    await controller.disconnect();
    final resumed = RadioController(AppModel(), store: store);
    expect(await resumed.restore(), isTrue);
    expect(resumed.paused, isTrue);
    expect(resumed.retryLimit, 1);
    expect(resumed.waiting.map((e) => e.$2.text), [
      '[1/2] first',
      '[2/2] second',
      'tail',
    ]);
    await resumed.cancelPending(resumed.waiting.first.$2.id, remaining: true);
    expect(resumed.waiting.single.$2.text, 'tail');
    expect(
      (await store.loadThreads())[thread]!.where(
        (m) => m.status == MessageStatus.cancelled,
      ),
      hasLength(2),
    );
  });

  test('expired and cancelled messages never reach the radio', () async {
    final controller = RadioController(AppModel());
    final radio = scriptedTransport();
    await controller.attach(radio);
    addTearDown(() => controller.disconnect());
    await controller.pauseOutbox(true);
    final writes = <String>[];
    radio.onSend = (frame) {
      writes.add(String.fromCharCodes(frame.skip(7)));
      radio.emit([PacketCode.ok]);
    };
    final first = await controller.enqueueMessage(thread, 'old');
    final second = await controller.enqueueMessage(thread, 'cancel');
    await controller.enqueueMessage(thread, 'ready');
    await controller.setExpiry(
      first.id,
      DateTime.now().subtract(const Duration(seconds: 1)),
    );
    await controller.cancelPending(second.id);
    expect(
      controller.model.messageById(first.id)?.status,
      MessageStatus.expired,
    );
    expect(
      controller.model.messageById(second.id)?.status,
      MessageStatus.cancelled,
    );
    expect(writes, isEmpty);
    await controller.pauseOutbox(false);
    await pumpEventQueue();
    expect(writes, ['ready']);
  });
}
