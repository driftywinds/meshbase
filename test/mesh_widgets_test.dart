import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/app/widgets/mesh_widgets.dart';
import 'package:meshbase/app/widgets/result_sheet.dart';
import 'package:meshbase/core/strings.dart';

Widget _app(Widget child) => MaterialApp(
  theme: MeshbaseTheme.dark(),
  home: Scaffold(body: child),
);

void main() {
  testWidgets('empty, failed and loading states communicate their purpose', (
    tester,
  ) async {
    for (final theme in [MeshbaseTheme.dark(), MeshbaseTheme.light()]) {
      for (final failed in [false, true]) {
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: Scaffold(
              body: failed
                  ? LoadFailure(error: 'Offline', onRetry: () {})
                  : const EmptyState(icon: Icons.search, title: 'No matches'),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final icon = find.byIcon(failed ? Icons.error_outline : Icons.search);
        final palette = tester.element(icon).palette;
        expect(
          tester.widget<Icon>(icon).color,
          failed ? palette.onDangerContainer : palette.onAccentContainer,
        );
      }
    }
    await tester.pumpWidget(_app(const LoadingView()));
    expect(find.bySemanticsLabel(Strings.loading), findsOneWidget);
  });

  for (final theme in [MeshbaseTheme.dark(), MeshbaseTheme.light()]) {
    testWidgets(
      'shared surfaces adapt to narrow large text in ${theme.brightness}',
      (tester) async {
        var taps = 0;
        const label = 'Radio identifier';
        const value = '6C42F0890EB98111DCAD61E42F1AC931';
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: Scaffold(
              body: Builder(
                builder: (context) => MediaQuery(
                  data: MediaQuery.of(context)
                      .copyWith(textScaler: const TextScaler.linear(2)),
                  child: SizedBox(
                    width: 320,
                    child: ListView(
                      children: [
                        MeshCard(
                          children: [
                            ValueRow(
                              label: label,
                              value: value,
                              monospace: true,
                              onTap: () => taps++,
                            ),
                          ],
                        ),
                        StatusBanner(
                          text: 'Radio offline',
                          action: TextButton(
                            onPressed: () {},
                            child: const Text('Connect'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        expect(tester.takeException(), isNull);
        expect(
          tester.getTopLeft(find.text(value)).dy,
          greaterThanOrEqualTo(tester.getBottomLeft(find.text(label)).dy),
        );
        expect(
          tester.getTopLeft(find.text(value)).dx,
          tester.getTopLeft(find.text(label)).dx,
        );
        expect(
          tester.getTopLeft(find.text('Connect')).dy,
          greaterThan(tester.getBottomLeft(find.text('Radio offline')).dy),
        );
        await tester.tap(find.text(label));
        expect(taps, 1);
      },
    );
  }

  group('MeshbaseTone', () {
    test('is stable for a seed, ignoring case and surrounding space', () {
      expect(
        identical(MeshbaseTone.of('anna'), MeshbaseTone.of('  ANNA ')),
        isTrue,
      );
    });

    test('always yields a palette entry', () {
      const seeds = <String>['', 'a', '# public', 'North repeater', '🛰'];
      for (final seed in seeds) {
        expect(MeshbaseTone.palette, contains(MeshbaseTone.of(seed)));
      }
    });
  });

  group('initialOf', () {
    test('uses the first visible character, upper-cased', () {
      expect(initialOf('anne'), 'A');
      expect(initialOf('  élan'), 'É');
    });

    test('skips a channel hash and falls back to a question mark', () {
      expect(initialOf('# public'), 'P');
      expect(initialOf('   '), '?');
      expect(initialOf('#'), '?');
    });
  });

  testWidgets('MeshLogo renders the supplied mark with a tint', (tester) async {
    await tester.pumpWidget(
      _app(const MeshLogo(size: 32, color: Colors.white)),
    );
    await tester.pumpAndSettle();

    expect(find.byType(SvgPicture), findsOneWidget);
    expect(find.bySemanticsLabel(Strings.appName), findsOneWidget);
  });

  testWidgets('EmptyState shows title, body and action', (tester) async {
    await tester.pumpWidget(
      _app(
        EmptyState(
          icon: Icons.forum_outlined,
          title: 'Nothing here',
          body: 'Come back later',
          action: FilledButton(onPressed: () {}, child: const Text('Act')),
        ),
      ),
    );
    expect(find.text('Nothing here'), findsOneWidget);
    expect(find.text('Come back later'), findsOneWidget);
    expect(find.text('Act'), findsOneWidget);
  });

  testWidgets('StatusBanner shows its text', (tester) async {
    await tester.pumpWidget(
      _app(const StatusBanner(text: 'Radio offline', tone: BannerTone.warning)),
    );
    expect(find.text('Radio offline'), findsOneWidget);
  });

  testWidgets('StatusBanner centres a wrapped notice with its action', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var taps = 0;
    final notice = find.text(Strings.radioDisconnectedBar);
    final onConnect = find.widgetWithText(TextButton, 'Connect now');
    await tester.pumpWidget(
      _app(
        StatusBanner(
          text: Strings.radioDisconnectedBar,
          icon: Icons.link_off,
          action: TextButton(
            onPressed: () => taps++,
            child: const Text('Connect now'),
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
    final render = tester.renderObject<RenderParagraph>(notice);
    // The square test font makes every glyph exactly fontSize wide and tall.
    // The full notice only fits on one line if its text slot can hold that
    // many glyphs; this slot is narrower and therefore wraps naturally.
    final glyphWidth = render.text.style!.fontSize!;
    expect(
      render.size.width,
      lessThan(render.text.toPlainText().length * glyphWidth),
    );
    expect(
      render.size.height,
      greaterThanOrEqualTo(2 * glyphWidth),
      reason: 'the notice must wrap past a single line at phone width',
    );
    expect(render.didExceedMaxLines, false);
    final icon = tester.getCenter(find.byIcon(Icons.link_off));
    final text = tester.getCenter(notice);
    final action = tester.getCenter(onConnect);
    expect(text.dy, closeTo(icon.dy, 1));
    expect(action.dy, closeTo(icon.dy, 1));
    expect(action.dy, closeTo(text.dy, 1));
    expect(tester.getRect(onConnect).height, greaterThanOrEqualTo(48));
    expect(tester.getRect(find.byType(StatusBanner)).width, 360);

    await tester.tap(onConnect);
    expect(taps, 1);
  });

  testWidgets('MeshCard lays its rows out with a hairline between them', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        const MeshCard(
          children: <Widget>[Text('one'), Text('two'), Text('three')],
        ),
      ),
    );
    expect(find.text('one'), findsOneWidget);
    expect(find.text('three'), findsOneWidget);
    expect(find.byType(Divider), findsNWidgets(2));
  });

  testWidgets('MeshCard can drop its dividers', (tester) async {
    await tester.pumpWidget(
      _app(
        const MeshCard(
          dividers: false,
          children: <Widget>[Text('one'), Text('two')],
        ),
      ),
    );
    expect(find.byType(Divider), findsNothing);
  });

  testWidgets('ValueRow shows its label and value and handles a tap', (
    tester,
  ) async {
    var taps = 0;
    await tester.pumpWidget(
      _app(ValueRow(label: 'Gain', value: '12 dB', onTap: () => taps++)),
    );
    expect(find.text('Gain'), findsOneWidget);
    expect(find.text('12 dB'), findsOneWidget);
    await tester.tap(find.text('Gain'));
    expect(taps, 1);
  });

  testWidgets('LoadFailure shows the error and retries on demand', (
    tester,
  ) async {
    var retries = 0;
    await tester.pumpWidget(
      _app(LoadFailure(error: 'timed out', onRetry: () => retries++)),
    );
    expect(find.text(Strings.loadFailed), findsOneWidget);
    expect(find.text('timed out'), findsOneWidget);
    await tester.tap(find.text(Strings.refreshAction));
    expect(retries, 1);
  });

  testWidgets('LoadingView shows a progress indicator', (tester) async {
    await tester.pumpWidget(_app(const LoadingView()));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  testWidgets('RawValueRow groups hex for scanning and copies the raw value', (
    tester,
  ) async {
    String? copied;
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (
      MethodCall call,
    ) async {
      if (call.method == 'Clipboard.setData') {
        copied = (call.arguments as Map)['text'] as String?;
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    await tester.pumpWidget(
      _app(
        const RawValueRow(
          label: 'Path bytes',
          value: 'aa11bb22ccdd',
          caption: 'Radio-reported contact route',
          monospace: true,
        ),
      ),
    );
    expect(find.text('aa11 bb22 ccdd'), findsOneWidget);
    expect(find.text('Radio-reported contact route'), findsOneWidget);
    final copy = find.byTooltip(Strings.copyFieldValue('Path bytes'));
    expect(tester.getSize(copy), const Size(48, 48));
    await tester.tap(copy);
    await tester.pump();
    expect(copied, 'aa11bb22ccdd');
    expect(find.text(Strings.copiedToClipboard), findsOneWidget);

    await tester.pumpWidget(
      _app(const RawValueRow(label: 'Position', value: null)),
    );
    expect(find.text(Strings.notReported), findsOneWidget);
    expect(find.byType(IconButton), findsNothing);
  });

  testWidgets(
    'ResultSheet leaves room for long labels and a single copy target',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      const label = 'Received signal strength';
      await tester.pumpWidget(
        _app(
          const MediaQuery(
            data: MediaQueryData(
              size: Size(320, 640),
              textScaler: TextScaler.linear(1.5),
            ),
            child: ResultSheet(
              title: 'Signal',
              transcript: 'RSSI',
              fields: [ResultField(label: label, value: '-82 dBm')],
            ),
          ),
        ),
      );
      expect(find.byIcon(Icons.copy), findsNWidgets(2));
      final copy = find.byTooltip(Strings.copyFieldValue(label));
      expect(tester.getSize(copy), const Size(48, 48));
      expect(
        tester.getTopRight(find.text(label)).dx,
        lessThanOrEqualTo(tester.getTopLeft(copy).dx),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('ResultSheet offers transcript, per-field and copy-all text', (
    tester,
  ) async {
    final copied = <String>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (
      MethodCall call,
    ) async {
      if (call.method == 'Clipboard.setData') {
        copied.add((call.arguments as Map)['text'] as String);
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    await tester.pumpWidget(
      _app(
        const ResultSheet(
          title: 'Traced · Trace path · 14:05:09',
          transcript: 'Hops: 2\\nSNR to node: 7.50 dB',
          fields: <ResultField>[
            ResultField(label: 'Hops', value: '2', caption: 'From trace'),
            ResultField(label: 'SNR', value: '7.50 dB'),
          ],
        ),
      ),
    );
    expect(find.byType(SelectableText), findsNWidgets(3));
    expect(find.textContaining('Trace path'), findsOneWidget);
    await tester.tap(find.byTooltip(Strings.copyFieldValue('Hops')));
    await tester.pump();
    await tester.tap(find.byTooltip(Strings.copyFieldValue('SNR')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey<String>('result-copy-all')));
    await tester.pump();
    expect(copied, <String>['2', '7.50 dB', 'Hops: 2\\nSNR to node: 7.50 dB']);
  });
}
