import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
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
import 'test_fonts.dart';

Widget _app(AppModel model) => MaterialApp(
  theme: MeshbaseTheme.dark(),
  home: SettingsPage(model: model),
);

/// The firmware keeps up to 31 UTF-8 bytes of node name.
final String _longestNodeName = List<String>.filled(31, 'W').join();

/// The reported connected radio; the fixture supplies the rest of the device.
AppModel _connectedModel({String nodeName = 'goreth'}) {
  final device = testModel().device!;
  return testModel()
    ..device = RadioDevice(
      name: device.name,
      firmware: 'v1.19.0-a292187',
      nodeName: nodeName,
      publicKeyHex: device.publicKeyHex,
      channelSlots: device.channelSlots,
      contactCap: device.contactCap,
      freqKhz: device.freqKhz,
      bwHz: device.bwHz,
      sf: device.sf,
      cr: device.cr,
      txPowerDbm: device.txPowerDbm,
      batteryMv: device.batteryMv,
      storageUsedKb: device.storageUsedKb,
      storageTotalKb: device.storageTotalKb,
      pathHashMode: device.pathHashMode,
    );
}

/// Opens Settings → MeshCore at [width]×800dp, optionally scaled.
Future<void> _openMeshCoreAt(
  WidgetTester tester, {
  required double width,
  required AppModel model,
  double textScale = 1,
}) async {
  tester.view.physicalSize = Size(width, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      theme: MeshbaseTheme.dark(),
      builder: (BuildContext context, Widget? child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: SettingsPage(model: model, controller: RadioController(model)),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text(strings.meshCoreTab));
  await tester.pumpAndSettle();
}

void _expectConnectedCardFits(WidgetTester tester, {required String context}) {
  expect(tester.takeException(), isNull, reason: context);
  final row = find.byKey(const ValueKey<String>('connected-card-row'));
  final title = find.descendant(
    of: row,
    matching: find.textContaining('Connected to '),
  );
  final disconnect = find.byTooltip(strings.disconnectAction);
  final button = tester.getRect(disconnect);
  final heading = tester.getRect(title);
  final avatar = find.descendant(of: row, matching: find.byType(MeshAvatar));
  final semantics = tester.getSemantics(disconnect);
  expect(semantics.flagsCollection.isButton, isTrue, reason: context);
  expect(
    semantics.flagsCollection.isEnabled,
    ui.Tristate.isTrue,
    reason: context,
  );
  expect(semantics.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
  expect(button.shortestSide, greaterThanOrEqualTo(MeshbaseTarget.minSize));
  expect(heading.right, lessThanOrEqualTo(button.left));
  expect(heading.center.dy, closeTo(button.center.dy, 1));
  expect(tester.getCenter(avatar).dy, closeTo(button.center.dy, 1));
  expect(tester.widget<Text>(title).maxLines, isNull);
  expect(
    tester.renderObject<RenderParagraph>(title).didExceedMaxLines,
    isFalse,
  );
  expect(
    tester.getSize(row).height,
    closeTo(heading.height > 48 ? heading.height : 48, 1),
  );
}

void main() {
  sqfliteFfiInit();
  setUpAll(loadRobotoForTests);

  group('settings', () {
    testWidgets('opens on MeshCore when no tab was stored', (tester) async {
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(_app(testModel()));
      await tester.pumpAndSettle();

      expect(find.text('Heltec V3'), findsOneWidget);
      expect(find.text(strings.themeLabel), findsNothing);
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
        i < 20 && find.text(strings.hidePreviewsLabel).evaluate().isEmpty;
        i++
      ) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
      }
      await tester.pumpAndSettle();

      expect(find.text(strings.hidePreviewsLabel), findsOneWidget);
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

      await tester.tap(find.text(strings.meshCoreTab));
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

    testWidgets('version has its own line on narrow screens', (tester) async {
      await _openMeshCoreAt(
        tester,
        width: 320,
        model: testModel(),
        textScale: 1.3,
      );
      await tester.tap(find.text(strings.appTab));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text(SettingsPage.appVersion),
        400,
        scrollable: find
            .descendant(
              of: find.byType(ListView).first,
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.pumpAndSettle();
      final version = tester.getRect(find.text(SettingsPage.appVersion));
      final label = tester.getRect(find.text(strings.versionLabel));
      expect(version.top, greaterThanOrEqualTo(label.bottom));
      expect(version.left, closeTo(label.left, 0.1));
      expect(tester.takeException(), isNull);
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
      await tester.tap(find.text(strings.appTab));
      await tester.pumpAndSettle();

      expect(find.text(strings.appTagline), findsOneWidget);
      expect(find.text(strings.themeLabel), findsOneWidget);
      expect(find.text(strings.hidePreviewsLabel), findsOneWidget);
      expect(find.text(strings.versionLabel), findsOneWidget);
      expect(find.text(SettingsPage.appVersion), findsOneWidget);
      expect(find.text(strings.licencesLabel), findsOneWidget);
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
      await tester.tap(find.text(strings.appTab));
      await tester.pumpAndSettle();

      expect(find.text(strings.sectionChat), findsOneWidget);
      expect(find.text(strings.chatTextSizeLabel), findsOneWidget);
      expect(find.text(strings.chatTextSizeHint), findsOneWidget);
      for (final label in <String>[
        strings.chatTextSizeSmall,
        strings.chatTextSizeDefault,
        strings.chatTextSizeLarge,
        strings.chatTextSizeExtraLarge,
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
      await tester.tap(find.text(strings.appTab));
      await tester.pumpAndSettle();

      expect(find.text(strings.deliveryStatusDisplayLabel), findsOneWidget);
      expect(find.text(strings.deliveryStatusDisplayHint), findsOneWidget);
      expect(find.text(strings.deliveryStatusDisplayCompact), findsOneWidget);
      expect(
        find.text(strings.deliveryStatusDisplayDescriptive),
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

      await tester.tap(find.text(strings.meshCoreTab));
      await tester.pumpAndSettle();
      expect(find.text(strings.radioDisconnectedBar), findsOneWidget);
    });

    testWidgets('an empty model shows no radio data and explains why', (
      tester,
    ) async {
      final model = AppModel();
      await tester.pumpWidget(_app(model));
      await tester.pumpAndSettle();

      await tester.tap(find.text(strings.meshCoreTab));
      await tester.pumpAndSettle();

      expect(find.text(strings.settingsEmptyBody), findsOneWidget);
      expect(find.text(strings.deviceLabel), findsNothing);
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
        await tester.tap(find.text(strings.meshCoreTab));
        await tester.pumpAndSettle();
        final disconnect = find.byTooltip(strings.disconnectAction);
        expect(disconnect, findsOneWidget);
        await tester.tap(disconnect);
        await tester.pumpAndSettle();
        expect(find.text(strings.disconnectConfirmTitle), findsOneWidget);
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
      await tester.tap(find.text(strings.meshCoreTab));
      await tester.pumpAndSettle();

      expect(
        find.text(strings.connectedTo(model.device!.nodeName)),
        findsOneWidget,
      );
      expect(find.text(model.device!.name), findsWidgets);
      expect(find.text(model.device!.firmware), findsWidgets);
      _expectConnectedCardFits(tester, context: 'tablet');
      expect(find.text(strings.connectRadio), findsNothing);
    });

    testWidgets(
      'the connected heading is shown in full at a 360dp phone width',
      (tester) async {
        await _openMeshCoreAt(tester, width: 360, model: _connectedModel());
        expect(find.text('Heltec V3'), findsOneWidget);
        expect(find.text('v1.19.0-a292187'), findsOneWidget);
        final card = find.byKey(
          const ValueKey<String>('connected-card-content'),
        );
        expect(tester.getSize(card).height, lessThanOrEqualTo(72));
        final titleFinder = find.text(strings.connectedTo('goreth'));
        final paragraph = tester.renderObject<RenderParagraph>(titleFinder);
        expect(
          paragraph.didExceedMaxLines,
          isFalse,
          reason: 'the goreth heading is not ellipsized',
        );
        expect(
          tester.widget<Text>(titleFinder).overflow,
          isNot(TextOverflow.ellipsis),
        );
        _expectConnectedCardFits(tester, context: '360dp, 1x');
      },
    );

    for (final double textScale in <double>[1, 1.3]) {
      testWidgets(
        'the longest firmware node name fits at 360dp, text scale $textScale',
        (tester) async {
          expect(_longestNodeName.codeUnits, hasLength(31));
          await _openMeshCoreAt(
            tester,
            width: 360,
            model: _connectedModel(nodeName: _longestNodeName),
            textScale: textScale,
          );
          _expectConnectedCardFits(tester, context: '360dp, ${textScale}x');
        },
      );
    }

    testWidgets('the connected card does not overflow at 320dp with 2x text', (
      tester,
    ) async {
      for (final String nodeName in <String>['goreth', _longestNodeName]) {
        await _openMeshCoreAt(
          tester,
          width: 320,
          model: _connectedModel(nodeName: nodeName),
          textScale: 2,
        );
        _expectConnectedCardFits(tester, context: '320dp, 2x, $nodeName');
      }
    });
  });
}
