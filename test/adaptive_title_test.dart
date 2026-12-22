import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/app/widgets/adaptive_title.dart';
import 'package:meshbase/core/strings.dart';

void main() {
  Future<void> showBar(
    WidgetTester tester,
    String label,
    double width,
    double scale,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 720);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: MeshbaseTheme.dark(),
        initialRoute: '/page',
        home: const SizedBox(),
        routes: {
          '/page': (_) => MediaQuery(
            data: MediaQueryData(
              size: Size(width, 720),
              textScaler: TextScaler.linear(scale),
              boldText: scale > 1,
              letterSpacingOverride: scale > 1 ? 1 : null,
            ),
            child: Builder(
              builder: (context) => Scaffold(
                appBar: actionAppBar(
                  context,
                  title: label,
                  actions: [
                    for (var i = 0; i < 3; i++)
                      IconButton(
                        onPressed: () {},
                        icon: const Icon(Icons.refresh),
                      ),
                  ],
                ),
              ),
            ),
          ),
        },
      ),
    );
    await tester.pumpAndSettle();
  }

  for (final width in [320.0, 360.0, 600.0]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets(
        'Telemetry history shows full title and three actions at $width / $scale',
        (tester) async {
          final label = strings.telemetryHistory;
          await showBar(tester, label, width, scale);
          final title = find.text(label);
          final bar = tester.getRect(find.byType(AppBar));
          final rect = tester.getRect(title);
          expect(rect.top, greaterThanOrEqualTo(bar.top));
          expect(rect.bottom, lessThanOrEqualTo(bar.bottom));
          expect(rect.right, lessThanOrEqualTo(bar.right));
          expect(
            tester.renderObject<RenderParagraph>(title).didExceedMaxLines,
            isFalse,
          );
          final buttons = find.byIcon(Icons.refresh);
          expect(buttons.hitTestable(), findsNWidgets(3));
          for (var i = 0; i < 3; i++) {
            expect(tester.getRect(buttons.at(i)).overlaps(rect), isFalse);
          }
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
  testWidgets('long node names remain readable by scrolling', (tester) async {
    final label = 'Long contact name ' * 10;
    await showBar(tester, label, 320, 1);
    final scroller = find.descendant(
      of: find.byType(AdaptiveTitle),
      matching: find.byType(SingleChildScrollView),
    );
    expect(scroller, findsOneWidget);
    final before = tester.getTopLeft(find.text(label));
    await tester.drag(scroller, const Offset(-150, 0));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text(label)).dx, lessThan(before.dx));
  });
}
