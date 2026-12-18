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
          Strings.statusQueued,
          Strings.statusSent,
          Strings.statusAcknowledged,
          Strings.statusFailed,
        ]) {
          expect(
            find.text(label),
            findsNothing,
            reason: 'Compact must not add the text label $label',
          );
        }
        expect(find.byIcon(Icons.schedule), findsOneWidget);
        expect(find.byIcon(Icons.check), findsOneWidget);
        expect(find.byIcon(Icons.done_all), findsOneWidget);
        expect(find.byIcon(Icons.close), findsOneWidget);

        await tester.pumpWidget(
          _app(_thread(DeliveryStatusDisplay.descriptive)),
        );
        await tester.pump();
        expect(find.text(Strings.statusQueued), findsOneWidget);
        expect(find.text(Strings.statusSent), findsOneWidget);
        expect(find.text(Strings.statusAcknowledged), findsOneWidget);
        expect(find.text(Strings.statusFailed), findsOneWidget);
      },
    );

    testWidgets(
      'an open thread follows a preference change through the model',
      (tester) async {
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

        expect(find.text(Strings.statusAcknowledged), findsNothing);
        expect(find.byTooltip(Strings.statusAcknowledged), findsOneWidget);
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
        expect(find.text(Strings.statusAcknowledged), findsOneWidget);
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
        expect(find.text(Strings.statusAcknowledged), findsNothing);
        expect(
          await store.loadDeliveryStatusDisplay(),
          DeliveryStatusDisplay.compact,
        );
        model.removeListener(onChange);
        await tester.pumpWidget(const SizedBox.shrink());
        await store.close();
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
}
