import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/core/chat_library.dart';
import 'package:meshbase/core/strings.dart';
import 'package:meshbase/features/chats/chat_thread_page.dart';
import 'package:meshbase/features/chats/saved_messages.dart';

void main() {
  testWidgets('saved note actions stay clear of the editor above keyboard', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 792);
    tester.view.viewInsets = const FakeViewPadding(bottom: 377);
    addTearDown(tester.view.reset);
    final library = ChatLibrary();
    await library.saveNote('Field notes');
    await tester.pumpWidget(
      MaterialApp(
        theme: MeshbaseTheme.dark(),
        home: SavedMessages(library: library, insert: true),
      ),
    );
    final save = tester.getRect(find.byTooltip(strings.saveNote));
    final field = tester.getRect(find.byType(TextField));
    expect(save.left - field.right, greaterThanOrEqualTo(8));
    expect(save.bottom, lessThanOrEqualTo(415));
    expect(
      field.top - tester.getBottomLeft(find.byType(ListView)).dy,
      greaterThanOrEqualTo(12),
    );
    expect(
      tester.getTopLeft(find.byTooltip(strings.deleteNote)).dy -
          tester.getBottomLeft(find.text('Field notes')).dy,
      greaterThanOrEqualTo(8),
    );
    expect(tester.takeException(), isNull);
  });
  testWidgets('reduced motion jumps to the latest message immediately', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: MeshbaseTheme.dark(),
        home: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: ChatThreadPage(
              title: 'Ada',
              threadKey: 'contact:a',
              isChannel: false,
              messages: [
                for (var i = 0; i < 60; i++)
                  ChatMessageView(
                    id: '$i',
                    text: 'Message $i',
                    time: DateTime.now(),
                    isOutbound: false,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    final scroll = tester.state<ScrollableState>(
      find
          .descendant(
            of: find.byType(ListView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    scroll.position.jumpTo(600);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip(strings.jumpToLatestTooltip));
    expect(scroll.position.pixels, 0);
  });
  testWidgets(
    'complete received parts collapse and expand without losing original text',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: MeshbaseTheme.light(),
          home: ChatThreadPage(
            title: 'Ada',
            isChannel: false,
            threadKey: 'contact:x',
            library: ChatLibrary(),
            messages: [
              for (final text in ['[1/2] first ', '[2/2] second'])
                ChatMessageView(
                  id: text,
                  text: text,
                  time: DateTime.now(),
                  isOutbound: false,
                ),
            ],
          ),
        ),
      );
      await tester.tap(find.byTooltip(strings.collapseParts));
      await tester.pumpAndSettle();
      expect(find.text('first second'), findsOneWidget);
      expect(find.text('[2/2] second'), findsNothing);
      await tester.tap(find.text(strings.expandParts));
      await tester.pumpAndSettle();
      expect(find.text('[2/2] second'), findsOneWidget);
    },
  );
  testWidgets('select and save messages in conversation order', (tester) async {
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
            for (final text in ['first', 'second'])
              ChatMessageView(
                id: text,
                text: text,
                time: DateTime.now(),
                isOutbound: false,
              ),
          ],
        ),
      ),
    );
    await tester.longPress(find.text('second'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip(strings.selectMessages));
    await tester.pumpAndSettle();
    await tester.tap(find.text('first'));
    await tester.pump();
    await tester.tap(find.byTooltip(strings.saveNote));
    await tester.pumpAndSettle();
    expect(library.notes.single.value, 'first\nsecond');
  });
  testWidgets(
    'multipart byte help includes numbering and optional whitespace savings',
    (tester) async {
      final library = ChatLibrary();
      await tester.pumpWidget(
        MaterialApp(
          theme: MeshbaseTheme.dark(),
          home: ChatThreadPage(
            title: 'Ada',
            isChannel: false,
            threadKey: 'contact:x',
            library: library,
            maxTextBytes: 15,
          ),
        ),
      );
      await tester.enterText(find.byType(TextField), 'hello   test here');
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('composer-byte-counter')));
      await tester.pumpAndSettle();
      expect(find.textContaining('17 text bytes +'), findsOneWidget);
      expect(find.textContaining(strings.extraWhitespace(2)), findsOneWidget);
      expect(library.draft('contact:x'), 'hello   test here');
    },
  );
  testWidgets('coordinates require preview confirmation and preserve signs', (
    tester,
  ) async {
    String? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                result = await previewCoordinates(
                  context,
                  const LatLng(-12.25, 34.123456),
                );
              },
              child: const Text('pick'),
            ),
          ),
        ),
      ),
    );
    for (final action in [strings.closeAction, strings.insertText]) {
      await tester.tap(find.text('pick'));
      await tester.pumpAndSettle();
      expect(find.text('-12.250000, 34.123456'), findsOneWidget);
      await tester.tap(find.text(action));
      await tester.pumpAndSettle();
      expect(
        result,
        action == strings.closeAction ? null : '-12.250000, 34.123456',
      );
    }
  });
  testWidgets('insert quick replies and saved text without sending', (
    tester,
  ) async {
    final library = ChatLibrary();
    await library.saveNote('my response');
    final sent = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: MeshbaseTheme.dark(),
        home: ChatThreadPage(
          title: 'Ada',
          isChannel: false,
          threadKey: 'contact:x',
          library: library,
          onSend: sent.add,
        ),
      ),
    );
    await tester.tap(find.byTooltip(strings.insertReply));
    await tester.pumpAndSettle();
    await tester.tap(find.text(strings.quickReplies.first));
    await tester.pumpAndSettle();
    expect(library.draft('contact:x'), strings.quickReplies.first);
    await tester.enterText(find.byType(TextField), 'Draft: ');
    await tester.tap(find.byTooltip(strings.insertReply));
    await tester.pumpAndSettle();
    await tester.tap(find.text(strings.savedMessages));
    await tester.pumpAndSettle();
    await tester.tap(find.text(strings.insertText));
    await tester.pumpAndSettle();
    expect(library.draft('contact:x'), 'Draft: my response');
    expect(sent, isEmpty);
  });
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
      expect(find.byTooltip(strings.quoteReply), findsOneWidget);
    },
  );
}
