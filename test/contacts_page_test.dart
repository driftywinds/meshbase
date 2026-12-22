import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/app/widgets/result_sheet.dart';
import 'package:meshbase/core/app_model.dart';
import 'package:meshbase/core/chat_message.dart';
import 'package:meshbase/core/radio/radio_controller.dart';
import 'package:meshbase/core/strings.dart';
import 'package:meshbase/features/contacts/contacts_page.dart';
import 'package:meshcore_protocol/meshcore_protocol.dart';

import 'fixtures.dart';
import 'menu_helpers.dart';

Widget _app(AppModel model, {double textScale = 1, ThemeData? theme}) =>
    MaterialApp(
      theme: theme ?? MeshbaseTheme.dark(),
      builder: (BuildContext context, Widget? child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: ContactsPage(model: model),
    );

Widget _appWithController(AppModel model, RadioController controller) =>
    MaterialApp(
      theme: MeshbaseTheme.dark(),
      home: ContactsPage(model: model, controller: controller),
    );

void _bigScreen(WidgetTester tester) {
  tester.view.physicalSize = const Size(900, 2400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void _phoneScreen(WidgetTester tester) {
  tester.view.physicalSize = const Size(360, 1200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void _expectFullTextLaidOut(WidgetTester tester, Finder finder) {
  final text = tester.widget<Text>(finder);
  expect(text.softWrap, isTrue);
  expect(text.maxLines, isNull);
  expect(text.overflow, isNot(TextOverflow.ellipsis));
  final paragraph = tester.renderObject<RenderParagraph>(finder);
  expect(paragraph.didExceedMaxLines, isFalse);
  final boxes = paragraph.getBoxesForSelection(
    TextSelection(
      baseOffset: 0,
      extentOffset: paragraph.text.toPlainText().length,
    ),
  );
  expect(boxes, isNotEmpty);
}

List<int> _radioContactFrame({
  required String name,
  required int type,
  required int flags,
  int seed = 1,
}) => <int>[
  0x03,
  ...List<int>.generate(32, (int i) => (seed + i) & 0xFF),
  type,
  flags,
  0xFF,
  ...List<int>.filled(64, 0),
  ...List<int>.generate(
    32,
    (int i) => i < name.codeUnits.length ? name.codeUnits[i] : 0,
  ),
  ...le32(5),
  ...le32(0),
  ...le32(0),
  ...le32(5),
];

Future<void> _swipeRow(
  WidgetTester tester,
  String contactId, {
  required bool towardsEnd,
}) async {
  final row = find.byKey(ValueKey<String>('contact-swipe-$contactId'));
  final rect = tester.getRect(row);
  final distance = rect.width * 0.55;
  final start = towardsEnd
      ? Offset(rect.left + 8, rect.center.dy)
      : Offset(rect.right - 80, rect.center.dy);
  await tester.dragFrom(start, Offset(towardsEnd ? distance : -distance, 0));
  // Let the drag-end callback return false and start the snap-back animation.
  await tester.pump();
  await tester.pumpAndSettle();
}

void main() {
  group('contacts', () {
    testWidgets('lists contacts with the real count and their path', (
      tester,
    ) async {
      _phoneScreen(tester);
      final model = testModel();
      await tester.pumpWidget(_app(model));
      await tester.pumpAndSettle();

      expect(find.text('4 contacts'), findsOneWidget);
      expect(find.text('MC C'), findsOneWidget);
      expect(find.text('North repeater'), findsOneWidget);
      expect(find.text('heard 12m'), findsOneWidget);
      expect(find.text('Direct · 2 hops ·'), findsOneWidget);
      expect(find.text('heard 40m'), findsOneWidget);
      expect(find.textContaining('last msg SNR'), findsNothing);
      // A contact with a position shows the pin.
      expect(find.byIcon(Icons.place_outlined), findsOneWidget);
    });

    testWidgets('an empty address book explains itself', (tester) async {
      await tester.pumpWidget(_app(AppModel()));

      expect(find.text(strings.contactsEmptyTitle), findsOneWidget);
      expect(find.text(strings.contactsEmptyBody), findsOneWidget);
    });

    for (final (width, textScale) in <(double, double)>[
      (320, 1),
      (360, 1),
      (412, 1),
      (320, 2),
      (600, 1),
      (480, 1),
    ]) {
      testWidgets(
        'actions keep their labels and 48dp bounds at ${width.toInt()}dp, '
        '${textScale}x text',
        (tester) async {
          tester.view.physicalSize = Size(width, 1600);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final semantics = tester.ensureSemantics();
          final model = testModel();
          // Unavailable infrastructure types are chips with no action, not
          // part of this toolbar test; check toolbar reflow without them
          // hitting the fixed-width chip used by infrastructure rows.
          model.removeContact('north-repeater');
          model.removeContact('cabin');
          final controller = RadioController(model);
          await tester.pumpWidget(
            MaterialApp(
              theme: MeshbaseTheme.dark(),
              builder: (BuildContext context, Widget? child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: TextScaler.linear(textScale)),
                child: child!,
              ),
              home: ContactsPage(model: model, controller: controller),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);

          // Two deliberate rows: the labelled actions (Heard, Share me) sit
          // together on row 1; the count is pinned left on row 2 with the
          // sort menu + direction toggle pinned right. The sort row
          // is a fixed Row at every width and text scale: the count ellipsizes
          // inside its Expanded slot while both right-hand buttons keep their
          // 48dp targets and never wrap below the count.
          final header = find.byKey(const ValueKey<String>('contacts-header'));
          expect(header, findsOneWidget);
          final actionsRow = find.byKey(
            const ValueKey<String>('contacts-header-actions'),
          );
          final countRow = find.byKey(
            const ValueKey<String>('contacts-header-sort'),
          );
          final sortPair = find.byKey(
            const ValueKey<String>('contacts-header-sort-controls'),
          );
          expect(actionsRow, findsOneWidget);
          expect(countRow, findsOneWidget);
          expect(sortPair, findsOneWidget);
          // Row 1 (the labelled actions) is always above the sort row.
          expect(
            tester.getTopLeft(countRow).dy,
            greaterThanOrEqualTo(tester.getBottomLeft(actionsRow).dy),
          );
          final count = find.text('2 contacts');
          final heard = find.text(strings.heardAction);
          final heardAction = find.byKey(
            const ValueKey<String>('contacts-heard'),
          );
          final heardWidget = find.descendant(
            of: actionsRow,
            matching: heardAction,
          );
          expect(heardWidget, findsOneWidget);
          final share = find.text(strings.shareMeAction);
          final shareAction = find.byKey(
            const ValueKey<String>('contacts-share-me'),
          );
          final shareWidget = find.descendant(
            of: actionsRow,
            matching: shareAction,
          );
          expect(shareWidget, findsOneWidget);
          final sortAction = find.byKey(
            const ValueKey<String>('contacts-sort-menu'),
          );
          final sortWidget = find.descendant(
            of: sortPair,
            matching: sortAction,
          );
          expect(sortWidget, findsOneWidget);
          final sort = find.byTooltip(strings.contactSortTooltip);
          final direction = find.byKey(
            const ValueKey<String>('contacts-sort-direction'),
          );
          final directionWidget = find.descendant(
            of: sortPair,
            matching: direction,
          );
          expect(directionWidget, findsOneWidget);
          // All four controls stay on the two header rows (not in row 1 for
          // sort, and actions never fall off their row into the sort row).
          expect(
            find.descendant(of: countRow, matching: heardAction),
            findsNothing,
          );
          expect(
            find.descendant(of: countRow, matching: shareAction),
            findsNothing,
          );
          expect(
            find.descendant(of: actionsRow, matching: sortAction),
            findsNothing,
          );
          expect(
            find.descendant(of: actionsRow, matching: direction),
            findsNothing,
          );
          expect(
            find.descendant(of: sortPair, matching: sortAction),
            findsOneWidget,
          );
          expect(
            find.descendant(of: countRow, matching: sortPair),
            findsOneWidget,
          );
          void expectDirection(String label, {required bool enabled}) {
            final node = tester.getSemantics(directionWidget);
            final description = node.getSemanticsData();
            expect(description.tooltip, label);
            expect(node.flagsCollection.isButton, isTrue);
            expect(description.hasAction(SemanticsAction.tap), enabled);
          }

          // Descending last-heard is the default; the tooltip names the
          // direction a tap switches to.
          expectDirection(strings.contactSortAscending, enabled: true);

          final actions = <Finder>[
            heardWidget,
            shareWidget,
            sortWidget,
            directionWidget,
          ];
          for (final finder in actions) {
            final size = tester.getSize(finder);
            expect(size.width, greaterThanOrEqualTo(48));
            expect(size.height, greaterThanOrEqualTo(48));
            final rect = tester.getRect(finder);
            expect(
              rect.left,
              greaterThanOrEqualTo(MeshbaseSpace.gutter - 0.01),
            );
            expect(rect.right, lessThanOrEqualTo(width - MeshbaseSpace.gutter));
          }
          final countRect = tester.getRect(count);
          final heardRect = tester.getRect(heard);
          final heardActionRect = tester.getRect(heardWidget);
          final shareRect = tester.getRect(share);
          final shareActionRect = tester.getRect(shareWidget);
          final sortRect = tester.getRect(sortWidget);
          final directionRect = tester.getRect(directionWidget);
          final pairRect = tester.getRect(sortPair);
          final countRowRect = tester.getRect(countRow);
          // The sort menu and direction arrow always form one atomic pair,
          // side by side on the same line, with the arrow after the menu.
          expect(directionRect.top, closeTo(sortRect.top, 0.01));
          expect(directionRect.left, greaterThanOrEqualTo(sortRect.right));
          expect(
            directionRect.left - sortRect.right,
            closeTo(MeshbaseSpace.xs, 0.01),
            reason: 'the two right-hand buttons keep a small token gap',
          );
          expect(pairRect.left, greaterThanOrEqualTo(0));
          expect(pairRect.right, lessThanOrEqualTo(width));
          expect(
            pairRect.left,
            lessThanOrEqualTo(sortRect.left),
            reason:
                'the sort menu sits inside the pair: pair=$pairRect '
                'menu=$sortRect arrow=$directionRect',
          );
          expect(directionRect.right, lessThanOrEqualTo(pairRect.right));
          expect(sortRect.bottom, lessThanOrEqualTo(pairRect.bottom));
          expect(directionRect.bottom, lessThanOrEqualTo(pairRect.bottom));

          // At every width and text scale the count is pinned to the left of
          // the sort row and the two right-hand buttons are pinned to its
          // right edge (the list's horizontal gutter). The count only ever
          // shrinks into its own Expanded slot; it never moves the controls.
          expect(countRowRect.left, closeTo(MeshbaseSpace.gutter, 0.01));
          expect(
            countRowRect.right,
            closeTo(width - MeshbaseSpace.gutter, 0.01),
          );
          expect(countRect.left, closeTo(countRowRect.left, 0.01));
          expect(countRect.right, lessThanOrEqualTo(sortRect.left));
          expect(pairRect.left, greaterThanOrEqualTo(countRect.right));
          expect(directionRect.right, closeTo(countRowRect.right, 0.01));
          expect(
            width - directionRect.right,
            closeTo(MeshbaseSpace.gutter, 1.0),
          );
          expect(sortRect.left, greaterThan(countRowRect.left));
          expect(sortRect.left, greaterThan(countRect.left));
          expect(countRect.center.dy, closeTo(countRowRect.center.dy, 0.01));
          expect(countRect.top, greaterThanOrEqualTo(countRowRect.top));
          expect(countRect.bottom, lessThanOrEqualTo(countRowRect.bottom));

          // The count text stays inside the page width; it is a single
          // ellipsized line that never overflows or crowds the sort pair.
          expect(tester.getRect(count).left, greaterThanOrEqualTo(0));
          expect(tester.getRect(count).right, lessThanOrEqualTo(width));
          expect(tester.widget<Text>(count).overflow, TextOverflow.ellipsis);
          expect(tester.widget<Text>(count).maxLines, 1);

          // Both header icons match the count, with distinct glyph sizes
          // inside full 48dp tap targets.
          final Icon sortIcon = tester.widget<Icon>(
            find.descendant(of: sortWidget, matching: find.byIcon(Icons.sort)),
          );
          final Icon directionIcon = tester.widget<Icon>(
            find.descendant(of: directionWidget, matching: find.byType(Icon)),
          );
          expect(sortIcon.color, MeshbasePalette.dark.textSecondary);
          expect(directionIcon.color, MeshbasePalette.dark.textSecondary);
          expect(sortIcon.size, 24);
          expect(directionIcon.size, 20);
          expect(directionIcon.size!, lessThan(sortIcon.size!));
          expect(tester.getSize(sortWidget).width, greaterThanOrEqualTo(48));
          expect(tester.getSize(sortWidget).height, greaterThanOrEqualTo(48));
          expect(
            tester.getSize(directionWidget).width,
            greaterThanOrEqualTo(48),
          );
          expect(
            tester.getSize(directionWidget).height,
            greaterThanOrEqualTo(48),
          );

          // The labelled-actions row keeps Heard and Share me together in the
          // content width. At 360/412dp default text both fit on one centred
          // line; at narrow or large-text widths the Wrap centres each line.
          expect(heardActionRect.bottom, lessThanOrEqualTo(sortRect.top));
          final actionsRowRect = tester.getRect(actionsRow);
          expect(actionsRowRect.left, closeTo(MeshbaseSpace.gutter, 0.01));
          expect(
            actionsRowRect.right,
            closeTo(width - MeshbaseSpace.gutter, 0.01),
          );
          if (textScale == 1 && (width == 360 || width == 412)) {
            expect(heardActionRect.left, lessThan(shareActionRect.left));
            expect(shareRect.left, greaterThanOrEqualTo(heardRect.right));
            expect(heardActionRect.top, closeTo(shareActionRect.top, 0.01));
            expect(heardRect.top, closeTo(shareRect.top, 0.01));
            expect(
              shareActionRect.left - heardActionRect.right,
              lessThanOrEqualTo(MeshbaseSpace.sm + 0.01),
            );
            expect(
              (heardActionRect.left + shareActionRect.right) / 2,
              closeTo(actionsRowRect.center.dx, 1),
              reason:
                  'at ${width.toInt()}dp the hitboxes span the row centre: '
                  'Heard=$heardActionRect Share=$shareActionRect '
                  'row=$actionsRowRect',
            );
          } else if (heardActionRect.top == shareActionRect.top) {
            expect(
              (heardActionRect.left + shareActionRect.right) / 2,
              closeTo(actionsRowRect.center.dx, 0.01),
            );
          } else {
            expect(
              heardActionRect.center.dx,
              closeTo(actionsRowRect.center.dx, 0.01),
            );
            expect(
              shareActionRect.center.dx,
              closeTo(actionsRowRect.center.dx, 0.01),
            );
          }

          await tester.tap(sort);
          await tester.pumpAndSettle();
          expect(find.text(strings.contactSortName), findsOneWidget);
          await tester.tap(find.text(strings.contactSortName));
          await tester.pumpAndSettle();
          expectDirection(strings.contactSortDescending, enabled: true);
          await tester.tap(directionWidget);
          await tester.pump();
          expectDirection(strings.contactSortAscending, enabled: true);
          await tester.tap(heardWidget);
          await tester.pumpAndSettle();
          expect(find.text(strings.heardTitle), findsOneWidget);
          await tester.pageBack();
          await tester.pumpAndSettle();
          await tester.tap(shareWidget);
          await tester.pumpAndSettle();
          expect(find.text(strings.contactQrTitle), findsOneWidget);
          expect(find.text(strings.myQrTab), findsOneWidget);
          semantics.dispose();
        },
      );
    }

    testWidgets('infrastructure rows carry a type chip, glyph and age', (
      tester,
    ) async {
      final model = testModel();
      await tester.pumpWidget(_app(model));

      expect(find.text('Repeater'), findsOneWidget);
      expect(find.text('Room server'), findsOneWidget);
      expect(find.byIcon(Icons.cell_tower), findsOneWidget);
      expect(find.text('Direct · 2 hops ·'), findsOneWidget);
      expect(find.text('heard 40m'), findsOneWidget);
    });

    testWidgets(
      'row status, type chip, pin and star share the line when they fit',
      (tester) async {
        tester.view.physicalSize = const Size(900, 1200);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final model = AppModel(
          contacts: <ContactView>[
            ContactView(
              id: 'all-inline',
              name: 'All inline',
              type: ContactType.repeater,
              publicKeyHex: List<String>.filled(64, 'e').join(),
              lastAdvert: DateTime.now().subtract(const Duration(minutes: 12)),
              outPathLen: 0x04,
              latE6: 223572,
              lonE6: 11416923,
              flags: 0x01,
            ),
          ],
        );
        await tester.pumpWidget(_app(model));
        await tester.pumpAndSettle();

        final status = find.byKey(
          const ValueKey<String>('contact-status-all-inline'),
        );
        final statusRect = tester.getRect(status);
        final parts = <Finder>[
          find.text('Repeater'),
          find.byIcon(Icons.place_outlined),
          find.byIcon(Icons.star),
        ];
        for (final part in parts) {
          final rect = tester.getRect(part);
          // Same run: the vertical spans of the status fragments, chip and
          // icons overlap instead of the chip getting a row of its own below.
          expect(rect.top, lessThan(statusRect.bottom));
          expect(rect.bottom, greaterThan(statusRect.top));
          expect(rect.center.dy, closeTo(statusRect.center.dy, 4));
        }
        expect(tester.takeException(), isNull);
      },
    );

    test('the last msg SNR label carries dB and an explicit sign', () {
      expect(strings.lastMsgSnr(7.25), 'last msg SNR +7.3 dB');
      expect(strings.lastMsgSnr(0), 'last msg SNR +0.0 dB');
      expect(strings.lastMsgSnr(-1.25), 'last msg SNR -1.3 dB');
      expect(strings.lastMsgSnr(-0.0), 'last msg SNR +0.0 dB');
    });

    testWidgets(
      'row status shows the latest received SNR and hides it when unavailable',
      (tester) async {
        final model = testModel();
        final now = DateTime.now();
        model.addMessage(
          'contact:mc-c',
          ChatMessageView(
            id: 'rx-snr',
            text: 'with signal',
            isOutbound: false,
            time: now,
            snr: 7.25,
          ),
        );
        // A newer outbound send has no SNR and must not replace it.
        model.addMessage(
          'contact:mc-c',
          ChatMessageView(
            id: 'tx-snr',
            text: 'reply',
            isOutbound: true,
            time: now.add(const Duration(seconds: 1)),
            snr: 11.5,
          ),
        );
        // Channel SNR never becomes a per-contact value.
        model.addMessage(
          'channel:public',
          ChatMessageView(
            id: 'channel-snr',
            text: 'channel frame',
            isOutbound: false,
            senderName: 'anne',
            time: now.add(const Duration(seconds: 2)),
            snr: 99,
          ),
        );
        await tester.pumpWidget(_app(model));

        expect(find.text('last msg SNR +7.3 dB'), findsOneWidget);
        expect(find.text('heard 12m ·'), findsOneWidget);
        expect(find.textContaining('+11.5'), findsNothing);
        expect(find.textContaining('+99.0'), findsNothing);

        // A newer legacy received row has no stored SNR: the section hides
        // instead of reusing the older value.
        model.addMessage(
          'contact:mc-c',
          ChatMessageView(
            id: 'rx-legacy',
            text: 'legacy frame',
            isOutbound: false,
            time: now.add(const Duration(seconds: 3)),
          ),
        );
        await tester.pump();
        expect(find.textContaining('last msg SNR'), findsNothing);
        expect(find.text('heard 12m'), findsOneWidget);
      },
    );

    for (final double textScale in <double>[1, 2]) {
      testWidgets(
        'the full SNR stays visible on a 360dp row at ${textScale}x text',
        (tester) async {
          _phoneScreen(tester);
          final now = DateTime.now();
          final model = AppModel(
            contacts: <ContactView>[
              ContactView(
                id: 'mc-c',
                name: 'MC C',
                type: ContactType.chat,
                publicKeyHex: 'a2700e82faa3b1c4d5e6f7a8b9c0d1e2f3a4b5c6d7e8f9a0b1c2d3e4f5a6b7c8',
                lastAdvert: now.subtract(const Duration(minutes: 12)),
                outPathLen: 0x04,
              ),
            ],
            threads: <String, List<ChatMessageView>>{
              'contact:mc-c': <ChatMessageView>[
                ChatMessageView(
                  id: 'rx-visible-snr',
                  text: 'with signal',
                  isOutbound: false,
                  time: now,
                  snr: 7.25,
                ),
              ],
            },
          );
          await tester.pumpWidget(_app(model, textScale: textScale));
          await tester.pumpAndSettle();

          final snr = find.text('last msg SNR +7.3 dB');
          expect(snr, findsOneWidget);
          _expectFullTextLaidOut(tester, snr);
          expect(find.text('Direct · 4 hops ·'), findsOneWidget);
          expect(find.text('heard 12m ·'), findsOneWidget);
          expect(tester.takeException(), isNull);

          final snrRect = tester.getRect(snr);
          final row = find.ancestor(of: snr, matching: find.byType(ListTile));
          expect(row, findsOneWidget);
          final rowRect = tester.getRect(row);
          expect(snrRect.left, greaterThanOrEqualTo(0));
          expect(snrRect.right, lessThanOrEqualTo(360));
          expect(snrRect.top, greaterThanOrEqualTo(rowRect.top));
          expect(snrRect.bottom, lessThanOrEqualTo(rowRect.bottom + 0.01));

          final status = find.byKey(
            const ValueKey<String>('contact-status-mc-c'),
          );
          expect(tester.getRect(status).right, lessThanOrEqualTo(360));
          // The fragment is soft-wrapped with no line limit, so it may span
          // lines at the test font's widths or at 2x text; the full text stays
          // laid out rather than being clipped with an ellipsis.
          final paragraph = tester.renderObject<RenderParagraph>(snr);
          expect(paragraph.size.height, greaterThan(0));
        },
      );
    }

    testWidgets(
      'a row without a real advert timestamp or messages shows only its route',
      (tester) async {
        final model = AppModel(
          contacts: <ContactView>[
            ContactView(
              id: 'fresh',
              name: 'Fresh node',
              type: ContactType.chat,
              publicKeyHex: 'ee00ee00ee00ee00ee00ee00ee00ee00ee00ee00ee00ee00ee00ee00ee00ee00',
              lastAdvert: DateTime.fromMillisecondsSinceEpoch(0),
              outPathLen: 0xFF,
            ),
          ],
        );
        await tester.pumpWidget(_app(model));

        expect(find.text('Flood'), findsOneWidget);
        expect(find.textContaining('heard'), findsNothing);
        expect(find.textContaining('SNR'), findsNothing);
      },
    );

    testWidgets('an old advert shows its full date, not just the weekday', (
      tester,
    ) async {
      final model = AppModel(
        contacts: <ContactView>[
          ContactView(
            id: 'old',
            name: 'Old repeater',
            type: ContactType.chat,
            publicKeyHex: List<String>.filled(64, 'd').join(),
            lastAdvert: DateTime.now().subtract(const Duration(days: 60)),
            outPathLen: 0xFF,
          ),
        ],
      );
      await tester.pumpWidget(_app(model));
      final old = model.contacts.single.lastAdvert!;
      final expected = 'heard ${formatShortAge(old)}';
      expect(
        expected,
        matches(RegExp(r'^heard \d{1,2} [A-Z][a-z]{2}( \d{4})?$')),
      );
      expect(find.text(expected), findsOneWidget);
    });

    testWidgets(
      'contact rows and swipe backgrounds use the active light palette',
      (tester) async {
        _bigScreen(tester);
        const palette = MeshbasePalette.light;
        final model = testModel();
        await tester.pumpWidget(_app(model, theme: MeshbaseTheme.light()));
        await tester.pumpAndSettle();

        final status = tester.widget<Text>(find.text('heard 12m'));
        expect(status.style?.color, palette.textSecondary);
        final star = tester.widget<Icon>(
          find.descendant(
            of: find.byType(ListTile),
            matching: find.byIcon(Icons.star),
          ),
        );
        expect(star.color, palette.favourite);

        // Partially swipe a non-chat row to expose its unavailable-message
        // background; its colour must come from the active light palette.
        final row = find.byKey(
          const ValueKey<String>('contact-swipe-north-repeater'),
        );
        final rect = tester.getRect(row);
        final gesture = await tester.startGesture(
          Offset(rect.left + 8, rect.center.dy),
        );
        await tester.pump();
        await gesture.moveBy(const Offset(24, 0));
        await tester.pump();
        await gesture.moveBy(Offset(rect.width * 0.2, 0));
        await tester.pump();
        final unavailable = find.text(strings.messageUnavailable);
        expect(unavailable, findsOneWidget);
        final backgrounds = tester
            .widgetList<ColoredBox>(
              find.ancestor(of: unavailable, matching: find.byType(ColoredBox)),
            )
            .where((ColoredBox box) => box.color == palette.surfaceRaised);
        expect(backgrounds, isNotEmpty);
        await gesture.cancel();
        await tester.pumpAndSettle();
      },
    );

    testWidgets(
      'swiping a chat row towards the end opens the same direct thread',
      (tester) async {
        _bigScreen(tester);
        final model = testModel();
        await tester.pumpWidget(_app(model));

        await _swipeRow(tester, 'mc-c', towardsEnd: true);
        expect(find.text('hey, are you on the mesh?'), findsOneWidget);

        await tester.pageBack();
        await tester.pumpAndSettle();
        expect(find.text('MC C'), findsOneWidget);
      },
    );

    testWidgets(
      'swiping a chat row keeps the unread divider captured at thread open',
      (tester) async {
        _bigScreen(tester);
        final model = testModel();
        model.addMessage(
          'contact:mc-c',
          ChatMessageView(
            id: 'unread-after-swipe',
            text: 'new unread message',
            isOutbound: false,
            time: DateTime.now(),
          ),
          unread: true,
        );
        expect(model.unreadFor('contact:mc-c'), 1);
        await tester.pumpWidget(_app(model));

        await _swipeRow(tester, 'mc-c', towardsEnd: true);
        expect(find.text('new unread message'), findsOneWidget);
        expect(find.text(strings.unreadMessages(1)), findsOneWidget);
        expect(model.unreadFor('contact:mc-c'), 0);
      },
    );

    testWidgets(
      'swiping left writes the favourite flag, keeps the row and toggles it',
      (tester) async {
        _bigScreen(tester);
        final (controller, transport) = await menuRadio();
        final model = controller.model;
        var favourite = false;
        final base = transport.onSend!;
        transport.onSend = (Uint8List frame) {
          if (frame[0] == Command.addUpdateContact) {
            favourite = frame[34] & 0x01 != 0;
            transport.emit(<int>[0x00]);
          } else if (frame[0] == Command.getContacts) {
            transport.emit(<int>[0x02, 1, 0, 0, 0]);
            transport.emit(
              _radioContactFrame(
                name: 'drifty',
                type: 1,
                flags: favourite ? 1 : 0,
              ),
            );
            transport.emit(<int>[0x04, 5, 0, 0, 0]);
          } else {
            base(frame);
          }
        };
        await tester.pumpWidget(_appWithController(model, controller));
        await tester.pumpAndSettle();

        await _swipeRow(tester, '010203040506', towardsEnd: false);
        expect(find.text(strings.favouriteAdded), findsOneWidget);
        expect(favourite, isTrue);
        expect(model.contactById('010203040506')!.favourite, isTrue);
        expect(find.text('drifty'), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(ListTile),
            matching: find.byIcon(Icons.star),
          ),
          findsOneWidget,
        );
        // The clipped swipe background is gone after snap-back; only the row
        // indicator remains.
        expect(find.byIcon(Icons.star), findsOneWidget);
        var frames = transport.sent
            .where((Uint8List f) => f[0] == Command.addUpdateContact)
            .toList();
        expect(frames, hasLength(1));
        expect(frames.single[34] & 0x01, 1);

        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();
        await _swipeRow(tester, '010203040506', towardsEnd: false);
        expect(find.text(strings.favouriteRemoved), findsOneWidget);
        expect(favourite, isFalse);
        expect(model.contactById('010203040506')!.favourite, isFalse);
        expect(find.text('drifty'), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(ListTile),
            matching: find.byIcon(Icons.star),
          ),
          findsNothing,
        );
        frames = transport.sent
            .where((Uint8List f) => f[0] == Command.addUpdateContact)
            .toList();
        expect(frames, hasLength(2));
        expect(frames.last[34] & 0x01, 0);
      },
    );

    testWidgets(
      'a non-chat row swipes to favourite while a message swipe explains it cannot chat',
      (tester) async {
        _bigScreen(tester);
        final (controller, transport) = await menuRadio();
        final model = controller.model;
        const id = '020304050607';
        const pubKey =
            '02030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f2021';
        model.ensureContact(
          const ContactView(
            id: id,
            name: 'Admin repeater',
            type: ContactType.repeater,
            publicKeyHex: pubKey,
          ),
        );
        var favourite = false;
        final base = transport.onSend!;
        transport.onSend = (Uint8List frame) {
          if (frame[0] == Command.addUpdateContact) {
            favourite = frame[34] & 0x01 != 0;
            transport.emit(<int>[0x00]);
          } else if (frame[0] == Command.getContacts) {
            transport.emit(<int>[0x02, 2, 0, 0, 0]);
            transport.emit(
              _radioContactFrame(name: 'drifty', type: 1, flags: 0),
            );
            transport.emit(
              _radioContactFrame(
                name: 'Admin repeater',
                type: 2,
                flags: favourite ? 1 : 0,
                seed: 2,
              ),
            );
            transport.emit(<int>[0x04, 5, 0, 0, 0]);
          } else {
            base(frame);
          }
        };
        await tester.pumpWidget(_appWithController(model, controller));
        await tester.pumpAndSettle();

        await _swipeRow(tester, id, towardsEnd: true);
        expect(
          find.descendant(
            of: find.byType(SnackBar),
            matching: find.text(strings.messageUnavailable),
          ),
          findsOneWidget,
        );
        expect(
          transport.sent.where((f) => f[0] == Command.addUpdateContact),
          isEmpty,
        );
        expect(find.text(strings.tabContacts), findsOneWidget);
        expect(find.text('Admin repeater'), findsOneWidget);

        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();
        await _swipeRow(tester, id, towardsEnd: false);
        expect(find.text(strings.favouriteAdded), findsOneWidget);
        expect(favourite, isTrue);
        expect(model.contactById(id)!.favourite, isTrue);
        expect(find.text('Admin repeater'), findsOneWidget);
        expect(find.text('Repeater'), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(ListTile),
            matching: find.byIcon(Icons.star),
          ),
          findsOneWidget,
        );
        expect(find.byIcon(Icons.star), findsOneWidget);
      },
    );

    testWidgets(
      'a failed favourite swipe shows the error snackbar and loses no data',
      (tester) async {
        _bigScreen(tester);
        final (controller, transport) = await menuRadio();
        final model = controller.model;
        model.addMessage(
          'contact:010203040506',
          ChatMessageView(
            id: 'keep-me',
            text: 'keep me',
            isOutbound: false,
            time: DateTime.now(),
          ),
        );
        final base = transport.onSend!;
        transport.onSend = (Uint8List frame) {
          if (frame[0] == Command.addUpdateContact) {
            transport.emit(<int>[0x01, ErrorCode.notFound]);
          } else {
            base(frame);
          }
        };
        await tester.pumpWidget(_appWithController(model, controller));
        await tester.pumpAndSettle();
        final before = model.contactById('010203040506')!;

        await _swipeRow(tester, '010203040506', towardsEnd: false);
        expect(
          find.text('The radio did not complete that. Try again.'),
          findsOneWidget,
        );
        expect(find.text(strings.favouriteAdded), findsNothing);
        final after = model.contactById('010203040506')!;
        expect(after.favourite, before.favourite);
        expect(after.flags, before.flags);
        expect(find.text('drifty'), findsOneWidget);
        expect(
          model.messagesFor('contact:010203040506').single.text,
          'keep me',
        );
      },
    );

    testWidgets(
      'swiping to favourite without a controller explains and keeps the row',
      (tester) async {
        _bigScreen(tester);
        final model = testModel();
        await tester.pumpWidget(_app(model));

        await _swipeRow(tester, 'mc-c', towardsEnd: false);
        expect(find.text(strings.noRadioForTools), findsOneWidget);
        expect(model.contactById('mc-c')!.favourite, isFalse);
        expect(find.text('MC C'), findsOneWidget);
      },
    );

    testWidgets('a long contact name is not clipped on a phone-width row', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final model = testModel();
      model.putContact(
        model
            .contactById('north-repeater')!
            .copyWith(name: "drifty's MC Repeater"),
      );
      await tester.pumpWidget(_app(model));

      final title = find.text("drifty's MC Repeater");
      expect(title, findsOneWidget);
      expect(tester.takeException(), isNull);
      expect(
        tester.renderObject<RenderParagraph>(title).didExceedMaxLines,
        isFalse,
      );
    });

    testWidgets('clear contact search restores rows and the total count', (
      tester,
    ) async {
      _phoneScreen(tester);
      final model = testModel();
      await tester.pumpWidget(_app(model, textScale: 1.3));
      final clear = find.byTooltip(strings.clearContactSearch);
      expect(clear, findsNothing);
      await tester.enterText(find.byType(TextField), 'Anne');
      await tester.pump();
      expect(find.text(strings.contactCount(1)), findsOneWidget);
      expect(find.text('North repeater'), findsNothing);
      expect(
        tester.getSize(clear).shortestSide,
        greaterThanOrEqualTo(MeshbaseTarget.minSize),
      );
      await tester.tap(clear);
      await tester.pumpAndSettle();
      expect(clear, findsNothing);
      expect(
        tester.widget<EditableText>(find.byType(EditableText)).controller.text,
        isEmpty,
      );
      expect(
        find.text(strings.contactCount(model.contacts.length)),
        findsOneWidget,
      );
      expect(find.text('North repeater'), findsOneWidget);
    });
    testWidgets('search filters by name and by key prefix', (tester) async {
      final model = testModel();
      await tester.pumpWidget(_app(model));

      await tester.enterText(find.byType(TextField), 'repeater');
      await tester.pump();
      expect(find.text('North repeater'), findsOneWidget);
      expect(find.text('Anne'), findsNothing);

      await tester.enterText(find.byType(TextField), 'b3700e');
      await tester.pump();
      expect(find.text('Anne'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'zzzz');
      await tester.pump();
      expect(find.text(strings.noContactsMatch), findsOneWidget);
    });

    testWidgets('a contact detail shows its fields and actions', (
      tester,
    ) async {
      _bigScreen(tester);
      final model = testModel();
      await tester.pumpWidget(_app(model));

      await tester.tap(find.text('MC C'));
      await tester.pumpAndSettle();

      expect(find.text(strings.publicKeyLabel), findsOneWidget);
      expect(
        find.text(
          groupedHexForDisplay(
            'a2700e82faa3b1c4d5e6f7a8b9c0d1e2f3a4b5c6d7e8f9a0b1c2d3e4f5a6b7c8',
          ),
        ),
        findsOneWidget,
      );
      expect(find.text(strings.messageAction), findsOneWidget);
      expect(find.text(strings.resetPathAction), findsOneWidget);
      expect(find.text(strings.removeContactAction), findsOneWidget);
      final reset = find.widgetWithText(
        OutlinedButton,
        strings.resetPathAction,
      );
      final remove = find.widgetWithText(
        TextButton,
        strings.removeContactAction,
      );
      expect(
        tester.getTopLeft(remove).dy - tester.getBottomLeft(reset).dy,
        greaterThanOrEqualTo(12),
      );
    });

    testWidgets('resetting a path marks it flood', (tester) async {
      _bigScreen(tester);
      final model = testModel();
      await tester.pumpWidget(_app(model));

      await tester.tap(find.text('MC C'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(strings.resetPathAction));
      await tester.pump();

      expect(model.contactById('mc-c')?.pathDirect, isFalse);
      // The hero route and the Details Connection row both show the flood path.
      expect(find.text(strings.pathUnknown), findsNWidgets(2));
    });

    testWidgets('removing a contact asks first and then removes it', (
      tester,
    ) async {
      _bigScreen(tester);
      final model = testModel();
      await tester.pumpWidget(_app(model));

      await tester.tap(find.text('MC C'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(strings.removeContactAction));
      await tester.pumpAndSettle();

      expect(find.text(strings.removeContactConfirmTitle), findsOneWidget);
      await tester.tap(find.text(strings.removeAction));
      await tester.pumpAndSettle();

      expect(model.contactById('mc-c'), isNull);
      expect(find.text('MC C'), findsNothing);
      expect(find.text('3 contacts'), findsOneWidget);
    });

    testWidgets('the contact menu adds a favourite and marks it in the radio', (
      tester,
    ) async {
      _bigScreen(tester);
      final (controller, transport) = await menuRadio();
      final model = controller.model;
      await tester.pumpWidget(_appWithController(model, controller));
      await tester.pumpAndSettle();

      await tester.tap(
        find.descendant(
          of: find.widgetWithText(ListTile, 'drifty'),
          matching: find.byTooltip(strings.moreTooltip),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(strings.addFavouriteAction), findsOneWidget);
      await tester.tap(find.text(strings.addFavouriteAction));
      await tester.pumpAndSettle();

      expect(find.text(strings.favouriteAdded), findsOneWidget);
      final frames = transport.sent
          .where((f) => f[0] == Command.addUpdateContact)
          .toList();
      expect(frames, hasLength(1));
      expect(frames.single[34] & 0x01, 1);
    });

    testWidgets('editing a local name sends nothing to the radio', (
      tester,
    ) async {
      _bigScreen(tester);
      final (controller, transport) = await menuRadio();
      final model = controller.model;
      await tester.pumpWidget(_appWithController(model, controller));
      await tester.pumpAndSettle();

      await tester.tap(find.text('drifty'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip(strings.localNameEditAction));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Goreth');
      await tester.tap(find.text(strings.saveAction));
      await tester.pumpAndSettle();

      expect(controller.model.contactById('010203040506')!.name, 'drifty');
      expect(controller.model.contactById('010203040506')!.localName, 'Goreth');
      expect(
        transport.sent.where((f) => f[0] == Command.addUpdateContact),
        isEmpty,
      );
      expect(find.text('Goreth'), findsWidgets);
    });

    testWidgets(
      'editing a node name writes the radio and keeps the local name',
      (tester) async {
        _bigScreen(tester);
        final (controller, transport) = await menuRadio();
        final model = controller.model;
        model.putContact(
          model.contactById('010203040506')!.copyWith(localName: 'Headless'),
        );
        final base = transport.onSend!;
        List<int>? updated;
        transport.onSend = (Uint8List frame) {
          if (frame[0] == Command.addUpdateContact) {
            updated = frame.toList()..[0] = 0x03;
            if (updated!.length == 144) {
              updated = <int>[...updated!, 100, 0, 0, 0];
            }
            transport.emit(<int>[0x00]);
          } else if (frame[0] == Command.getContacts && updated != null) {
            transport.emit(<int>[0x02, 1, 0, 0, 0]);
            transport.emit(updated!);
            transport.emit(<int>[0x04, 5, 0, 0, 0]);
          } else {
            base(frame);
          }
        };
        await tester.pumpWidget(_appWithController(model, controller));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Headless'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip(strings.nodeNameEditAction));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), 'Falroth');
        await tester.tap(find.text(strings.saveAction));
        await tester.pumpAndSettle();

        expect(updated, isNotNull);
        final contact = model.contactById('010203040506')!;
        expect(contact.name, 'Falroth');
        expect(contact.advertName, 'drifty');
        expect(contact.localName, 'Headless');
        expect(find.text(strings.nodeNameSaved), findsOneWidget);
      },
    );

    testWidgets('a local name changes the list but not the node name in info', (
      tester,
    ) async {
      _bigScreen(tester);
      final model = testModel();
      model.putContact(
        model.contactById('mc-c')!.copyWith(localName: 'Field team'),
      );
      await tester.pumpWidget(_app(model));

      expect(find.text('Field team'), findsOneWidget);
      expect(find.text('MC C'), findsNothing);
      await tester.tap(find.text('Field team'));
      await tester.pumpAndSettle();

      expect(find.text('MC C'), findsWidgets);
      expect(find.text('Field team'), findsOneWidget);
      expect(find.text(strings.nodeNameLabel), findsOneWidget);
      expect(find.text(strings.localNameLabel), findsOneWidget);
    });

    testWidgets('a favourite contact menu offers to remove it', (tester) async {
      final (controller, _) = await menuRadio();
      final model = controller.model;
      final contact = model.contactById('010203040506')!;
      model.putContact(contact.copyWith(flags: contact.flags | 0x01));
      await tester.pumpWidget(_appWithController(model, controller));
      await tester.pumpAndSettle();

      await tester.tap(
        find.descendant(
          of: find.widgetWithText(ListTile, 'drifty'),
          matching: find.byTooltip(strings.moreTooltip),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(strings.removeFavouriteAction), findsOneWidget);
    });

    testWidgets('cancelling the removal keeps the contact', (tester) async {
      _bigScreen(tester);
      final model = testModel();
      await tester.pumpWidget(_app(model));

      await tester.tap(find.text('MC C'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(strings.removeContactAction));
      await tester.pumpAndSettle();
      await tester.tap(find.text(strings.cancelAction));
      await tester.pumpAndSettle();

      expect(model.contactById('mc-c'), isNotNull);
      expect(find.text(strings.publicKeyLabel), findsOneWidget);
    });

    testWidgets('the message button opens the direct thread', (tester) async {
      _bigScreen(tester);
      final model = testModel();
      await tester.pumpWidget(_app(model));

      await tester.tap(find.text('MC C'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(strings.messageAction));
      await tester.pumpAndSettle();

      expect(find.text('hey, are you on the mesh?'), findsOneWidget);
    });
  });
}
