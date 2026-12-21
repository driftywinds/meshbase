import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/core/app_model.dart';
import 'package:meshbase/core/chat_library.dart';
import 'package:meshbase/core/strings.dart';
import 'package:meshbase/features/chats/chat_thread_page.dart';

void main() {
  testWidgets(
    'large text and narrow screens keep all reactions and actions reachable',
    (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final sent = <String>[];
      final library = ChatLibrary();
      await tester.pumpWidget(
        MaterialApp(
          theme: MeshbaseTheme.dark(),
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(320, 568),
              textScaler: TextScaler.linear(1.6),
            ),
            child: ChatThreadPage(
              title: 'Field',
              threadKey: 'contact:a',
              library: library,
              isChannel: false,
              messages: [
                ChatMessageView(
                  id: 'id',
                  text: '30.807579, 76.730329',
                  isOutbound: false,
                  time: DateTime(2026),
                ),
              ],
              channels: const [
                ChatChannelView(id: '1', name: '#local', hash: 1),
              ],
              openChannel: (_) {},
              onSend: sent.add,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final numbers = tester
          .widgetList<RichText>(find.byType(RichText))
          .where((rich) => rich.text.toPlainText().contains(RegExp('[0-9]')));
      expect(numbers, isNotEmpty);
      for (final rich in numbers) {
        expect(rich.text.style?.fontFamily, isNot('JoyPixels'));
        expect(
          rich.text.style?.fontFamilyFallback ?? [],
          isNot(contains('JoyPixels')),
        );
      }
      await tester.longPress(find.byKey(const ValueKey('message-body-id')));
      await tester.pumpAndSettle();
      expect(find.byTooltip(Strings.selectMessages), findsOneWidget);
      expect(find.byTooltip(Strings.quoteReply), findsOneWidget);
      expect(find.byTooltip(Strings.starMessage), findsOneWidget);
      expect(
        tester.widget<Text>(find.text('👍')).style?.fontFamily,
        'JoyPixels',
      );
      final first = tester.getRect(find.byTooltip('React with 👍'));
      final last = tester.getRect(find.byTooltip('React with 🙏'));
      expect(first.height, greaterThanOrEqualTo(48));
      expect(last.bottom, greaterThan(first.bottom));
      final fourth = tester.getRect(find.byTooltip('React with 😮'));
      expect(fourth.left, first.left);
      expect(fourth.top, last.top);
      expect(first.width, greaterThanOrEqualTo(48));
      await tester.ensureVisible(find.byTooltip('React with 🙏'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('React with 🙏'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(Strings.cancelAction));
      await tester.pumpAndSettle();
      expect(sent, isEmpty);
      expect(library.reactionsAccepted, isFalse);
      expect(tester.takeException(), isNull);
    },
  );
}
