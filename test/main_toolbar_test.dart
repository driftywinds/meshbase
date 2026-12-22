import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/shell/home_shell.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/app/widgets/main_tab_toolbar.dart';
import 'package:meshbase/app/widgets/radio_advert_menu.dart';
import 'package:meshbase/core/app_model.dart';
import 'package:meshbase/core/app_store.dart';
import 'package:meshbase/core/radio/radio_controller.dart';
import 'package:meshbase/core/strings.dart';
import 'package:meshbase/core/toolbar_config.dart';
import 'package:meshbase/features/chats/chats_page.dart';
import 'package:meshbase/features/connect/connect_page.dart';
import 'package:meshbase/features/contacts/contacts_page.dart';
import 'package:meshbase/features/settings/settings_page.dart';
import 'package:meshbase/features/tools/signal_info.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'fixtures.dart';
import 'map_helpers.dart';

Widget _app(Widget home) =>
    MaterialApp(theme: MeshbaseTheme.dark(), home: home);

const ValueKey<String> _bluetoothKey = ValueKey<String>('toolbar-bluetooth');
const ValueKey<String> _signalKey = ValueKey<String>('toolbar-signal-info');
const ValueKey<String> _scanKey = ValueKey<String>('toolbar-lora-scan');

ValueKey<String> _toggleKey(ToolbarAction action) =>
    ValueKey<String>('toolbar-toggle-${action.name}');

ValueKey<String> _handleKey(ToolbarAction action) =>
    ValueKey<String>('toolbar-handle-${action.name}');

Future<void> _tapTab(WidgetTester tester, String label) async {
  await tester.tap(
    find.descendant(of: find.byType(NavigationBar), matching: find.text(label)),
  );
  await tester.pumpAndSettle();
}

Future<void> _openAppSettings(
  WidgetTester tester,
  AppModel model, {
  RadioController? controller,
  Size size = const Size(480, 1600),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    _app(SettingsPage(model: model, controller: controller)),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text(strings.appTab));
  await tester.pumpAndSettle();
  await tester.dragUntilVisible(
    find.text(strings.sectionToolbar),
    find.text(strings.sectionAppearance),
    const Offset(0, -240),
  );
  await Scrollable.ensureVisible(
    tester.element(find.text(strings.sectionToolbar)),
    alignment: 0.4,
  );
  await tester.pumpAndSettle();
}

Future<AppStore> _memoryStore() async {
  final db = await databaseFactoryFfiNoIsolate.openDatabase(
    inMemoryDatabasePath,
    options: OpenDatabaseOptions(
      version: AppStore.schemaVersion,
      onCreate: (Database db, int version) => AppStore.createSchema(db),
    ),
  );
  return AppStore(db);
}

Future<void> _waitForStoredConfig(
  WidgetTester tester,
  AppStore store,
  ToolbarConfig expected,
) async {
  await tester.runAsync(() async {
    for (var attempt = 0; attempt < 100; attempt++) {
      if (await store.loadToolbarConfig() == expected) return;
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
  });
  expect(await store.loadToolbarConfig(), expected);
}

const List<ToolbarAction> _allActions = <ToolbarAction>[
  ToolbarAction.bluetooth,
  ToolbarAction.signalInfo,
  ToolbarAction.loraScan,
];

ValueKey<String> _rowKey(ToolbarAction action) =>
    ValueKey<String>('toolbar-row-${action.name}');

ValueKey<String> _moveKey(ToolbarAction action) =>
    ValueKey<String>('toolbar-move-${action.name}');

Future<void> _moveViaMenu(
  WidgetTester tester,
  ToolbarAction action,
  String label,
  List<String> offered,
) async {
  final button = find.byKey(_moveKey(action));
  await tester.ensureVisible(button);
  await tester.pumpAndSettle();
  await tester.tap(button);
  await tester.pumpAndSettle();
  final items = find.byWidgetPredicate(
    (Widget widget) => widget is PopupMenuItem<int>,
  );
  final labels = <String>[
    for (final item in tester.widgetList<PopupMenuItem<int>>(items))
      tester
          .widget<Text>(
            find.descendant(
              of: find.byWidget(item),
              matching: find.byType(Text),
            ),
          )
          .data!,
  ];
  expect(labels, orderedEquals(offered));
  await tester.tap(
    find.descendant(of: items, matching: find.text(label)).first,
  );
  await tester.pumpAndSettle();
}

void _moveViaSemantics(
  WidgetTester tester,
  SemanticsOwner owner,
  ToolbarAction action,
  String label,
) {
  final row = tester.getSemantics(find.byKey(_rowKey(action)));
  final id = CustomSemanticsAction.getIdentifier(
    CustomSemanticsAction(label: label),
  );
  expect(
    row.getSemanticsData().customSemanticsActionIds,
    contains(id),
    reason: '${action.name} exposes $label',
  );
  owner.performAction(row.id, SemanticsAction.customAction, id);
}

void _expectToolbarOrder(WidgetTester tester, List<ToolbarAction> expected) {
  final expectedNames = expected.map((ToolbarAction a) => a.name).toList();
  final actualNames = [
    for (final action in expected) _rowPosition(tester, action),
  ]..sort((a, b) => a.$1.compareTo(b.$1));
  expect(actualNames.map((a) => a.$2).toList(), expectedNames);
}

(double, String) _rowPosition(WidgetTester tester, ToolbarAction action) {
  final row = find.byKey(_rowKey(action));
  expect(row, findsOneWidget);
  return (tester.getRect(row).top, action.name);
}

void main() {
  testWidgets(
    '360dp Chats aligns Search then Outbox with configurable actions in saved order',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 800);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final model = testModel()
        ..setToolbarConfig(
          const ToolbarConfig([
            ToolbarAction.loraScan,
            ToolbarAction.signalInfo,
            ToolbarAction.bluetooth,
          ]),
        );
      await tester.pumpWidget(
        _app(ChatsPage(model: model, controller: RadioController(model))),
      );
      await tester.pumpAndSettle();
      final centers = [
        for (final target in [
          find.byTooltip(strings.searchMessagesTitle),
          find.byTooltip('Outbox'),
          find.byKey(_scanKey),
          find.byKey(_signalKey),
          find.byKey(_bluetoothKey),
          find.byType(RadioAdvertMenu),
        ])
          tester.getCenter(target),
      ];
      for (var i = 1; i < centers.length; i++) {
        expect(centers[i].dy, centers.first.dy);
        expect(centers[i].dx - centers[i - 1].dx, 44);
      }
      expect(
        centers.first.dx - tester.getTopRight(find.text(strings.tabChats)).dx,
        greaterThan(25),
      );
      await tester.tap(find.byTooltip('Outbox'));
      await tester.pumpAndSettle();
      expect(find.text('No pending messages'), findsOneWidget);
    },
  );
  sqfliteFfiInit();

  group('universal main-tab toolbar', () {
    testWidgets('advert menu and default icons appear on all four main tabs', (
      tester,
    ) async {
      final tiles = FakeMapTileProvider();
      final model = testModel();
      final controller = RadioController(model);
      await tester.pumpWidget(
        _app(
          HomeShell(
            model: model,
            controller: controller,
            mapTileProvider: tiles,
          ),
        ),
      );
      await tester.pumpAndSettle();

      for (final String title in <String>[
        strings.tabChats,
        strings.tabContacts,
        strings.tabMap,
        strings.tabSettings,
      ]) {
        if (title != strings.tabChats) await _tapTab(tester, title);
        final appBar = find.byType(AppBar);
        expect(
          find.descendant(of: appBar, matching: find.byType(MainTabToolbar)),
          findsOneWidget,
        );
        expect(
          find.descendant(of: appBar, matching: find.byType(RadioAdvertMenu)),
          findsOneWidget,
          reason: 'advert menu on $title',
        );
        expect(
          find.descendant(of: appBar, matching: find.byKey(_bluetoothKey)),
          findsOneWidget,
          reason: 'Bluetooth default on $title',
        );
        expect(
          find.descendant(of: appBar, matching: find.byKey(_signalKey)),
          findsOneWidget,
          reason: 'Signal default on $title',
        );
        expect(
          find.descendant(of: appBar, matching: find.byKey(_scanKey)),
          findsNothing,
          reason: 'LoRa scan off by default on $title',
        );
      }
      // The advert menu is never rendered as a configurable checkbox.
      expect(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.byType(Checkbox),
        ),
        findsNothing,
      );
    });

    testWidgets('every optional icon can be selected and all three appear', (
      tester,
    ) async {
      final model = testModel();
      model.setToolbarConfig(
        const ToolbarConfig(<ToolbarAction>[
          ToolbarAction.loraScan,
          ToolbarAction.bluetooth,
          ToolbarAction.signalInfo,
        ]),
      );
      final controller = RadioController(model);
      final tiles = FakeMapTileProvider();
      await tester.pumpWidget(
        _app(
          HomeShell(
            model: model,
            controller: controller,
            mapTileProvider: tiles,
          ),
        ),
      );
      await tester.pumpAndSettle();

      for (final String title in <String>[
        strings.tabChats,
        strings.tabContacts,
        strings.tabMap,
        strings.tabSettings,
      ]) {
        if (title != strings.tabChats) await _tapTab(tester, title);
        final appBar = find.byType(AppBar);
        expect(
          find.descendant(of: appBar, matching: find.byKey(_bluetoothKey)),
          findsOneWidget,
        );
        expect(
          find.descendant(of: appBar, matching: find.byKey(_signalKey)),
          findsOneWidget,
        );
        expect(
          find.descendant(of: appBar, matching: find.byKey(_scanKey)),
          findsOneWidget,
        );
        expect(
          find.descendant(of: appBar, matching: find.byType(RadioAdvertMenu)),
          findsOneWidget,
        );
        // Selected order is Scan, Bluetooth, Signal, then the advert menu.
        final scanX = tester
            .getTopLeft(
              find.descendant(of: appBar, matching: find.byKey(_scanKey)),
            )
            .dx;
        final btX = tester
            .getTopLeft(
              find.descendant(of: appBar, matching: find.byKey(_bluetoothKey)),
            )
            .dx;
        final signalX = tester
            .getTopLeft(
              find.descendant(of: appBar, matching: find.byKey(_signalKey)),
            )
            .dx;
        final menuX = tester
            .getTopLeft(
              find.descendant(
                of: appBar,
                matching: find.byType(RadioAdvertMenu),
              ),
            )
            .dx;
        expect(scanX, lessThan(btX));
        expect(btX, lessThan(signalX));
        expect(signalX, lessThan(menuX));
      }
    });

    testWidgets('the advert menu is always present with no optional icons', (
      tester,
    ) async {
      final model = testModel();
      model.setToolbarConfig(const ToolbarConfig(<ToolbarAction>[]));
      final controller = RadioController(model);
      await tester.pumpWidget(
        _app(
          HomeShell(
            model: model,
            controller: controller,
            mapTileProvider: FakeMapTileProvider(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      for (final String title in <String>[
        strings.tabChats,
        strings.tabContacts,
        strings.tabMap,
        strings.tabSettings,
      ]) {
        if (title != strings.tabChats) await _tapTab(tester, title);
        final appBar = find.byType(AppBar);
        expect(
          find.descendant(of: appBar, matching: find.byType(MainTabToolbar)),
          findsOneWidget,
        );
        expect(
          find.descendant(of: appBar, matching: find.byType(RadioAdvertMenu)),
          findsOneWidget,
        );
        expect(find.byKey(_bluetoothKey), findsNothing);
        expect(find.byKey(_signalKey), findsNothing);
        expect(find.byKey(_scanKey), findsNothing);
      }
    });

    testWidgets('pushed screens keep their own app bar without the toolbar', (
      tester,
    ) async {
      final model = testModel();
      final controller = RadioController(model);
      model.setToolbarConfig(
        const ToolbarConfig(<ToolbarAction>[
          ToolbarAction.bluetooth,
          ToolbarAction.loraScan,
        ]),
      );
      await tester.pumpWidget(
        _app(ContactsPage(model: model, controller: controller)),
      );

      expect(find.byType(MainTabToolbar), findsOneWidget);
      await tester.tap(find.byKey(_scanKey));
      await tester.pumpAndSettle();
      expect(find.text(strings.loraScanTitle), findsOneWidget);
      expect(find.byType(MainTabToolbar), findsNothing);
      expect(find.byType(RadioAdvertMenu), findsNothing);

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byType(MainTabToolbar), findsOneWidget);

      await tester.pumpWidget(
        _app(ChatsPage(model: model, controller: controller)),
      );
      await tester.tap(find.byTooltip(strings.searchMessagesTitle));
      await tester.pumpAndSettle();
      expect(find.text(strings.searchMessagesTitle), findsOneWidget);
      expect(find.byType(MainTabToolbar), findsNothing);
      expect(find.byType(RadioAdvertMenu), findsNothing);
    });

    testWidgets('onboarding has no main-tab toolbar', (tester) async {
      final controller = RadioController(AppModel());
      await tester.pumpWidget(
        _app(ConnectPage(controller: controller, onboarding: true)),
      );
      await tester.pumpAndSettle();
      expect(find.text(strings.connectRadio), findsOneWidget);
      expect(find.byType(MainTabToolbar), findsNothing);
      expect(find.byType(RadioAdvertMenu), findsNothing);
    });

    testWidgets('all three icons fit a 320 dp phone app bar on every tab', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final model = testModel();
      model.setToolbarConfig(
        const ToolbarConfig(<ToolbarAction>[
          ToolbarAction.bluetooth,
          ToolbarAction.signalInfo,
          ToolbarAction.loraScan,
        ]),
      );
      final controller = RadioController(model);
      await tester.pumpWidget(
        _app(
          HomeShell(
            model: model,
            controller: controller,
            mapTileProvider: FakeMapTileProvider(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      for (final String title in <String>[
        strings.tabChats,
        strings.tabContacts,
        strings.tabMap,
        strings.tabSettings,
      ]) {
        if (title != strings.tabChats) await _tapTab(tester, title);
        expect(tester.takeException(), isNull, reason: 'narrow $title');
        final appBar = find.byType(AppBar);
        expect(
          find.descendant(of: appBar, matching: find.byType(RadioAdvertMenu)),
          findsOneWidget,
        );
        expect(
          find.descendant(of: appBar, matching: find.byKey(_bluetoothKey)),
          findsOneWidget,
        );
        expect(
          find.descendant(of: appBar, matching: find.byKey(_signalKey)),
          findsOneWidget,
        );
        expect(
          find.descendant(of: appBar, matching: find.byKey(_scanKey)),
          findsOneWidget,
        );
      }
    });
  });

  group('toolbar actions', () {
    testWidgets(
      'radio connection stays identified in every state and shares its '
      'confirmation with Settings',
      (tester) async {
        final model = testModel();
        final controller = RadioController(model);
        final semantics = tester.ensureSemantics();
        await tester.pumpWidget(
          _app(MainTabToolbar(model: model, controller: controller)),
        );
        await tester.pump();
        expect(find.byTooltip(strings.radioConnectionTooltip), findsOneWidget);
        expect(
          find.bySemanticsLabel(RegExp(strings.radioConnectedState)),
          findsOneWidget,
        );
        model.setConnection(RadioConnection.disconnected);
        await tester.pump();
        expect(
          find.bySemanticsLabel(RegExp(strings.radioNotConnectedState)),
          findsOneWidget,
        );
        model.setConnection(RadioConnection.connecting);
        await tester.pump();
        expect(
          find.bySemanticsLabel(
            RegExp(strings.radioConnectingTooltip.split(': ').last),
          ),
          findsOneWidget,
        );
        model.setConnection(RadioConnection.connected);
        await tester.pump();
        await tester.tap(find.byTooltip(strings.radioConnectionTooltip));
        await tester.pumpAndSettle();
        expect(find.text(strings.disconnectConfirmTitle), findsOneWidget);
        expect(
          find.textContaining('no ACK will not be retried'),
          findsOneWidget,
        );
        await tester.tap(
          find.byKey(const ValueKey<String>('radio-disconnect-confirm')),
        );
        await tester.pumpAndSettle();
        expect(model.connection, RadioConnection.disconnected);
        semantics.dispose();
      },
    );

    testWidgets(
      'Bluetooth keeps disconnect confirmation on Chats without a duplicate',
      (tester) async {
        final model = testModel();
        final controller = RadioController(model);
        await tester.pumpWidget(
          _app(ChatsPage(model: model, controller: controller)),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(_bluetoothKey), findsOneWidget);
        expect(find.byIcon(Icons.bluetooth_connected), findsOneWidget);
        expect(find.byTooltip(strings.connectedTooltip), findsOneWidget);

        await tester.tap(find.byKey(_bluetoothKey));
        await tester.pumpAndSettle();
        expect(find.text(strings.disconnectConfirmTitle), findsOneWidget);

        await tester.tap(find.text(strings.cancelAction));
        await tester.pumpAndSettle();
        expect(model.connection, RadioConnection.connected);

        await tester.tap(find.byKey(_bluetoothKey));
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey<String>('radio-disconnect-confirm')),
        );
        await tester.pumpAndSettle();

        expect(model.connection, RadioConnection.disconnected);
        expect(find.byIcon(Icons.bluetooth_disabled), findsOneWidget);
        expect(find.byIcon(Icons.bluetooth_connected), findsNothing);
        expect(find.byTooltip(strings.notConnectedTooltip), findsOneWidget);
      },
    );

    testWidgets('Bluetooth connect/disconnect works from another main tab', (
      tester,
    ) async {
      final model = testModel();
      final controller = RadioController(model);
      await tester.pumpWidget(
        _app(ContactsPage(model: model, controller: controller)),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(_bluetoothKey), findsOneWidget);
      expect(find.byIcon(Icons.bluetooth_connected), findsOneWidget);
      await tester.tap(find.byKey(_bluetoothKey));
      await tester.pumpAndSettle();
      await tester.tap(find.text(strings.disconnectAction));
      await tester.pumpAndSettle();
      expect(model.connection, RadioConnection.disconnected);
      expect(find.byIcon(Icons.bluetooth_disabled), findsOneWidget);

      await tester.tap(find.byKey(_bluetoothKey));
      await tester.pumpAndSettle();
      expect(find.text(strings.connectRadio), findsOneWidget);
      expect(find.text(strings.scanForRadios), findsOneWidget);
    });

    testWidgets(
      'disabling Bluetooth removes it from Chats, which used to own a copy',
      (tester) async {
        final model = testModel();
        final controller = RadioController(model);
        model.setToolbarConfig(
          const ToolbarConfig(<ToolbarAction>[ToolbarAction.signalInfo]),
        );
        await tester.pumpWidget(
          _app(ChatsPage(model: model, controller: controller)),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(_bluetoothKey), findsNothing);
        expect(find.byKey(_signalKey), findsOneWidget);
        expect(find.byIcon(Icons.bluetooth_connected), findsNothing);
        expect(find.byIcon(Icons.bluetooth_disabled), findsNothing);
        expect(find.byType(RadioAdvertMenu), findsOneWidget);
      },
    );

    testWidgets(
      'Signal info opens the existing sheet and shows the no-radio state',
      (tester) async {
        final model = AppModel();
        final controller = RadioController(model);
        await tester.pumpWidget(
          _app(ContactsPage(model: model, controller: controller)),
        );

        await tester.tap(find.byKey(_signalKey));
        await tester.pumpAndSettle();
        expect(find.byType(SignalInfoSheet), findsOneWidget);
        expect(find.text(strings.signalNoRadioTitle), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(SignalInfoSheet),
            matching: find.byType(MainTabToolbar),
          ),
          findsNothing,
        );
        await tester.tap(
          find.byKey(const ValueKey<String>('signal-info-close')),
        );
        await tester.pumpAndSettle();
        expect(find.byType(SignalInfoSheet), findsNothing);
      },
    );

    testWidgets(
      'LoRa scan opens the existing screen and disconnected controls are honest',
      (tester) async {
        final model = AppModel();
        model.setToolbarConfig(
          const ToolbarConfig(<ToolbarAction>[
            ToolbarAction.bluetooth,
            ToolbarAction.signalInfo,
            ToolbarAction.loraScan,
          ]),
        );
        await tester.pumpWidget(_app(ChatsPage(model: model)));
        final semantics = tester.ensureSemantics();

        final bluetooth = tester.widget<IconButton>(
          find.descendant(
            of: find.byKey(_bluetoothKey),
            matching: find.byType(IconButton),
          ),
        );
        expect(bluetooth.onPressed, isNull);
        expect(
          find.bySemanticsLabel(RegExp(strings.radioNotConnectedState)),
          findsOneWidget,
        );

        await tester.tap(find.byKey(_scanKey));
        await tester.pumpAndSettle();
        expect(find.text(strings.loraScanTitle), findsOneWidget);
        expect(find.text(strings.loraScanDisconnected), findsOneWidget);
        expect(find.byType(MainTabToolbar), findsNothing);
        semantics.dispose();
      },
    );
  });

  group('Settings App toolbar configuration', () {
    testWidgets('the App tab shows checkboxes, defaults and hints only there', (
      tester,
    ) async {
      final model = testModel();
      await _openAppSettings(tester, model);

      expect(find.text(strings.sectionToolbar), findsOneWidget);
      expect(find.text(strings.toolbarTitle), findsOneWidget);
      expect(find.text(strings.toolbarHint), findsOneWidget);
      for (final String label in <String>[
        strings.toolbarBluetoothLabel,
        strings.toolbarSignalLabel,
        strings.toolbarScanLabel,
        strings.toolbarBluetoothHint,
        strings.toolbarSignalHint,
        strings.toolbarScanHint,
      ]) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      // Exactly the three optional icons are checkboxes; the advert menu is
      // not offered as a toggle.
      expect(find.byType(Checkbox), findsNWidgets(3));
      Checkbox checkbox(ToolbarAction action) =>
          tester.widget<Checkbox>(find.byKey(_toggleKey(action)));
      expect(checkbox(ToolbarAction.bluetooth).value, isTrue);
      expect(checkbox(ToolbarAction.signalInfo).value, isTrue);
      expect(checkbox(ToolbarAction.loraScan).value, isFalse);
      expect(find.byKey(_handleKey(ToolbarAction.bluetooth)), findsOneWidget);
      expect(find.byKey(_handleKey(ToolbarAction.signalInfo)), findsOneWidget);
      expect(find.byKey(_handleKey(ToolbarAction.loraScan)), findsNothing);
    });

    testWidgets(
      'checkbox selection supports any subset, including all and none',
      (tester) async {
        final model = testModel();
        await _openAppSettings(tester, model);

        Checkbox checkbox(ToolbarAction action) =>
            tester.widget<Checkbox>(find.byKey(_toggleKey(action)));
        void expectActions(List<ToolbarAction> actions) {
          expect(model.toolbarConfig.actions, actions);
          for (final action in ToolbarAction.values) {
            expect(
              checkbox(action).value,
              actions.contains(action),
              reason: action.name,
            );
            expect(
              find.byKey(_handleKey(action)),
              actions.contains(action) ? findsOneWidget : findsNothing,
              reason: '${action.name} handle',
            );
          }
          // The open Settings app bar rebuilds from the same live model.
          final appBar = find.byType(AppBar);
          for (final (ToolbarAction action, ValueKey<String> key)
              in <(ToolbarAction, ValueKey<String>)>[
                (ToolbarAction.bluetooth, _bluetoothKey),
                (ToolbarAction.signalInfo, _signalKey),
                (ToolbarAction.loraScan, _scanKey),
              ]) {
            expect(
              find.descendant(of: appBar, matching: find.byKey(key)),
              actions.contains(action) ? findsOneWidget : findsNothing,
              reason: '${action.name} in the app bar',
            );
          }
        }

        expectActions(<ToolbarAction>[
          ToolbarAction.bluetooth,
          ToolbarAction.signalInfo,
        ]);

        await tester.tap(find.byKey(_toggleKey(ToolbarAction.bluetooth)));
        await tester.pump();
        expectActions(<ToolbarAction>[ToolbarAction.signalInfo]);

        await tester.tap(find.byKey(_toggleKey(ToolbarAction.loraScan)));
        await tester.pump();
        expectActions(<ToolbarAction>[
          ToolbarAction.signalInfo,
          ToolbarAction.loraScan,
        ]);

        await tester.tap(find.byKey(_toggleKey(ToolbarAction.bluetooth)));
        await tester.pump();
        expectActions(<ToolbarAction>[
          ToolbarAction.signalInfo,
          ToolbarAction.loraScan,
          ToolbarAction.bluetooth,
        ]);

        await tester.tap(find.byKey(_toggleKey(ToolbarAction.signalInfo)));
        await tester.pump();
        expectActions(<ToolbarAction>[
          ToolbarAction.loraScan,
          ToolbarAction.bluetooth,
        ]);

        await tester.tap(find.byKey(_toggleKey(ToolbarAction.loraScan)));
        await tester.pump();
        await tester.tap(find.byKey(_toggleKey(ToolbarAction.bluetooth)));
        await tester.pump();
        expectActions(const <ToolbarAction>[]);
        // The advert menu still exists on the open tab while every optional
        // icon is unchecked.
        expect(
          find.descendant(
            of: find.byType(AppBar),
            matching: find.byType(RadioAdvertMenu),
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets('toggling in Settings persists and rebuilds an open tab', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(480, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final store = await _memoryStore();
      final model = testModel();
      final controller = RadioController(model, store: store);
      await tester.pumpWidget(
        _app(
          HomeShell(
            model: model,
            controller: controller,
            mapTileProvider: FakeMapTileProvider(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await _tapTab(tester, strings.tabContacts);
      final contactsBar = find.byType(AppBar);
      expect(
        find.descendant(of: contactsBar, matching: find.byKey(_bluetoothKey)),
        findsOneWidget,
      );
      expect(
        find.descendant(of: contactsBar, matching: find.byKey(_scanKey)),
        findsNothing,
      );

      await _tapTab(tester, strings.tabSettings);
      await tester.tap(find.text(strings.appTab));
      await tester.pumpAndSettle();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
      await tester.ensureVisible(
        find.byKey(_toggleKey(ToolbarAction.loraScan)),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(_toggleKey(ToolbarAction.loraScan)));
      await tester.pump();
      await tester.ensureVisible(
        find.byKey(_toggleKey(ToolbarAction.signalInfo)),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(_toggleKey(ToolbarAction.signalInfo)));
      await tester.pump();

      const expected = ToolbarConfig(<ToolbarAction>[
        ToolbarAction.bluetooth,
        ToolbarAction.loraScan,
      ]);
      expect(model.toolbarConfig, expected);
      await _waitForStoredConfig(tester, store, expected);

      // The Contacts tab was already mounted before Settings changed the
      // preference: switching back shows the rebuilt toolbar without a
      // restart.
      await _tapTab(tester, strings.tabContacts);
      final appBar = find.byType(AppBar);
      expect(
        find.descendant(of: appBar, matching: find.byKey(_bluetoothKey)),
        findsOneWidget,
      );
      expect(
        find.descendant(of: appBar, matching: find.byKey(_signalKey)),
        findsNothing,
      );
      expect(
        find.descendant(of: appBar, matching: find.byKey(_scanKey)),
        findsOneWidget,
      );
      final bluetoothX = tester
          .getTopLeft(
            find.descendant(of: appBar, matching: find.byKey(_bluetoothKey)),
          )
          .dx;
      final scanX = tester
          .getTopLeft(
            find.descendant(of: appBar, matching: find.byKey(_scanKey)),
          )
          .dx;
      expect(bluetoothX, lessThan(scanX));
      await store.close();
    });

    testWidgets(
      'dragging a selected icon handle reorders the optional toolbar icons',
      (tester) async {
        final store = await _memoryStore();
        final model = testModel();
        final controller = RadioController(model, store: store);
        await _openAppSettings(tester, model, controller: controller);
        const expectedDefault = ToolbarConfig(<ToolbarAction>[
          ToolbarAction.bluetooth,
          ToolbarAction.signalInfo,
        ]);
        expect(model.toolbarConfig, expectedDefault);

        final bluetoothRow = find.byKey(
          const ValueKey<String>('toolbar-row-bluetooth'),
        );
        final signalRow = find.byKey(
          const ValueKey<String>('toolbar-row-signalInfo'),
        );
        // The preceding settings depend on which tools are available. Scroll
        // both rows into view before dragging, as a phone user would.
        await Scrollable.ensureVisible(
          tester.element(signalRow),
          alignment: 0.5,
        );
        await tester.pumpAndSettle();
        expect(bluetoothRow.hitTestable(), findsOneWidget);
        expect(signalRow.hitTestable(), findsOneWidget);
        final start = tester.getCenter(
          find.byKey(_handleKey(ToolbarAction.bluetooth)),
        );
        final rowDistance =
            tester.getCenter(signalRow).dy - tester.getCenter(bluetoothRow).dy;
        final gesture = await tester.startGesture(start);
        await tester.pump();
        await gesture.moveBy(Offset(0, rowDistance * 0.6));
        await tester.pump(const Duration(milliseconds: 50));
        await gesture.moveBy(Offset(0, rowDistance * 0.6));
        await tester.pumpAndSettle();
        await gesture.up();
        await tester.pumpAndSettle();

        const expected = ToolbarConfig(<ToolbarAction>[
          ToolbarAction.signalInfo,
          ToolbarAction.bluetooth,
        ]);
        expect(model.toolbarConfig, expected);
        await _waitForStoredConfig(tester, store, expected);
        // The open Settings app bar reflects the new order.
        final appBar = find.byType(AppBar);
        final signalX = tester
            .getTopLeft(
              find.descendant(of: appBar, matching: find.byKey(_signalKey)),
            )
            .dx;
        final bluetoothX = tester
            .getTopLeft(
              find.descendant(of: appBar, matching: find.byKey(_bluetoothKey)),
            )
            .dx;
        expect(signalX, lessThan(bluetoothX));
        await store.close();
      },
    );

    testWidgets('the settings list shows the saved order after restart', (
      tester,
    ) async {
      final store = await _memoryStore();
      const saved = ToolbarConfig(<ToolbarAction>[
        ToolbarAction.loraScan,
        ToolbarAction.signalInfo,
      ]);
      await store.saveToolbarConfig(saved);
      final model = AppModel();
      final controller = RadioController(model, store: store);
      await tester.runAsync(() => controller.restore());
      await _openAppSettings(tester, model, controller: controller);

      expect(model.toolbarConfig, saved);
      Checkbox checkbox(ToolbarAction action) =>
          tester.widget<Checkbox>(find.byKey(_toggleKey(action)));
      expect(checkbox(ToolbarAction.loraScan).value, isTrue);
      expect(checkbox(ToolbarAction.signalInfo).value, isTrue);
      expect(checkbox(ToolbarAction.bluetooth).value, isFalse);

      final scanY = tester
          .getCenter(find.byKey(const ValueKey<String>('toolbar-row-loraScan')))
          .dy;
      final signalY = tester
          .getCenter(
            find.byKey(const ValueKey<String>('toolbar-row-signalInfo')),
          )
          .dy;
      final bluetoothY = tester
          .getCenter(
            find.byKey(const ValueKey<String>('toolbar-row-bluetooth')),
          )
          .dy;
      expect(scanY, lessThan(signalY));
      expect(signalY, lessThan(bluetoothY));
      expect(find.byKey(_handleKey(ToolbarAction.loraScan)), findsOneWidget);
      expect(find.byKey(_handleKey(ToolbarAction.signalInfo)), findsOneWidget);
      expect(find.byKey(_handleKey(ToolbarAction.bluetooth)), findsNothing);
      await store.close();
    });

    testWidgets(
      'dragging a selected icon handle exposes a 48dp drag target and menu',
      (tester) async {
        final model = testModel();
        model.setToolbarConfig(
          const ToolbarConfig(<ToolbarAction>[..._allActions]),
        );
        await _openAppSettings(tester, model);
        for (final action in _allActions) {
          final row = find.byKey(_rowKey(action));
          await tester.ensureVisible(row);
          await tester.pumpAndSettle();
          final rowRect = tester.getRect(row);
          final handleRect = tester.getRect(find.byKey(_handleKey(action)));
          final menuRect = tester.getRect(find.byKey(_moveKey(action)));
          expect(handleRect.width, greaterThanOrEqualTo(48));
          expect(handleRect.height, greaterThanOrEqualTo(48));
          expect(menuRect.width, greaterThanOrEqualTo(48));
          expect(menuRect.height, greaterThanOrEqualTo(48));
          expect(rowRect.contains(handleRect.center), isTrue);
          expect(rowRect.contains(menuRect.center), isTrue);
          expect(handleRect.overlaps(menuRect), isFalse);
        }
      },
    );

    testWidgets(
      'Move down and Move up in a selected row menu reorder it and persist',
      (tester) async {
        final store = await _memoryStore();
        final model = testModel();
        final controller = RadioController(model, store: store);
        const initial = ToolbarConfig(<ToolbarAction>[..._allActions]);
        model.setToolbarConfig(initial);
        await store.saveToolbarConfig(initial);
        await _openAppSettings(tester, model, controller: controller);
        await _moveViaMenu(
          tester,
          ToolbarAction.bluetooth,
          strings.moveDownAction,
          <String>[strings.moveDownAction],
        );
        _expectToolbarOrder(tester, [
          ToolbarAction.signalInfo,
          ToolbarAction.bluetooth,
          ToolbarAction.loraScan,
        ]);
        await _waitForStoredConfig(tester, store, model.toolbarConfig);
        await _moveViaMenu(
          tester,
          ToolbarAction.bluetooth,
          strings.moveDownAction,
          <String>[strings.moveDownAction, strings.moveUpAction],
        );
        _expectToolbarOrder(tester, [
          ToolbarAction.signalInfo,
          ToolbarAction.loraScan,
          ToolbarAction.bluetooth,
        ]);
        await _waitForStoredConfig(tester, store, model.toolbarConfig);
        await _moveViaMenu(
          tester,
          ToolbarAction.signalInfo,
          strings.moveDownAction,
          <String>[strings.moveDownAction],
        );
        _expectToolbarOrder(tester, [
          ToolbarAction.loraScan,
          ToolbarAction.signalInfo,
          ToolbarAction.bluetooth,
        ]);
        await _waitForStoredConfig(tester, store, model.toolbarConfig);
        await _moveViaMenu(
          tester,
          ToolbarAction.bluetooth,
          strings.moveUpAction,
          <String>[strings.moveUpAction],
        );
        _expectToolbarOrder(tester, [
          ToolbarAction.loraScan,
          ToolbarAction.bluetooth,
          ToolbarAction.signalInfo,
        ]);
        await _waitForStoredConfig(tester, store, model.toolbarConfig);
        await _moveViaMenu(
          tester,
          ToolbarAction.loraScan,
          strings.moveDownAction,
          <String>[strings.moveDownAction],
        );
        _expectToolbarOrder(tester, [
          ToolbarAction.bluetooth,
          ToolbarAction.loraScan,
          ToolbarAction.signalInfo,
        ]);
        await _waitForStoredConfig(tester, store, model.toolbarConfig);
        await store.close();
      },
    );
    testWidgets(
      'custom semantics move actions reorder the first, middle and last icon and save',
      (tester) async {
        final semantics = tester.ensureSemantics();
        final store = await _memoryStore();
        final model = testModel();
        final controller = RadioController(model, store: store);
        const initial = ToolbarConfig(<ToolbarAction>[..._allActions]);
        model.setToolbarConfig(initial);
        await store.saveToolbarConfig(initial);
        await _openAppSettings(tester, model, controller: controller);
        final owner = tester.binding.renderViews.first.owner!.semanticsOwner!;
        _moveViaSemantics(
          tester,
          owner,
          ToolbarAction.bluetooth,
          strings.moveDownAction,
        );
        await tester.pumpAndSettle();
        _expectToolbarOrder(tester, [
          ToolbarAction.signalInfo,
          ToolbarAction.bluetooth,
          ToolbarAction.loraScan,
        ]);
        await _waitForStoredConfig(tester, store, model.toolbarConfig);
        _moveViaSemantics(
          tester,
          owner,
          ToolbarAction.bluetooth,
          strings.moveUpAction,
        );
        await tester.pumpAndSettle();
        _expectToolbarOrder(tester, _allActions);
        await _waitForStoredConfig(tester, store, model.toolbarConfig);
        _moveViaSemantics(
          tester,
          owner,
          ToolbarAction.loraScan,
          strings.moveUpAction,
        );
        await tester.pumpAndSettle();
        _expectToolbarOrder(tester, [
          ToolbarAction.bluetooth,
          ToolbarAction.loraScan,
          ToolbarAction.signalInfo,
        ]);
        await _waitForStoredConfig(tester, store, model.toolbarConfig);
        semantics.dispose();
        await store.close();
      },
    );

    testWidgets(
      'moving one of two selected icons keeps the unselected row out',
      (tester) async {
        final store = await _memoryStore();
        final model = testModel();
        final controller = RadioController(model, store: store);
        const initial = ToolbarConfig(<ToolbarAction>[
          ToolbarAction.bluetooth,
          ToolbarAction.signalInfo,
        ]);
        model.setToolbarConfig(initial);
        await store.saveToolbarConfig(initial);
        await _openAppSettings(tester, model, controller: controller);
        await _moveViaMenu(
          tester,
          ToolbarAction.bluetooth,
          strings.moveDownAction,
          <String>[strings.moveDownAction],
        );
        _expectToolbarOrder(tester, [
          ToolbarAction.signalInfo,
          ToolbarAction.bluetooth,
        ]);
        expect(
          model.toolbarConfig.actions,
          isNot(contains(ToolbarAction.loraScan)),
        );
        expect(find.byKey(_handleKey(ToolbarAction.loraScan)), findsNothing);
        await _waitForStoredConfig(tester, store, model.toolbarConfig);
        await store.close();
      },
    );
    testWidgets('the toolbar configuration fits a 360 dp phone width', (
      tester,
    ) async {
      final model = testModel();
      await _openAppSettings(tester, model, size: const Size(360, 1600));
      expect(tester.takeException(), isNull);
      expect(find.text(strings.sectionToolbar), findsOneWidget);
      expect(find.text(strings.toolbarHint), findsOneWidget);
      expect(find.byType(Checkbox), findsNWidgets(3));
      for (final action in ToolbarAction.values) {
        expect(find.byKey(_toggleKey(action)), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'toolbar rows keep short hints and a normal-size menu icon at 360 dp',
      (tester) async {
        final model = testModel();
        model.setToolbarConfig(
          const ToolbarConfig(<ToolbarAction>[..._allActions]),
        );
        await _openAppSettings(tester, model, size: const Size(360, 1600));
        String hint(ToolbarAction action) => switch (action) {
          ToolbarAction.bluetooth => strings.toolbarBluetoothHint,
          ToolbarAction.signalInfo => strings.toolbarSignalHint,
          ToolbarAction.loraScan => strings.toolbarScanHint,
        };
        for (final action in ToolbarAction.values) {
          final menu = find.byKey(_moveKey(action));
          await tester.ensureVisible(menu);
          await tester.pumpAndSettle();
          final menuIcon = find.descendant(
            of: menu,
            matching: find.byType(Icon),
          );
          expect(
            tester.getSize(menuIcon),
            const Size(20, 20),
            reason: action.name,
          );
          final paragraph = tester.renderObject<RenderParagraph>(
            find.text(hint(action)),
          );
          final text = paragraph.text.toPlainText();
          final lines = paragraph
              .getBoxesForSelection(
                TextSelection(baseOffset: 0, extentOffset: text.length),
              )
              .map((box) => box.top)
              .toSet()
              .length;
          expect(lines, lessThanOrEqualTo(2), reason: action.name);
          expect(tester.takeException(), isNull);
        }
      },
    );
  });
}
