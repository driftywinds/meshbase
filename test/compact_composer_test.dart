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
  testWidgets('the byte count shares the composer row and expands on demand', (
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
    final send = find.byTooltip(Strings.sendTooltip);
    final initial = tester.getRect(field);
    expect(initial.height, lessThanOrEqualTo(56));
    expect(tester.getCenter(counter).dy, closeTo(tester.getCenter(send).dy, 1));
    expect(tester.getSize(counter).height, greaterThanOrEqualTo(48));
    expect(tester.getSize(counter).width, greaterThanOrEqualTo(48));
    await tester.tap(counter);
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(counter).dy,
      greaterThanOrEqualTo(tester.getBottomLeft(field).dy),
    );
    expect(
      find.text(Strings.directBudgetExplanation(maxDirectTextBytes)),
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
    expect(find.text(Strings.partBytesLeft(1)), findsOneWidget);
    expect(
      tester.getTopLeft(counter).dy,
      greaterThanOrEqualTo(tester.getBottomLeft(field).dy),
    );
    expect(tester.widget<TextField>(field).focusNode!.hasFocus, isTrue);
    expect(tester.widget<TextField>(field).controller!.text, draft);
    await tester.enterText(field, '');
    await tester.pumpAndSettle();
    expect(tester.getRect(field), initial);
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
}
