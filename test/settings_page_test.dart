import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/app/widgets/mesh_widgets.dart';
import 'package:meshbase/core/app_model.dart';
import 'package:meshbase/core/app_store.dart';
import 'package:meshbase/core/chat_text_size.dart';
import 'package:meshbase/core/delivery_status_display.dart';
import 'package:meshbase/core/radio/radio_controller.dart';
import 'package:meshbase/core/strings.dart';
import 'package:meshbase/features/settings/settings_page.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'fixtures.dart';

Widget _app(AppModel model) => MaterialApp(
  theme: MeshbaseTheme.dark(),
  home: SettingsPage(model: model),
);

void main() {
  sqfliteFfiInit();

  group('settings', () {
    testWidgets('opens on MeshCore when no tab was stored', (tester) async {
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(_app(testModel()));
      await tester.pumpAndSettle();

      expect(find.text('Heltec V3'), findsOneWidget);
      expect(find.text(Strings.themeLabel), findsNothing);
    });

    testWidgets('reopens on the last tab stored by the app', (tester) async {
      final db = await databaseFactoryFfiNoIsolate.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: AppStore.schemaVersion,
          onCreate: (Database db, int version) => AppStore.createSchema(db),
        ),
      );
      final store = AppStore(db);
      await store.saveSettingsTab(1);
      final model = testModel();
      final controller = RadioController(model, store: store);
      await tester.pumpWidget(
        MaterialApp(
          theme: MeshbaseTheme.dark(),
          home: SettingsPage(model: model, controller: controller),
        ),
      );
      for (
        var i = 0;
        i < 20 && find.text(Strings.hidePreviewsLabel).evaluate().isEmpty;
        i++
      ) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
      }
      await tester.pumpAndSettle();

      expect(find.text(Strings.hidePreviewsLabel), findsOneWidget);
      await store.close();
    });
    testWidgets('the MeshCore tab shows the radio, battery and network data', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final model = testModel();
      await tester.pumpWidget(_app(model));
      await tester.pumpAndSettle();

      await tester.tap(find.text(Strings.meshCoreTab));
      await tester.pumpAndSettle();

      expect(find.text('Heltec V3'), findsOneWidget);
      expect(find.text('v1.19.0'), findsOneWidget);
      expect(find.text('drifty'), findsOneWidget);
      expect(find.text('867.200 MHz'), findsOneWidget);
      expect(find.text('62.5 kHz'), findsOneWidget);
      expect(find.text('SF7'), findsOneWidget);
      expect(find.text('5/5'), findsOneWidget);
      expect(find.text('22 dBm'), findsOneWidget);
      expect(find.text('4.15 V'), findsOneWidget);
      expect(find.text('128 / 2048 KB'), findsOneWidget);
      expect(find.text('8'), findsOneWidget);
      expect(find.text('100'), findsOneWidget);
    });

    testWidgets('the App tab shows notification and about rows', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final model = testModel();
      await tester.pumpWidget(_app(model));
      await tester.pumpAndSettle();
      await tester.tap(find.text(Strings.appTab));
      await tester.pumpAndSettle();

      expect(find.text(Strings.appTagline), findsOneWidget);
      expect(find.text(Strings.themeLabel), findsOneWidget);
      expect(find.text(Strings.hidePreviewsLabel), findsOneWidget);
      expect(find.text(Strings.versionLabel), findsOneWidget);
      expect(find.text(SettingsPage.appVersion), findsOneWidget);
      expect(find.text(Strings.licencesLabel), findsOneWidget);
    });

    testWidgets('the App tab persists each chat text size preset', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(480, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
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
        MaterialApp(
          theme: MeshbaseTheme.dark(),
          home: SettingsPage(model: model, controller: controller),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text(Strings.appTab));
      await tester.pumpAndSettle();

      expect(find.text(Strings.sectionChat), findsOneWidget);
      expect(find.text(Strings.chatTextSizeLabel), findsOneWidget);
      expect(find.text(Strings.chatTextSizeHint), findsOneWidget);
      for (final label in <String>[
        Strings.chatTextSizeSmall,
        Strings.chatTextSizeDefault,
        Strings.chatTextSizeLarge,
        Strings.chatTextSizeExtraLarge,
      ]) {
        expect(find.text(label), findsOneWidget);
      }
      ChoiceChip chip(ChatTextSize size) => tester.widget<ChoiceChip>(
        find.byKey(ValueKey<String>('chat-text-size-${size.storageKey}')),
      );
      void expectSelected(ChatTextSize selected) {
        for (final size in ChatTextSize.values) {
          expect(
            chip(size).selected,
            size == selected,
            reason: '${size.storageKey} with ${selected.storageKey} selected',
          );
        }
      }

      expectSelected(ChatTextSize.defaultSize);
      for (final size in <ChatTextSize>[
        ChatTextSize.extraLarge,
        ChatTextSize.large,
        ChatTextSize.defaultSize,
        ChatTextSize.small,
      ]) {
        await tester.ensureVisible(
          find.byKey(ValueKey<String>('chat-text-size-${size.storageKey}')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(ValueKey<String>('chat-text-size-${size.storageKey}')),
        );
        await tester.pump();
        expectSelected(size);
        expect(model.chatTextSize, size);
        await tester.runAsync(() async {
          for (
            var attempt = 0;
            attempt < 50 && await store.loadChatTextSize() != size;
            attempt++
          ) {
            await Future<void>.delayed(const Duration(milliseconds: 10));
          }
        });
        expect(await store.loadChatTextSize(), size);
      }
      await store.close();
    });

    testWidgets('the App tab persists the delivery status display choice', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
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
        MaterialApp(
          theme: MeshbaseTheme.dark(),
          home: SettingsPage(model: model, controller: controller),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text(Strings.appTab));
      await tester.pumpAndSettle();

      expect(find.text(Strings.deliveryStatusDisplayLabel), findsOneWidget);
      expect(find.text(Strings.deliveryStatusDisplayHint), findsOneWidget);
      expect(find.text(Strings.deliveryStatusDisplayCompact), findsOneWidget);
      expect(
        find.text(Strings.deliveryStatusDisplayDescriptive),
        findsOneWidget,
      );

      ChoiceChip chip(DeliveryStatusDisplay display) =>
          tester.widget<ChoiceChip>(
            find.byKey(
              ValueKey<String>('delivery-status-display-${display.storageKey}'),
            ),
          );
      void expectSelected(DeliveryStatusDisplay selected) {
        for (final display in DeliveryStatusDisplay.values) {
          expect(
            chip(display).selected,
            display == selected,
            reason:
                '${display.storageKey} with ${selected.storageKey} selected',
          );
        }
      }

      expectSelected(DeliveryStatusDisplay.compact);
      await tester.tap(
        find.byKey(
          const ValueKey<String>('delivery-status-display-descriptive'),
        ),
      );
      await tester.pump();
      expectSelected(DeliveryStatusDisplay.descriptive);
      expect(model.deliveryStatusDisplay, DeliveryStatusDisplay.descriptive);
      await tester.runAsync(() async {
        for (
          var attempt = 0;
          attempt < 50 &&
              await store.loadDeliveryStatusDisplay() !=
                  DeliveryStatusDisplay.descriptive;
          attempt++
        ) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
      });
      expect(
        await store.loadDeliveryStatusDisplay(),
        DeliveryStatusDisplay.descriptive,
      );

      await tester.tap(
        find.byKey(const ValueKey<String>('delivery-status-display-compact')),
      );
      await tester.pump();
      expectSelected(DeliveryStatusDisplay.compact);
      expect(model.deliveryStatusDisplay, DeliveryStatusDisplay.compact);
      await tester.runAsync(() async {
        for (
          var attempt = 0;
          attempt < 50 &&
              await store.loadDeliveryStatusDisplay() !=
                  DeliveryStatusDisplay.compact;
          attempt++
        ) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
      });
      expect(
        await store.loadDeliveryStatusDisplay(),
        DeliveryStatusDisplay.compact,
      );
      await store.close();
    });

    testWidgets('a disconnected radio is stated plainly', (tester) async {
      final model = testModel();
      model.connection = RadioConnection.disconnected;
      await tester.pumpWidget(_app(model));
      await tester.pumpAndSettle();

      await tester.tap(find.text(Strings.meshCoreTab));
      await tester.pumpAndSettle();
      expect(find.text(Strings.radioDisconnectedBar), findsOneWidget);
    });

    testWidgets('an empty model shows no radio data and explains why', (
      tester,
    ) async {
      final model = AppModel();
      await tester.pumpWidget(_app(model));
      await tester.pumpAndSettle();

      await tester.tap(find.text(Strings.meshCoreTab));
      await tester.pumpAndSettle();

      expect(find.text(Strings.settingsEmptyBody), findsOneWidget);
      expect(find.text(Strings.deviceLabel), findsNothing);
    });

    testWidgets(
      'Settings confirms disconnect before changing the active link',
      (tester) async {
        final model = testModel();
        final controller = RadioController(model);
        await tester.pumpWidget(
          MaterialApp(
            theme: MeshbaseTheme.dark(),
            home: SettingsPage(model: model, controller: controller),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text(Strings.meshCoreTab));
        await tester.pumpAndSettle();
        await tester.tap(
          find.descendant(
            of: find.byKey(const ValueKey<String>('connected-card-row')),
            matching: find.text(Strings.disconnectAction),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text(Strings.disconnectConfirmTitle), findsOneWidget);
        expect(
          find.textContaining('no ACK will not be retried'),
          findsOneWidget,
        );
        await tester.tap(
          find.byKey(const ValueKey<String>('radio-disconnect-cancel')),
        );
        await tester.pumpAndSettle();
        expect(model.connection, RadioConnection.connected);
      },
    );

    testWidgets('a connected radio offers disconnect and shows its details', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final model = testModel();
      final controller = RadioController(model);
      await tester.pumpWidget(
        MaterialApp(
          theme: MeshbaseTheme.dark(),
          home: SettingsPage(model: model, controller: controller),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text(Strings.meshCoreTab));
      await tester.pumpAndSettle();

      expect(
        find.text(Strings.connectedTo(model.device!.nodeName)),
        findsOneWidget,
      );
      expect(find.text(model.device!.name), findsWidgets);
      expect(find.text(model.device!.firmware), findsWidgets);
      expect(find.text(Strings.disconnectAction), findsOneWidget);
      final disconnect = find.widgetWithText(
        TextButton,
        Strings.disconnectAction,
      );
      expect(tester.getSize(disconnect).height, greaterThanOrEqualTo(48));

      // The avatar and Disconnect button sit on the card's vertical centre,
      // and the node-first title stays on one line.
      final row = find.byKey(const ValueKey<String>('connected-card-row'));
      final avatar = find.descendant(
        of: row,
        matching: find.byType(MeshAvatar),
      );
      final button = find.descendant(
        of: row,
        matching: find.byType(TextButton),
      );
      expect(
        (tester.getCenter(avatar).dy - tester.getCenter(row).dy).abs(),
        lessThan(1),
      );
      expect(
        (tester.getCenter(button).dy - tester.getCenter(row).dy).abs(),
        lessThan(1),
      );
      final title = tester.widget<Text>(
        find.text(Strings.connectedTo(model.device!.nodeName)),
      );
      expect(title.maxLines, 1);
      expect(find.text(Strings.connectRadio), findsNothing);
    });
  });
}
