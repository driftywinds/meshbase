import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/core/app_model.dart';
import 'package:meshbase/core/app_store.dart';
import 'package:meshbase/core/delivery_status_display.dart';
import 'package:meshbase/core/radio/radio_controller.dart';
import 'package:meshbase/core/strings.dart';
import 'package:meshbase/features/chats/chat_thread_page.dart';
import 'package:meshbase/features/chats/thread_route.dart';
import 'package:meshcore_protocol/meshcore_protocol.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'radio_controller_test.dart' show le32, scriptedTransport;

Widget _app(Widget home) =>
    MaterialApp(theme: MeshbaseTheme.dark(), home: home);

DateTime _todayAt(int hour) {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day, hour);
}

Future<void> _settle() =>
    Future<void>.delayed(const Duration(milliseconds: 40));

void main() {
  sqfliteFfiInit();

  testWidgets(
    'a queued bubble shows an always-visible waiting label and semantics in '
    'Compact and Descriptive, never a sent or acknowledged mark',
    (tester) async {
      final time = _todayAt(11);
      for (final display in DeliveryStatusDisplay.values) {
        await tester.pumpWidget(
          _app(
            ChatThreadPage(
              key: ValueKey<String>(display.storageKey),
              threadKey: 'contact:drifty',
              title: 'drifty',
              isChannel: false,
              connected: false,
              queuedCount: 1,
              deliveryStatusDisplay: display,
              messages: <ChatMessageView>[
                ChatMessageView(
                  id: 'queued-1',
                  text: 'offline hello',
                  isOutbound: true,
                  status: MessageStatus.queued,
                  time: time,
                ),
              ],
            ),
          ),
        );
        await tester.pump();
        expect(
          find.text(strings.queuedWaitingLabel),
          display == DeliveryStatusDisplay.compact
              ? findsOneWidget
              : findsNWidgets(2),
        );
        expect(find.text(strings.queuedMessagesWaiting(1)), findsOneWidget);
        expect(find.byTooltip(strings.statusQueued), findsOneWidget);
        if (display == DeliveryStatusDisplay.compact) {
          expect(find.byIcon(Icons.schedule), findsOneWidget);
          expect(find.byIcon(Icons.hourglass_top), findsNothing);
          // The always-visible caption already says Waiting to send.
          expect(find.text(strings.statusQueued), findsOneWidget);
        } else {
          expect(find.byIcon(Icons.hourglass_top), findsOneWidget);
          expect(find.byIcon(Icons.schedule), findsNothing);
          expect(find.text(strings.statusQueued), findsNWidgets(2));
        }
        expect(find.byIcon(Icons.check), findsNothing);
        expect(find.byIcon(Icons.done_all), findsNothing);
        expect(find.byTooltip(strings.statusSent), findsNothing);
        expect(find.byTooltip(strings.statusAcknowledged), findsNothing);
        expect(find.text(strings.statusAcknowledged), findsNothing);
        expect(find.text('Delivered'), findsNothing);
        expect(find.text('Read'), findsNothing);
        final semantics = tester.ensureSemantics();
        expect(
          find.bySemanticsLabel(strings.statusQueuedSemantics),
          findsNWidgets(2),
        );
        semantics.dispose();
      }
    },
  );

  testWidgets(
    'offline enqueue waits, reconnect moves it to sent, and only a matched '
    'direct ACK acknowledges it',
    (tester) async {
      final db = await databaseFactoryFfiNoIsolate.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: AppStore.schemaVersion,
          onCreate: (Database db, int version) => AppStore.createSchema(db),
        ),
      );
      final store = AppStore(db);
      final model = AppModel();
      final controller = RadioController(model, store: store);
      await tester.runAsync(() async {
        await controller.enqueueMessage(
          'contact:010203040506',
          'offline hello',
        );
        for (
          var attempt = 0;
          attempt < 50 &&
              ((await store.loadThreads())['contact:010203040506']
                      ?.single
                      .status !=
                  MessageStatus.queued);
          attempt++
        ) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
      });

      await tester.pumpWidget(
        _app(
          ThreadRoute(
            model: model,
            threadKey: 'contact:010203040506',
            controller: controller,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final semantics = tester.ensureSemantics();
      expect(model.connection, RadioConnection.disconnected);
      expect(find.text(strings.queuedWaitingLabel), findsOneWidget);
      expect(find.text(strings.queuedMessagesWaiting(1)), findsOneWidget);
      expect(find.byIcon(Icons.schedule), findsOneWidget);
      expect(find.byIcon(Icons.check), findsNothing);
      expect(find.byTooltip(strings.statusAcknowledged), findsNothing);
      final queued = model.messagesFor('contact:010203040506').single;
      expect(queued.status, MessageStatus.queued);
      expect(queued.ackTripTimeMs, isNull);
      expect(
        (await store.loadThreads())['contact:010203040506']!.single.status,
        MessageStatus.queued,
      );

      final transport = scriptedTransport();
      final base = transport.onSend!;
      transport.onSend = (frame) {
        if (frame[0] == Command.sendTextMessage) {
          transport.emit(<int>[0x06, 0, ...le32(0x77), ...le32(1000)]);
        } else {
          base(frame);
        }
      };
      await tester.runAsync(() => controller.attach(transport));
      await tester.pumpAndSettle();

      expect(find.text(strings.queuedWaitingLabel), findsNothing);
      expect(find.byIcon(Icons.schedule), findsNothing);
      expect(find.byIcon(Icons.check), findsOneWidget);
      expect(find.byTooltip(strings.statusSent), findsOneWidget);
      expect(find.byTooltip(strings.statusAcknowledged), findsNothing);
      expect(find.text(strings.queuedMessagesWaiting(1)), findsNothing);
      final sent = model.messagesFor('contact:010203040506').single;
      expect(sent.status, MessageStatus.sent);
      expect(sent.ackTripTimeMs, isNull);
      expect(
        (await store.loadThreads())['contact:010203040506']!.single.status,
        MessageStatus.sent,
      );

      transport.emit(<int>[PushCode.sendConfirmed, ...le32(0x77), ...le32(42)]);
      await tester.runAsync(_settle);
      await tester.pump();

      expect(find.byIcon(Icons.done_all), findsOneWidget);
      expect(find.byTooltip(strings.statusAcknowledged), findsOneWidget);
      expect(find.text('Waiting to send'), findsNothing);
      expect(find.text(strings.statusAcknowledged), findsNothing);
      final acknowledged = model.messagesFor('contact:010203040506').single;
      expect(acknowledged.status, MessageStatus.acknowledged);
      expect(acknowledged.ackTripTimeMs, 42);

      await tester.runAsync(() => controller.disconnect());
      await tester.pumpWidget(const SizedBox.shrink());
      await store.close();
      semantics.dispose();
    },
  );
}
