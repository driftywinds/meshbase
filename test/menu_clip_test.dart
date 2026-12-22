import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/rendering.dart' show RenderPhysicalShape;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/core/radio/radio_controller.dart';
import 'package:meshbase/core/strings.dart';
import 'package:meshbase/features/chats/chats_page.dart';
import 'package:meshbase/features/chats/thread_route.dart';
import 'package:meshbase/features/contacts/contacts_page.dart';
import 'package:meshbase/features/settings/settings_page.dart';

import 'fixtures.dart';

Widget _app(Widget home, ThemeData theme) =>
    MaterialApp(theme: theme, home: home);

void _setView(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> _openTooltip(WidgetTester tester, String tooltip) async {
  await tester.tap(find.byTooltip(tooltip));
  await tester.pumpAndSettle();
}

/// The open menu paints the theme's rounded shape and clips item ink to it.
///
/// Hovering and pressing an item exercises the highlight/splash that used to
/// paint square corners over the menu shape. This is golden-free: it checks
/// the Material and its render clipper, then that both gestures draw cleanly.
Future<void> _expectClippedMenu(
  WidgetTester tester,
  ThemeData theme, {
  required List<String> itemLabels,
  required String firstLabel,
}) async {
  final themedShape = theme.popupMenuTheme.shape;
  expect(
    themedShape,
    isA<RoundedRectangleBorder>(),
    reason: 'popup menus use the themed rounded shape',
  );
  expect(
    (themedShape! as RoundedRectangleBorder).borderRadius,
    BorderRadius.circular(MeshbaseRadius.lg),
    reason: 'the menu shape uses the shared radius token',
  );

  final itemWidgets = find.byWidgetPredicate((Widget w) => w is PopupMenuItem);
  expect(itemWidgets, findsNWidgets(itemLabels.length));
  for (final label in itemLabels) {
    expect(
      find.descendant(of: itemWidgets, matching: find.text(label)),
      findsOneWidget,
      reason: 'the menu still offers $label',
    );
  }

  final menuMaterials = find.ancestor(
    of: itemWidgets.first,
    matching: find.byWidgetPredicate(
      (Widget w) => w is Material && w.type == MaterialType.card,
    ),
  );
  expect(menuMaterials, findsOneWidget, reason: 'one menu surface');
  final material = tester.widget<Material>(menuMaterials);
  expect(
    material.shape,
    themedShape,
    reason: 'the menu surface keeps the themed rounded shape',
  );
  expect(
    material.clipBehavior,
    isNot(Clip.none),
    reason: 'hover and splash ink must be clipped to the rounded menu',
  );
  expect(material.clipBehavior, kMenuClip);
  final render = tester.renderObject<RenderPhysicalShape>(menuMaterials);
  expect(render.clipBehavior, kMenuClip);
  expect(render.clipper, isNotNull);
  expect(
    tester.takeException(),
    isNull,
    reason: 'opening the menu lays out and paints without overflow',
  );

  final firstItem = find.ancestor(
    of: find.descendant(of: itemWidgets, matching: find.text(firstLabel)),
    matching: itemWidgets,
  );
  expect(firstItem, findsOneWidget);
  final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
  await mouse.addPointer(location: Offset.zero);
  addTearDown(mouse.removePointer);
  for (final target in <Finder>[firstItem, itemWidgets.last]) {
    final center = tester.getCenter(target);
    await mouse.moveTo(center);
    await tester.pumpAndSettle();
    expect(
      tester.takeException(),
      isNull,
      reason: 'hovering a menu item paints without overflow',
    );
    final press = await tester.startGesture(center);
    await tester.pump(const Duration(milliseconds: 120));
    expect(
      tester.takeException(),
      isNull,
      reason: 'pressing a menu item paints without overflow',
    );
    await press.cancel();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  }
}

Future<void> _expectAdvertMenu(
  WidgetTester tester,
  ThemeData theme,
  Widget home,
) async {
  _setView(tester, const Size(400, 900));
  await tester.pumpWidget(_app(home, theme));
  await tester.pumpAndSettle();
  await _openTooltip(tester, strings.advertActionsTooltip);
  await _expectClippedMenu(
    tester,
    theme,
    firstLabel: strings.advertZeroHopOption,
    itemLabels: <String>[
      strings.advertZeroHopOption,
      strings.advertFloodRoutedOption,
      strings.advertToClipboardOption,
      strings.userManual,
    ],
  );
}

void main() {
  final themes = <(String, ThemeData)>[
    ('dark', MeshbaseTheme.dark()),
    ('light', MeshbaseTheme.light()),
  ];

  for (final (name, theme) in themes) {
    group('$name theme menus', () {
      testWidgets('main-tab overflow (advert menu) clips item ink', (
        tester,
      ) async {
        final model = testModel();
        await _expectAdvertMenu(
          tester,
          theme,
          ChatsPage(model: model, controller: RadioController(model)),
        );
      });

      testWidgets('advert menu from the Contacts top bar clips item ink', (
        tester,
      ) async {
        final model = testModel();
        await _expectAdvertMenu(
          tester,
          theme,
          ContactsPage(model: model, controller: RadioController(model)),
        );
      });

      testWidgets('chat thread overflow clips item ink', (tester) async {
        _setView(tester, const Size(400, 900));
        final model = testModel();
        await tester.pumpWidget(
          _app(ThreadRoute(model: model, threadKey: 'channel:public'), theme),
        );
        await tester.pumpAndSettle();
        await _openTooltip(tester, strings.moreTooltip);
        await _expectClippedMenu(
          tester,
          theme,
          firstLabel: strings.channelInfo,
          itemLabels: <String>[
            strings.channelInfo,
            strings.pathHashSize,
            strings.regionScope,
            strings.shareMyContact,
            strings.signedMessages,
            strings.muteConversation,
            strings.userManual,
            strings.clearAllMessages,
          ],
        );
      });

      testWidgets('contact row overflow clips item ink', (tester) async {
        _setView(tester, const Size(400, 900));
        final model = testModel();
        await tester.pumpWidget(
          _app(
            ContactsPage(model: model, controller: RadioController(model)),
            theme,
          ),
        );
        await tester.pumpAndSettle();
        final row = find.widgetWithText(ListTile, 'MC C');
        expect(row, findsOneWidget);
        await tester.tap(
          find.descendant(
            of: row,
            matching: find.byTooltip(strings.moreTooltip),
          ),
        );
        await tester.pumpAndSettle();
        await _expectClippedMenu(
          tester,
          theme,
          firstLabel: strings.contactInfoAction,
          itemLabels: <String>[
            strings.contactInfoAction,
            strings.addFavouriteAction,
            strings.messageAction,
            strings.resetPathAction,
          ],
        );
      });

      testWidgets('contacts sort menu clips item ink', (tester) async {
        _setView(tester, const Size(400, 900));
        final model = testModel();
        await tester.pumpWidget(
          _app(
            ContactsPage(model: model, controller: RadioController(model)),
            theme,
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey<String>('contacts-sort-menu')),
        );
        await tester.pumpAndSettle();
        await _expectClippedMenu(
          tester,
          theme,
          firstLabel: strings.contactSortLastHeard,
          itemLabels: <String>[
            strings.contactSortLastHeard,
            strings.contactSortName,
            strings.contactSortLastModified,
          ],
        );
      });

      testWidgets('settings toolbar move menu clips item ink', (tester) async {
        _setView(tester, const Size(480, 1600));
        final model = testModel();
        await tester.pumpWidget(_app(SettingsPage(model: model), theme));
        await tester.pumpAndSettle();
        await tester.tap(find.text(strings.appTab));
        await tester.pumpAndSettle();
        final button = find.byKey(
          const ValueKey<String>('toolbar-move-bluetooth'),
        );
        await tester.ensureVisible(button);
        await tester.pumpAndSettle();
        await tester.tap(button);
        await tester.pumpAndSettle();
        await _expectClippedMenu(
          tester,
          theme,
          firstLabel: strings.moveDownAction,
          itemLabels: <String>[strings.moveDownAction],
        );
      });
    });
  }
}
