import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/core/strings.dart';
import 'package:meshbase/features/chats/chat_thread_page.dart';

Widget _app(ChatThreadPage page) =>
    MaterialApp(theme: MeshbaseTheme.dark(), home: page);

void main() {
  group('chat thread', () {
    testWidgets('a channel thread names senders, warns the names are claimed, '
        'and shows no delivery ticks', (tester) async {
      await tester.pumpWidget(
        _app(
          ChatThreadPage(
            title: '# public',
            isChannel: true,
            messages: <ChatMessageView>[
              ChatMessageView(
                id: 'in-1',
                text: 'hello mesh',
                isOutbound: false,
                senderName: 'anna',
                time: DateTime(2026, 1, 1, 14, 3),
              ),
              ChatMessageView(
                id: 'out-1',
                text: 'hi there',
                isOutbound: true,
                status: MessageStatus.sent,
                time: DateTime(2026, 1, 1, 14, 2),
              ),
            ],
          ),
        ),
      );

      expect(find.text(Strings.channelWarning), findsOneWidget);
      expect(find.text('anna'), findsOneWidget);
      expect(find.text('hello mesh'), findsOneWidget);
      // A channel message has no per-recipient acknowledgement: no tick, even
      // on an outbound message that carries a status.
      expect(find.byIcon(Icons.check), findsNothing);
      expect(find.byTooltip(Strings.statusSent), findsNothing);
      expect(find.byTooltip(Strings.statusAcknowledged), findsNothing);
    });

    testWidgets('a direct thread shows the four delivery states', (
      tester,
    ) async {
      final now = DateTime(2026, 1, 1, 14, 0);
      await tester.pumpWidget(
        _app(
          ChatThreadPage(
            title: 'drifty',
            isChannel: false,
            messages: <ChatMessageView>[
              for (final entry in MessageStatus.values)
                ChatMessageView(
                  id: entry.name,
                  text: 'state ${entry.name}',
                  isOutbound: true,
                  status: entry,
                  time: now,
                ),
            ],
          ),
        ),
      );

      expect(find.byTooltip(Strings.statusQueued), findsOneWidget);
      expect(find.byTooltip(Strings.statusSent), findsOneWidget);
      expect(find.byTooltip(Strings.statusAcknowledged), findsOneWidget);
      expect(find.byTooltip(Strings.statusFailed), findsOneWidget);
    });

    testWidgets('tapping a failed message asks for a retry', (tester) async {
      final retried = <String>[];
      await tester.pumpWidget(
        _app(
          ChatThreadPage(
            title: 'drifty',
            isChannel: false,
            onRetry: (ChatMessageView message) => retried.add(message.id),
            messages: <ChatMessageView>[
              ChatMessageView(
                id: 'msg-1',
                text: 'oops',
                isOutbound: true,
                status: MessageStatus.failed,
                time: DateTime(2026, 1, 1, 14, 0),
              ),
            ],
          ),
        ),
      );

      await tester.tap(find.text('oops'));
      expect(retried, <String>['msg-1']);
    });

    testWidgets('the composer counts UTF-8 bytes and blocks oversize sends', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app(const ChatThreadPage(title: 'drifty', isChannel: false)),
      );

      final field = find.byType(TextField);
      await tester.enterText(field, 'a' * 160);
      await tester.pump();

      expect(find.text(Strings.bytesLeft(0)), findsOneWidget);
      expect(_sendButton(tester).onPressed, isNotNull);

      // A multi-byte character counts for more than one byte.
      await tester.enterText(field, '${'a' * 159}é');
      await tester.pump();

      expect(find.text(Strings.messageTooLong), findsOneWidget);
      expect(_sendButton(tester).onPressed, isNull);
    });

    testWidgets('sending appends a queued message and clears the composer', (
      tester,
    ) async {
      final sent = <String>[];
      await tester.pumpWidget(
        _app(
          ChatThreadPage(title: 'drifty', isChannel: false, onSend: sent.add),
        ),
      );

      // Empty: the send button is disabled.
      expect(_sendButton(tester).onPressed, isNull);

      await tester.enterText(find.byType(TextField), 'first contact');
      await tester.pump();
      await tester.tap(find.byTooltip(Strings.sendTooltip));
      await tester.pump();

      expect(sent, <String>['first contact']);
      expect(find.text('first contact'), findsOneWidget);
      expect(find.byTooltip(Strings.statusQueued), findsOneWidget);
      expect(find.text(Strings.bytesLeft(160)), findsOneWidget);
    });

    testWidgets('an empty thread says where history lives', (tester) async {
      await tester.pumpWidget(
        _app(const ChatThreadPage(title: 'drifty', isChannel: false)),
      );

      expect(find.text(Strings.threadNoMessages), findsOneWidget);
      expect(find.text(Strings.threadNoMessagesBody), findsOneWidget);
    });

    testWidgets('a disconnected radio warns without blocking the composer', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app(
          const ChatThreadPage(
            title: 'drifty',
            isChannel: false,
            connected: false,
          ),
        ),
      );

      expect(find.text(Strings.radioDisconnectedBar), findsOneWidget);
      expect(find.byType(TextField), findsOneWidget);
    });
  });
}

IconButton _sendButton(WidgetTester tester) {
  return tester.widget<IconButton>(
    find.ancestor(
      of: find.byIcon(Icons.send),
      matching: find.byType(IconButton),
    ),
  );
}
