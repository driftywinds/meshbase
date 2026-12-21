import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/core/chat_library.dart';
import 'package:meshbase/core/strings.dart';
import 'package:meshbase/features/chats/chat_thread_page.dart';
import 'package:meshcore_protocol/meshcore_protocol.dart'
    show maxDirectTextBytes;

import 'test_fonts.dart';

void main() {
  setUpAll(loadRobotoForTests);
  testWidgets('one pill holds both actions above a compact expandable count', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        theme: MeshbaseTheme.dark(),
        home: ChatThreadPage(
          threadKey: 'contact:compact',
          title: 'Alex',
          isChannel: false,
          library: ChatLibrary(),
        ),
      ),
    );
    final counter = find.byKey(const ValueKey('composer-byte-counter'));
    final field = find.byType(TextField);
    final send = find.byTooltip(strings.sendTooltip);
    final initial = tester.getRect(field);
    expect(initial.height, lessThanOrEqualTo(56));
    final pill = tester.getRect(find.byKey(const ValueKey('composer-pill')));
    expect(pill.height, closeTo(56, 1));
    for (final action in [find.byTooltip(strings.insertReply), send]) {
      final rect = tester.getRect(action);
      expect(rect.size, const Size.square(48));
      expect(pill.contains(rect.center), isTrue);
      expect(rect.center.dy, closeTo(pill.center.dy, 1));
    }
    final compact = tester.getRect(counter);
    expect(compact.top, pill.bottom);
    expect(compact.height, 24);
    expect(compact.width, pill.width);
    expect(
      tester.getTopRight(find.text('0/157')).dx,
      closeTo(pill.right - 8, 1),
    );
    await tester.tap(counter);
    await tester.pumpAndSettle();
    expect(tester.getSize(counter).height, greaterThan(compact.height));
    expect(
      tester.getTopLeft(counter).dy,
      greaterThanOrEqualTo(tester.getBottomLeft(field).dy),
    );
    expect(
      find.text(strings.directBudgetExplanation(maxDirectTextBytes)),
      findsOneWidget,
    );
    await tester.tap(counter);
    await tester.pumpAndSettle();
    expect(tester.getRect(field), initial);
    await tester.enterText(field, 'line one\nline two\nline three');
    await tester.pumpAndSettle();
    expect(tester.getSize(field).height, greaterThan(initial.height));
    final draft = 'x' * (maxDirectTextBytes - 1);
    await tester.enterText(field, draft);
    await tester.pumpAndSettle();
    expect(find.text(strings.partBytesLeft(1)), findsOneWidget);
    expect(
      tester.getTopLeft(counter).dy,
      greaterThanOrEqualTo(tester.getBottomLeft(field).dy),
    );
    expect(tester.widget<TextField>(field).focusNode!.hasFocus, isTrue);
    expect(tester.widget<TextField>(field).controller!.text, draft);
    await tester.enterText(field, '');
    await tester.pumpAndSettle();
    expect(tester.getRect(field), initial);
    expect(tester.getRect(counter), compact);
  });
  testWidgets(
    'large text on narrow screens keeps the byte count below the field',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          theme: MeshbaseTheme.dark(),
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(320, 800),
              textScaler: TextScaler.linear(2),
            ),
            child: ChatThreadPage(
              threadKey: 'channel:0',
              title: 'Public',
              isChannel: true,
              library: ChatLibrary(),
            ),
          ),
        ),
      );
      final counter = find.byKey(const ValueKey('composer-byte-counter'));
      expect(
        tester.getTopLeft(counter).dy,
        greaterThanOrEqualTo(tester.getBottomLeft(find.byType(TextField)).dy),
      );
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('near-limit help can collapse with large text and keyboard', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: MeshbaseTheme.dark(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(2)),
          child: child!,
        ),
        home: ChatThreadPage(
          threadKey: 'contact:small',
          title: 'Alex',
          isChannel: false,
          library: ChatLibrary(),
        ),
      ),
    );
    final field = find.byType(TextField);
    final draft = 'x' * (maxDirectTextBytes - 1);
    await tester.enterText(field, draft);
    tester.view.viewInsets = const FakeViewPadding(bottom: 260);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final counter = find.byKey(const ValueKey('composer-byte-counter'));
    final help = find.text(strings.directBudgetExplanation(maxDirectTextBytes));
    expect(help, findsOneWidget);
    await tester.tap(counter);
    await tester.pumpAndSettle();
    expect(help, findsNothing);
    expect(find.text(strings.partBytesLeft(1)), findsOneWidget);
    expect(find.byTooltip(strings.sendTooltip).hitTestable(), findsOneWidget);
    expect(tester.widget<TextField>(field).controller!.text, draft);
    expect(tester.takeException(), isNull);
  });
}
