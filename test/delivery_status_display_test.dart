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
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'fixtures.dart';
import 'radio_controller_test.dart' show scriptedTransport;

Widget _app(Widget home) =>
    MaterialApp(theme: MeshbaseTheme.dark(), home: home);

DateTime _todayAt(int hour) {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day, hour);
}

ChatThreadPage _thread(DeliveryStatusDisplay display) => ChatThreadPage(
  threadKey: 'contact:drifty',
  title: 'drifty',
  isChannel: false,
  deliveryStatusDisplay: display,
  messages: <ChatMessageView>[
    for (final status in MessageStatus.values)
      ChatMessageView(
        id: status.name,
        text: 'state ${status.name}',
        isOutbound: true,
        status: status,
        time: _todayAt(12),
      ),
  ],
);

void main() {
  sqfliteFfiInit();

  group('delivery status display preference', () {
    testWidgets(
      'Compact is icon-only while Descriptive labels all four delivery states',
      (tester) async {
        await tester.pumpWidget(_app(_thread(DeliveryStatusDisplay.compact)));
        await tester.pump();
        for (final label in <String>[
          strings.statusSent,
          strings.statusAcknowledged,
          strings.statusFailed,
        ]) {
          expect(
            find.text(label),
            findsNothing,
            reason: 'Compact must not add the text label $label',
          );
        }
        // The queued caption already says Waiting to send; no second label.
        expect(find.text(strings.statusQueued), findsOneWidget);
        expect(find.byIcon(Icons.schedule), findsOneWidget);
        expect(find.byIcon(Icons.check), findsOneWidget);
        expect(find.byIcon(Icons.done_all), findsOneWidget);
        expect(find.byIcon(Icons.close), findsOneWidget);

        await tester.pumpWidget(
          _app(_thread(DeliveryStatusDisplay.descriptive)),
        );
        await tester.pump();
        expect(find.text(strings.statusQueued), findsNWidgets(2));
        expect(find.text(strings.statusSent), findsOneWidget);
        expect(find.text(strings.statusAcknowledged), findsOneWidget);
        expect(find.text(strings.statusFailed), findsOneWidget);
      },
    );

    testWidgets(
      'Descriptive gives each state a larger distinct icon, colour, tooltip '
      'and semantics while Compact keeps the existing icons',
      (tester) async {
        final semantics = tester.ensureSemantics();
        Icon icon(IconData data) => tester.widget<Icon>(find.byIcon(data));

        await tester.pumpWidget(_app(_thread(DeliveryStatusDisplay.compact)));
        await tester.pump();
        expect(icon(Icons.schedule).size, 14);
        expect(
          icon(Icons.schedule).color,
          MeshbasePalette.dark.onOwnBubbleMuted,
        );
        expect(icon(Icons.check).size, 14);
        expect(icon(Icons.check).color, MeshbasePalette.dark.onOwnBubbleMuted);
        expect(icon(Icons.done_all).size, 14);
        expect(icon(Icons.done_all).color, MeshbasePalette.dark.onOwnBubble);
        expect(icon(Icons.close).size, 14);
        expect(icon(Icons.close).color, MeshbasePalette.dark.danger);
        expect(find.byIcon(Icons.hourglass_top), findsNothing);
        expect(find.byIcon(Icons.error_outline), findsNothing);
        expect(find.byTooltip(strings.statusQueued), findsOneWidget);
        expect(find.byTooltip(strings.statusSent), findsOneWidget);
        expect(find.byTooltip(strings.statusAcknowledged), findsOneWidget);
        // Failure keeps no tooltip mark in Compact, but all four states have
        // a screen-reader label, and Compact adds no visible state labels.
        expect(
          find.bySemanticsLabel(strings.statusQueuedSemantics),
          findsNWidgets(2),
        );
        expect(
          find.bySemanticsLabel(strings.statusSentSemantics),
          findsOneWidget,
        );
        expect(
          find.bySemanticsLabel(strings.statusAcknowledgedSemantics),
          findsOneWidget,
        );
        expect(
          find.bySemanticsLabel(strings.statusFailedSemantics),
          findsOneWidget,
        );

        await tester.pumpWidget(
          _app(_thread(DeliveryStatusDisplay.descriptive)),
        );
        await tester.pump();
        expect(icon(Icons.hourglass_top).size, 18);
        expect(icon(Icons.hourglass_top).color, MeshbasePalette.dark.warning);
        expect(icon(Icons.check).size, 18);
        expect(icon(Icons.check).color, MeshbasePalette.dark.onOwnBubbleMuted);
        expect(icon(Icons.done_all).size, 18);
        expect(icon(Icons.done_all).color, MeshbasePalette.dark.onOwnBubble);
        expect(icon(Icons.error_outline).size, 18);
        expect(icon(Icons.error_outline).color, MeshbasePalette.dark.danger);
        expect(find.byIcon(Icons.close), findsNothing);
        for (final label in <String>[
          strings.statusSent,
          strings.statusAcknowledged,
          strings.statusFailed,
        ]) {
          expect(find.byTooltip(label), findsOneWidget);
        }
        // The bubble mark has a tooltip; the caption is read as one label.
        expect(find.byTooltip(strings.statusQueued), findsOneWidget);
        for (final label in <String>[
          strings.statusSentSemantics,
          strings.statusAcknowledgedSemantics,
          strings.statusFailedSemantics,
        ]) {
          expect(find.bySemanticsLabel(label), findsOneWidget);
        }
        // Descriptive labels the queued caption itself; both expose the same
        // always-visible wording. Two nodes are allowed in that mode.
        expect(
          find.bySemanticsLabel(strings.statusQueuedSemantics),
          findsWidgets,
        );
        semantics.dispose();
      },
    );

    testWidgets(
      'an open thread follows a preference change through the model',
      (tester) async {
        final semantics = tester.ensureSemantics();
        final db = await databaseFactoryFfiNoIsolate.openDatabase(
          inMemoryDatabasePath,
          options: OpenDatabaseOptions(
            version: AppStore.schemaVersion,
            onCreate: (Database db, int version) => AppStore.createSchema(db),
          ),
        );
        final store = AppStore(db);
        final model = testModel();
        final controller = RadioController(model, store: store);
        await tester.pumpWidget(
          _app(
            ThreadRoute(
              model: model,
              threadKey: 'contact:mc-c',
              controller: controller,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text(strings.statusAcknowledged), findsNothing);
        expect(find.byTooltip(strings.statusAcknowledged), findsOneWidget);
        expect(tester.widget<Icon>(find.byIcon(Icons.done_all)).size, 14);
        expect(
          find.bySemanticsLabel(strings.statusAcknowledgedSemantics),
          findsOneWidget,
        );
        var notifications = 0;
        void onChange() => notifications++;
        model.addListener(onChange);

        await tester.runAsync(
          () => controller.setDeliveryStatusDisplay(
            DeliveryStatusDisplay.descriptive,
          ),
        );
        await tester.pump();

        expect(notifications, 1);
        expect(find.text(strings.statusAcknowledged), findsOneWidget);
        expect(tester.widget<Icon>(find.byIcon(Icons.done_all)).size, 18);
        expect(
          find.bySemanticsLabel(strings.statusAcknowledgedSemantics),
          findsOneWidget,
        );
        expect(
          await store.loadDeliveryStatusDisplay(),
          DeliveryStatusDisplay.descriptive,
        );

        await tester.runAsync(
          () => controller.setDeliveryStatusDisplay(
            DeliveryStatusDisplay.compact,
          ),
        );
        await tester.pump();
        expect(notifications, 2);
        expect(find.text(strings.statusAcknowledged), findsNothing);
        expect(tester.widget<Icon>(find.byIcon(Icons.done_all)).size, 14);
        expect(
          await store.loadDeliveryStatusDisplay(),
          DeliveryStatusDisplay.compact,
        );
        model.removeListener(onChange);
        await tester.pumpWidget(const SizedBox.shrink());
        await store.close();
        semantics.dispose();
      },
    );

    test('persists through the controller, loads on attach and falls back to Compact', () async {
      final db = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: AppStore.schemaVersion,
          onCreate: (Database db, int version) => AppStore.createSchema(db),
        ),
      );
      final store = AppStore(db);
      final controller = RadioController(AppModel(), store: store);
      expect(
        controller.model.deliveryStatusDisplay,
        DeliveryStatusDisplay.compact,
      );

      await controller.setDeliveryStatusDisplay(
        DeliveryStatusDisplay.descriptive,
      );
      expect(
        controller.model.deliveryStatusDisplay,
        DeliveryStatusDisplay.descriptive,
      );
      expect(
        await store.loadDeliveryStatusDisplay(),
        DeliveryStatusDisplay.descriptive,
      );

      final attachedModel = AppModel();
      final attached = RadioController(attachedModel, store: store);
      await attached.attach(scriptedTransport());
      expect(
        attachedModel.deliveryStatusDisplay,
        DeliveryStatusDisplay.descriptive,
      );
      await attached.disconnect();

      await db.insert('meta', <String, Object?>{
        'key': 'deliveryStatusDisplay',
        'value': 'garbled',
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      final fallbackModel = AppModel();
      final fallback = RadioController(fallbackModel, store: store);
      expect(await fallback.restore(), isTrue);
      expect(
        fallbackModel.deliveryStatusDisplay,
        DeliveryStatusDisplay.compact,
      );
      await store.close();
    });
  });

  test('send-state vocabulary separates radio acceptance, ACK and failure', () {
    expect(
      <String>[
        for (final status in MessageStatus.values) deliveryStatusText(status),
      ],
      <String>[
        'Waiting to send',
        'Sent to radio',
        'Acknowledged (ACK)',
        'No ACK',
        'Sending',
        'Unconfirmed',
        'Failed locally',
        'Rejected',
        'Cancelled',
        'Expired',
      ],
    );
    expect(deliveryStatusText(MessageStatus.sent), isNot('Sent'));
    expect(deliveryStatusSemantics(MessageStatus.sent), contains('accepted'));
    expect(
      deliveryStatusSemantics(MessageStatus.acknowledged),
      contains('ACK'),
    );
    expect(
      deliveryStatusSemantics(MessageStatus.failed),
      isNot(contains('read')),
    );
  });
}
