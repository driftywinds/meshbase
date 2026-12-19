import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/app/widgets/unread_count_badge.dart';
import 'package:meshbase/core/strings.dart';

import 'test_fonts.dart';

Widget _badge(int count) => MaterialApp(
  theme: MeshbaseTheme.dark(),
  home: Scaffold(
    body: Center(child: UnreadCountBadge(count: count)),
  ),
);

void main() {
  // Badge geometry is measured with Roboto, the font the app uses on Android:
  // one 11sp digit is narrower than the 20dp minimum, two digits are wider.
  setUpAll(loadRobotoForTests);

  test('formatUnreadCount shows counts through 99 and caps larger ones', () {
    expect(formatUnreadCount(0), '0');
    expect(formatUnreadCount(1), '1');
    expect(formatUnreadCount(9), '9');
    expect(formatUnreadCount(42), '42');
    expect(formatUnreadCount(99), '99');
    expect(formatUnreadCount(100), '99+');
    expect(formatUnreadCount(1234), '99+');
  });

  for (final int count in <int>[1, 9, 42, 99, 100, 1234]) {
    testWidgets('unread badge for $count is a centred 20dp count', (
      tester,
    ) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      await tester.pumpWidget(_badge(count));
      await tester.pumpAndSettle();

      final String expected = count > 99 ? '99+' : '$count';
      final Finder pill = find.byKey(
        const ValueKey<String>('unread-badge-pill'),
      );
      expect(pill, findsOneWidget);
      final Finder label = find.descendant(
        of: pill,
        matching: find.text(expected),
      );
      expect(label, findsOneWidget);
      if (count > 99) expect(find.text('$count'), findsNothing);
      expect(find.byType(Text), findsOneWidget);

      final Size size = tester.getSize(pill);
      expect(size.height, 20);
      if (count < 10) {
        // A single digit fits inside the 20dp minimum, so it is a circle.
        // Use a tight compare: any extra padding widens it beyond the circle.
        expect(size.width, 20, reason: 'one digit should be a circle');
      } else {
        expect(
          size.width,
          greaterThan(20),
          reason: 'two or more glyphs should grow into a pill',
        );
      }

      final RenderParagraph paragraph = tester.renderObject<RenderParagraph>(
        label,
      );
      expect(paragraph.didExceedMaxLines, isFalse);
      final Text text = tester.widget<Text>(label);
      expect(text.data, expected);
      expect(text.maxLines, 1);
      expect(text.textAlign, TextAlign.center);
      // Trimming the extra ascent/descent makes the text box the glyph box,
      // so centring the box is centring the digits.
      expect(text.textHeightBehavior?.applyHeightToFirstAscent, isFalse);
      expect(text.textHeightBehavior?.applyHeightToLastDescent, isFalse);
      expect(text.style?.fontWeight, FontWeight.bold);
      expect(text.style?.fontSize, 11);
      expect(text.style?.height, 1.0);
      expect(
        text.style?.fontFeatures,
        contains(const FontFeature.tabularFigures()),
      );
      expect(text.style?.color, MeshbasePalette.dark.onAccent);

      // The Text's own box - not a stretched layout slot - is centred on the
      // pill in both axes.
      final Offset pillCentre = tester.getCenter(pill);
      final Offset textCentre = tester.getCenter(label);
      expect(textCentre.dx, closeTo(pillCentre.dx, 0.75));
      expect(textCentre.dy, closeTo(pillCentre.dy, 0.75));
      expect(tester.getSize(label).height, lessThan(size.height));

      final ShapeDecoration decoration =
          tester.widget<Container>(pill).decoration! as ShapeDecoration;
      expect(decoration.color, MeshbasePalette.dark.accent);
      expect(decoration.shape, isA<StadiumBorder>());

      // The semantics announcement is the full count, never the capped label.
      expect(
        find.bySemanticsLabel(Strings.unreadCountSemantics(count)),
        findsOneWidget,
      );
      semantics.dispose();
    });
  }
}
