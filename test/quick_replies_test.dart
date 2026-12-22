import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/core/chat_library.dart';
import 'package:meshbase/core/strings.dart';
import 'package:meshbase/features/chats/chat_thread_page.dart';
import 'package:meshbase/features/settings/quick_replies_page.dart';

void main() {
  testWidgets('edit, add, remove and reset templates in app settings', (
    tester,
  ) async {
    final library = ChatLibrary();
    await library.setTemplates(['one', 'two']);
    await tester.pumpWidget(
      MaterialApp(
        theme: MeshbaseTheme.light(),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => QuickRepliesPage(library: library),
                ),
              ),
              child: const Text('Edit'),
            ),
          ),
        ),
      ),
    );
    Future<void> tap(Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    await tap(find.text('Edit'));
    final replies = find.byType(TextFormField);
    expect(
      tester.getTopLeft(replies.last).dy -
          tester.getBottomLeft(replies.first).dy,
      greaterThanOrEqualTo(16),
    );
    expect(
      tester
              .getTopLeft(
                find.widgetWithText(TextButton, strings.resetTemplates),
              )
              .dy -
          tester
              .getBottomLeft(
                find.widgetWithText(OutlinedButton, strings.addTemplate),
              )
              .dy,
      greaterThanOrEqualTo(12),
    );
    await tester.enterText(find.byType(TextFormField).first, 'new');
    await tap(find.byTooltip(strings.removeTemplate).last);
    await tap(find.text(strings.addTemplate));
    await tap(find.text(strings.saveTemplates));
    expect(find.text(strings.emptyTemplate), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).last, 'another');
    await tap(find.text(strings.saveTemplates));
    expect(library.templates, ['new', 'another']);
    await tap(find.text('Edit'));
    await tap(find.text(strings.resetTemplates));
    await tap(find.text(strings.saveTemplates));
    expect(library.templates, strings.quickReplies);
  });
  testWidgets('template text cannot trigger menu actions', (tester) async {
    final library = ChatLibrary();
    await library.setTemplates(['saved']);
    await tester.pumpWidget(
      MaterialApp(
        theme: MeshbaseTheme.dark(),
        home: ChatThreadPage(
          title: 'Ada',
          threadKey: 'contact:x',
          isChannel: false,
          messages: const [],
          library: library,
          onSend: (_) => fail('sent'),
        ),
      ),
    );
    await tester.tap(find.byTooltip(strings.insertReply));
    await tester.pumpAndSettle();
    expect(find.text(strings.templateTitle), findsOneWidget);
    expect(find.widgetWithText(TextButton, strings.editAction), findsOneWidget);
    await tester.tap(find.text('saved'));
    await tester.pumpAndSettle();
    expect(library.draft('contact:x'), 'saved');
  });

  testWidgets('insert sheet edits quick replies without losing the draft', (
    tester,
  ) async {
    final library = ChatLibrary();
    await library.setTemplates(['saved']);
    await tester.pumpWidget(
      MaterialApp(
        theme: MeshbaseTheme.dark(),
        home: ChatThreadPage(
          title: 'Ada',
          threadKey: 'contact:x',
          isChannel: false,
          messages: const [],
          library: library,
          onSend: (_) => fail('sent'),
        ),
      ),
    );
    await tester.enterText(find.byType(TextField), 'unsent draft ');
    await tester.pump();
    await tester.tap(find.byTooltip(strings.insertReply));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, strings.editAction));
    await tester.pumpAndSettle();
    expect(find.byType(QuickRepliesPage), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).first, 'edited');
    await tester.tap(find.text(strings.saveTemplates));
    await tester.pumpAndSettle();
    expect(library.templates, ['edited']);
    expect(find.byType(QuickRepliesPage), findsNothing);
    // The sheet reopens with the edited reply and the draft still in place.
    await tester.tap(find.text('edited'));
    await tester.pumpAndSettle();
    expect(library.draft('contact:x'), 'unsent draft edited');
  });
}
