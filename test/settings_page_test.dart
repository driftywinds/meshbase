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
  await tester.tap(find.text(Strings.meshCoreTab));
  await tester.pumpAndSettle();
}

/// Checks the connected card fits without a RenderFlex overflow: the heading
/// gets the full remaining width beside the avatar and wraps to at most three
/// lines, while Disconnect sits beneath the details at a 48dp target. At the
/// 2x accessibility extreme the text may wrap further but not overflow.
void _expectConnectedCardFits(
  WidgetTester tester, {
  required String context,
  required bool fullHeading,
  bool extremeText = false,
}) {
  expect(tester.takeException(), isNull, reason: context);
  final details = find.byKey(const ValueKey<String>('connected-card-row'));
  final title = find.descendant(
    of: details,
    matching: find.textContaining('Connected to '),
  );
  expect(title, findsOneWidget, reason: context);
  final paragraph = tester.renderObject<RenderParagraph>(title);
  final text = tester.widget<Text>(title);
  final disconnect = find.widgetWithText(TextButton, Strings.disconnectAction);
  expect(disconnect, findsOneWidget, reason: context);
  final buttonRect = tester.getRect(disconnect);
  final semantics = tester.getSemantics(disconnect);
  final nodeData = semantics.getSemanticsData();
  final detailsRect = tester.getRect(details);
  final avatarRect = tester.getRect(
    find.descendant(of: details, matching: find.byType(MeshAvatar)),
  );
  final cardRect = tester.getRect(
    find.ancestor(of: details, matching: find.byType(MeshCard)).first,
  );
  final content = const EdgeInsets.symmetric(
    horizontal: MeshbaseSpace.lg,
    vertical: MeshbaseSpace.md,
  ).deflateRect(cardRect);
  final label = find.descendant(of: disconnect, matching: find.byType(Text));
  final labelParagraph = tester.renderObject<RenderParagraph>(label);

  if (fullHeading) {
    expect(
      paragraph.didExceedMaxLines,
      isFalse,
      reason: '$context: heading must not be truncated',
    );
    expect(text.overflow, isNot(TextOverflow.ellipsis), reason: context);
  }
  expect(text.maxLines, 3, reason: context);

  // Disconnect is reachable, named, operable and on its own line below the
  // title at the outer edge of the title column.
  expect(semantics.flagsCollection.isButton, isTrue, reason: context);
  expect(
    semantics.flagsCollection.isEnabled,
    ui.Tristate.isTrue,
    reason: context,
  );
  expect(nodeData.label, Strings.disconnectAction, reason: context);
  expect(nodeData.hasAction(SemanticsAction.tap), isTrue, reason: context);
  expect(buttonRect.height, greaterThanOrEqualTo(48), reason: context);
  expect(
    buttonRect.top,
    greaterThanOrEqualTo(detailsRect.bottom + MeshbaseSpace.xs),
    reason: context,
  );
  expect(content.right - buttonRect.right, MeshbaseSpace.lg, reason: context);
  expect(content.right - detailsRect.right, MeshbaseSpace.lg, reason: context);
  expect(buttonRect.bottom, lessThanOrEqualTo(content.bottom), reason: context);
  expect(
    detailsRect.bottom,
    lessThanOrEqualTo(content.bottom),
    reason: context,
  );

  // The heading owns the width to the right of its avatar and gap instead
  // of sharing the row with Disconnect. Probe that width: a smaller layout
  // could otherwise hide an ellipsis behind didExceedMaxLines.
  expect(
    tester.getRect(title).left - avatarRect.right,
    closeTo(MeshbaseSpace.md, 0.001),
    reason: context,
  );
  final available = content.right - tester.getRect(title).left;
  final probe = TextPainter(
    text: paragraph.text,
    textDirection: paragraph.textDirection,
    textScaler: paragraph.textScaler,
    locale: paragraph.locale,
    maxLines: paragraph.maxLines,
    textWidthBasis: paragraph.textWidthBasis,
  )..layout(maxWidth: available);
  addTearDown(probe.dispose);
  if (fullHeading) {
    expect(probe.didExceedMaxLines, isFalse, reason: context);
    expect(
      probe.height,
      closeTo(paragraph.size.height, 0.5),
      reason: '$context: actual paragraph was laid out at the full width',
    );
  }
  if (!extremeText) {
    expect(
      labelParagraph.didExceedMaxLines,
      isFalse,
      reason: '$context: Disconnect label',
    );
  }
  expect(
    (avatarRect.center.dy - detailsRect.center.dy).abs(),
    lessThan(1),
    reason: '$context: avatar centred on details',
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

    testWidgets('version has its own line on narrow screens', (tester) async {
      await _openMeshCoreAt(
        tester,
        width: 320,
        model: testModel(),
        textScale: 1.3,
      );
      await tester.tap(find.text(Strings.appTab));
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
      final label = tester.getRect(find.text(Strings.versionLabel));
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
        final disconnect = find.widgetWithText(
          TextButton,
          Strings.disconnectAction,
        );
        expect(disconnect, findsOneWidget);
        await tester.tap(disconnect);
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

      // The avatar stays on the details row's vertical centre. Disconnect
      // sits on its own line below the details; the heading no longer keeps
      // the node name on one line and may wrap.
      final row = find.byKey(const ValueKey<String>('connected-card-row'));
      final avatar = find.descendant(
        of: row,
        matching: find.byType(MeshAvatar),
      );
      expect(
        (tester.getCenter(avatar).dy - tester.getCenter(row).dy).abs(),
        lessThan(1),
      );
      expect(
        (tester.getCenter(disconnect).dy - tester.getCenter(row).dy).abs(),
        greaterThan(1),
        reason: 'Disconnect is below the details row',
      );
      final title = tester.widget<Text>(
        find.text(Strings.connectedTo(model.device!.nodeName)),
      );
      expect(title.maxLines, 3);
      expect(title.overflow, isNot(TextOverflow.ellipsis));
      expect(find.text(Strings.connectRadio), findsNothing);
    });

    testWidgets(
      'the connected heading is shown in full at a 360dp phone width',
      (tester) async {
        await _openMeshCoreAt(tester, width: 360, model: _connectedModel());
        expect(find.text('Heltec V3'), findsWidgets);
        expect(find.text('v1.19.0-a292187'), findsWidgets);
        final titleFinder = find.text(Strings.connectedTo('goreth'));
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
        _expectConnectedCardFits(
          tester,
          context: '360dp, 1x',
          fullHeading: true,
        );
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
          _expectConnectedCardFits(
            tester,
            context: '360dp, ${textScale}x',
            fullHeading: true,
          );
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
        _expectConnectedCardFits(
          tester,
          context: '320dp, 2x, $nodeName',
          fullHeading: false,
          extremeText: true,
        );
      }
    });
  });
}
