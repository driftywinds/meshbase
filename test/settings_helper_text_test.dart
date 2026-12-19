import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/core/strings.dart';
import 'package:meshbase/features/settings/input_dialog.dart';

import 'test_fonts.dart';

/// The helper the frequency row builds from the device
/// (`radio_settings_page.dart`, `_editFrequency`): unit, firmware-backed
/// range and the current value.
final String _frequencyHelper = unitHelper(
  unit: Strings.frequencyUnit,
  range: Strings.frequencyRangeInUnit,
  current: '867.200',
);

/// A phone-width viewport; the default test surface is 800x600, wider than a
/// phone, which hides helpers that ellipsize at phone width.
void _phone(WidgetTester tester) {
  tester.view.physicalSize = const Size(360, 800);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

/// Hosts the shared prompt behind a button, the way the settings rows do.
Widget _app({
  required double textScale,
  required String title,
  required String helper,
  String? Function(String value)? validator,
}) {
  return MaterialApp(
    theme: MeshbaseTheme.dark(),
    builder: (BuildContext context, Widget? child) => MediaQuery(
      data: MediaQuery.of(context)
          .copyWith(textScaler: TextScaler.linear(textScale)),
      child: child!,
    ),
    home: Builder(
      builder: (BuildContext context) => Scaffold(
        body: Center(
          child: TextButton(
            onPressed: () => promptText(
              context,
              title: title,
              initial: '867.200',
              helper: helper,
              validator: validator,
            ),
            child: const Text('open prompt'),
          ),
        ),
      ),
    ),
  );
}

Future<void> _openPrompt(WidgetTester tester) async {
  await tester.tap(find.text('open prompt'));
  await tester.pumpAndSettle();
  expect(find.byType(AlertDialog), findsOneWidget);
}

/// Number of laid-out line boxes for the whole paragraph; more than one means
/// the text really wrapped rather than being clipped or ellipsized.
int _lineCount(RenderParagraph paragraph) {
  final String text = paragraph.text.toPlainText();
  return paragraph
      .getBoxesForSelection(
        TextSelection(baseOffset: 0, extentOffset: text.length),
      )
      .map((TextBox box) => box.top)
      .toSet()
      .length;
}

void main() {
  // Phone-width wrapping is measured with the font the app uses on Android.
  setUpAll(loadRobotoForTests);

  test(
    'the theme allows helper and error text to wrap (app display policy)',
    () {
      for (final ThemeData theme in <ThemeData>[
        MeshbaseTheme.dark(),
        MeshbaseTheme.light(),
      ]) {
        expect(theme.inputDecorationTheme.helperMaxLines, 6);
        expect(theme.inputDecorationTheme.errorMaxLines, 6);
      }
    },
  );

  for (final double textScale in <double>[1.0, 1.3]) {
    for (final (String name, String title, String helper)
        in <(String, String, String)>[
          ('frequency', Strings.frequencyLabel, _frequencyHelper),
          ('other parameters', Strings.otherParamsRow, Strings.otherParamsHint),
        ]) {
      testWidgets('$name helper is shown in full in the prompt at 360x800, '
          'text scale $textScale', (tester) async {
        _phone(tester);
        await tester.pumpWidget(
          _app(textScale: textScale, title: title, helper: helper),
        );
        await _openPrompt(tester);

        final field = tester.widget<TextField>(find.byType(TextField));
        expect(field.decoration?.helperText, helper);
        expect(field.decoration?.helperMaxLines, 6);
        expect(field.decoration?.errorMaxLines, 6);

        final helperFinder = find.text(helper);
        expect(helperFinder, findsOneWidget);
        final paragraph = tester.renderObject<RenderParagraph>(helperFinder);
        expect(paragraph.text.toPlainText(), helper);
        expect(paragraph.didExceedMaxLines, isFalse);
        expect(
          _lineCount(paragraph),
          greaterThan(1),
          reason: 'the real helper needs more than one line at 360dp',
        );
        expect(paragraph.overflow, TextOverflow.ellipsis);
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets(
    'a long validation error is shown in full under the field at 360x800',
    (tester) async {
      _phone(tester);
      await tester.pumpWidget(
        _app(
          textScale: 1.3,
          title: Strings.txPowerRow,
          helper: unitHelper(
            unit: Strings.txPowerUnit,
            range: '-9 to 20',
            current: '20',
          ),
          validator: (String value) => Strings.txPowerRangeError,
        ),
      );
      await _openPrompt(tester);
      await tester.enterText(find.byType(TextField), '99');
      await tester.tap(find.text(Strings.saveAction));
      await tester.pumpAndSettle();

      // The prompt stays open on a rejected draft and shows the validator's
      // message in full instead of truncating it to one line.
      expect(find.byType(AlertDialog), findsOneWidget);
      final errorFinder = find.text(Strings.txPowerRangeError);
      expect(errorFinder, findsOneWidget);
      final paragraph = tester.renderObject<RenderParagraph>(errorFinder);
      expect(paragraph.didExceedMaxLines, isFalse);
      expect(
        tester
            .widget<TextField>(find.byType(TextField))
            .decoration
            ?.errorMaxLines,
        6,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'the prompt scrolls rather than overflowing when the keyboard leaves '
    'little room for a multi-line helper',
    (tester) async {
      _phone(tester);
      await tester.pumpWidget(
        _app(
          textScale: 1.3,
          title: Strings.otherParamsRow,
          helper: Strings.otherParamsHint,
        ),
      );
      await _openPrompt(tester);
      expect(
        tester.widget<AlertDialog>(find.byType(AlertDialog)).scrollable,
        isTrue,
      );

      // The keyboard covers most of the 800dp-high screen. The dialog's body
      // is scrollable, so it lays out without a RenderFlex overflow.
      tester.view.viewInsets = const FakeViewPadding(bottom: 520);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();

      final paragraph = tester.renderObject<RenderParagraph>(
        find.text(Strings.otherParamsHint),
      );
      expect(paragraph.didExceedMaxLines, isFalse);
      expect(tester.takeException(), isNull);
      // The scrollable is inside the dialog and the buttons remain on screen.
      expect(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(Scrollable),
        ),
        findsWidgets,
      );
      expect(find.text(Strings.saveAction).hitTestable(), findsOneWidget);
    },
  );
}
