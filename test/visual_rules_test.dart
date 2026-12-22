import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/app/widgets/mesh_widgets.dart';
import 'package:meshbase/core/chat_message.dart';

Color? _paintedColor(WidgetTester tester, String text) {
  final paragraph = tester.widget<RichText>(
    find.descendant(of: find.text(text), matching: find.byType(RichText)),
  );
  return paragraph.text.style?.color;
}

void main() {
  for (final (name, theme, palette) in <(String, ThemeData, MeshbasePalette)>[
    ('dark', MeshbaseTheme.dark(), MeshbasePalette.dark),
    ('light', MeshbaseTheme.light(), MeshbasePalette.light),
  ]) {
    testWidgets('$name: unstyled subtitles are quieter than their titles', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Scaffold(
            body: Column(
              children: <Widget>[
                const ListTile(title: Text('Tile'), subtitle: Text('Quiet')),
                SwitchListTile(
                  title: const Text('Switch'),
                  subtitle: const Text('Also quiet'),
                  value: true,
                  onChanged: (_) {},
                ),
              ],
            ),
          ),
        ),
      );
      expect(_paintedColor(tester, 'Tile'), palette.textPrimary);
      expect(_paintedColor(tester, 'Switch'), palette.textPrimary);
      expect(_paintedColor(tester, 'Quiet'), palette.textSecondary);
      expect(_paintedColor(tester, 'Also quiet'), palette.textSecondary);
    });

    testWidgets('$name: section headings do not spend the accent', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: const Scaffold(body: SectionHeader('Radio')),
        ),
      );
      expect(_paintedColor(tester, 'Radio'), palette.textSecondary);
    });
  }

  testWidgets('read-only facts are compact, tappable rows keep 48 dp', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: MeshbaseTheme.dark(),
        home: Scaffold(
          body: Column(
            children: <Widget>[
              const ValueRow(label: 'Fact', value: '1'),
              ValueRow(label: 'Opens', value: '2', onTap: () {}),
            ],
          ),
        ),
      ),
    );
    final heights = tester
        .widgetList<ValueRow>(find.byType(ValueRow))
        .map((row) => tester.getSize(find.byWidget(row)).height)
        .toList();
    expect(heights.first, lessThan(MeshbaseTarget.minSize));
    expect(heights.last, greaterThanOrEqualTo(MeshbaseTarget.minSize));
    expect(find.byIcon(Icons.chevron_right), findsOneWidget);
  });

  testWidgets('a long value wraps below its label at 360 dp', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const label = 'Allowed repeat frequencies';
    const value = '433.000 MHz, 869.495 MHz, 918.000 MHz';
    await tester.pumpWidget(
      MaterialApp(
        theme: MeshbaseTheme.dark(),
        home: Scaffold(
          body: ValueRow(label: label, value: value, onTap: () {}),
        ),
      ),
    );
    expect(
      tester.getTopLeft(find.text(value)).dy,
      greaterThanOrEqualTo(tester.getBottomLeft(find.text(label)).dy),
    );
    expect(tester.takeException(), isNull);
  });

  test('every component uses the chosen font', () {
    for (final (font, expected) in <(String?, String)>[
      (null, 'Roboto'),
      ('Custom', 'Custom'),
    ]) {
      final theme = MeshbaseTheme.dark(font: font);
      final styles = <TextStyle?>[
        theme.textTheme.bodyMedium,
        theme.appBarTheme.titleTextStyle,
        theme.listTileTheme.titleTextStyle,
        theme.listTileTheme.subtitleTextStyle,
        theme.tabBarTheme.labelStyle,
        theme.tabBarTheme.unselectedLabelStyle,
        theme.navigationBarTheme.labelTextStyle?.resolve(<WidgetState>{}),
        theme.filledButtonTheme.style?.textStyle?.resolve(<WidgetState>{}),
        theme.outlinedButtonTheme.style?.textStyle?.resolve(<WidgetState>{}),
        theme.textButtonTheme.style?.textStyle?.resolve(<WidgetState>{}),
      ];
      for (final style in styles) {
        expect(style?.fontFamily, expected);
      }
    }
  });

  testWidgets('short card content starts at the leading edge', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: MeshbaseTheme.dark(),
        home: const Scaffold(body: MeshCard(children: <Widget>[Text('Hi')])),
      ),
    );
    expect(tester.getTopLeft(find.text('Hi')).dx, MeshbaseSpace.gutter);
  });

  test('colours come from the theme, never from a literal', () {
    final literal = RegExp(r'\bColor\(0x|\bColor\.from|\bColors\.');
    final offenders = <String>[
      for (final file in Directory('lib').listSync(recursive: true))
        if (file is File &&
            file.path.endsWith('.dart') &&
            !file.path.endsWith('meshbase_theme.dart') &&
            file.readAsStringSync().contains(literal))
          file.path,
    ];
    expect(offenders, isEmpty, reason: 'See docs/style-sheet.md, section 3');
  });

  test('facts share one date, voltage and duration format', () {
    final now = DateTime(2026, 12, 22, 16);
    final time = DateTime(2026, 12, 21, 15, 58, 7);
    expect(formatDateTime(time, now: now), '21 Dec, 15:58');
    expect(formatDateTime(time, now: now, seconds: true), '21 Dec, 15:58:07');
    expect(
      formatDateTime(DateTime(2025, 3, 4, 5, 6), now: now),
      '4 Mar 2025, 05:06',
    );
    expect(formatVolts(4034), '4.03 V');
    expect(formatDuration(const Duration(seconds: 45)), '45s');
    expect(formatDuration(const Duration(minutes: 12)), '12m');
    expect(formatDuration(const Duration(seconds: 27668)), '7h 41m');
    expect(formatDuration(const Duration(days: 3, hours: 4)), '3d 4h');
  });
}
