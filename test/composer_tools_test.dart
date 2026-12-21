import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/core/chat_library.dart';
import 'package:meshbase/core/strings.dart';
import 'package:meshbase/features/chats/chat_thread_page.dart';

void main() {
  testWidgets(
    'swipe prepends an editable plain text quote without discarding existing text',
    (tester) async {
      final library = ChatLibrary();
      await tester.pumpWidget(
        MaterialApp(
          theme: MeshbaseTheme.light(),
          home: ChatThreadPage(
            title: 'Ada',
            isChannel: false,
            threadKey: 'contact:x',
            library: library,
            messages: [
              ChatMessageView(
                id: 'a',
                text: 'Ready?\n🌎',
                time: DateTime.now(),
                isOutbound: false,
              ),
            ],
          ),
        ),
      );
      await tester.enterText(find.byType(TextField), 'yes');
      await tester.drag(find.text('Ready?\n🌎'), const Offset(120, 0));
      await tester.pumpAndSettle();
      expect(library.draft('contact:x'), '> Ready?\n> 🌎\nyes');
      await tester.longPress(find.text('Ready?\n🌎'));
      await tester.pumpAndSettle();
      expect(find.byTooltip(Strings.quoteReply), findsOneWidget);
    },
  );
}
