import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/core/chat_library.dart';
import 'package:meshbase/core/reactions.dart';
import 'package:meshbase/features/chats/chat_thread_page.dart';

ChatMessageView row(
  String id,
  String text, {
  String? sender,
  bool out = false,
  MessageStatus? status,
}) => ChatMessageView(
  id: id,
  text: text,
  isOutbound: out,
  status: status,
  time: DateTime(2024),
  wireTimestamp: 1700000000,
  senderName: sender,
);

void main() {
  final target = row('a', 'hello', sender: 'Bob');
  ReactionThread group(List<ChatMessageView> rows) =>
      ReactionThread(rows, channel: true, localName: 'Me', peer: 'Group');
  test('MC1 uses packet timestamp and Open Android wire indices match', () {
    // SHA256(hello + 00 f1 53 65) starts d87e5e7379. Open fixture from
    // zjs81/meshcore-open test/reaction_helper_test.dart.
    expect(Reaction.encode(target, '👍', channel: true), '@[Bob]👍\nv1z5wwvs');
    expect(Reaction.openToken(target, 'Bob'), 'e779');
    final rows = [
      row('1', '@[Bob]👍\nv1z5wwvs', sender: 'F'),
      row('2', '👍@[Bob]\nV1Z5WWVS', sender: 'G'),
      row('3', 'r:e779:00', sender: 'G'),
    ];
    expect(group(rows).messages, hasLength(3));
    final thread = group([...rows, target]);
    expect(thread.messages, [target]);
    expect(thread.byId['a']!['👍'], {'F', 'G'});
    expect(thread.anchors['1'], 'a');
  });
  test('malformed and ambiguous reactions stay separate', () {
    for (final text in [
      'hello\nv1z5wwvs',
      '@[Bob]👍abc\nv1z5wwvs',
      'r:abcd:ff',
      '👍\nv1z5wwvs',
    ]) {
      expect(Reaction.parse(row('bad', text), channel: true), isNull);
    }
    final duplicate = row('b', 'hello', sender: 'Bob');
    expect(group([target, duplicate, row('x', 'r:e779:01')]).byId, isEmpty);
    expect(group([target, row('x', '@[Other]👍\nv1z5wwvs')]).byId, isEmpty);
  });
  test('queued and failed reactions keep their retry controls', () {
    for (final status in [MessageStatus.queued, MessageStatus.failed]) {
      expect(
        group([
          target,
          row('x', '@[Bob]👍\nv1z5wwvs', out: true, status: status),
        ]).messages,
        hasLength(2),
      );
    }
  });
  testWidgets(
    'outbound channel badges show counts only for repeated reactions',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: MeshbaseTheme.dark(),
          home: ChatThreadPage(
            title: 'Ops',
            threadKey: 'channel:1',
            localNodeName: 'Bob',
            isChannel: true,
            messages: [
              row('one', 'hello', out: true, status: MessageStatus.sent),
              row('f', '@[Bob]👍\nv1z5wwvs', sender: 'F'),
              row('g', '@[Bob]👍\nv1z5wwvs', sender: 'G'),
              row('h', '@[Bob]😂\nv1z5wwvs', sender: 'H'),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();
      final left = tester.getRect(
        find.bySemanticsLabel(RegExp('2 reactions. Show who reacted')),
      );
      final right = tester.getRect(
        find.bySemanticsLabel(RegExp('1 reaction. Show who reacted')),
      );
      final bubble = tester.getRect(
        find.byKey(const ValueKey('message-body-one')),
      );
      expect(right.right, bubble.right - 6);
      expect(left.right, right.left);
      expect(left.top, bubble.bottom - 4);
      expect(find.text('2'), findsOneWidget);
      expect(find.text('1'), findsNothing);
      await tester.tapAt(left.center);
      await tester.pumpAndSettle();
      expect(find.textContaining('Claimed name · F'), findsOneWidget);
      expect(find.textContaining('Claimed name · G'), findsOneWidget);
    },
  );
  testWidgets('confirm, send, aggregate and inspect a direct reaction', (
    tester,
  ) async {
    final library = ChatLibrary();
    final sent = <String>[];
    final dm = row('dm', 'hello');
    Future<void> render(List<ChatMessageView> messages) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: MeshbaseTheme.dark(),
          home: ChatThreadPage(
            title: 'Bob',
            threadKey: 'contact:1',
            isChannel: false,
            messages: messages,
            library: library,
            onSend: sent.add,
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    await render([dm]);
    await tester.longPress(find.byKey(const ValueKey('message-body-dm')));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('React with 👍'));
    await tester.pumpAndSettle();
    expect(sent, isEmpty);
    await tester.tap(find.text('Send reaction'));
    await tester.pumpAndSettle();
    expect(sent, ['👍\nv1z5wwvs']);
    expect(library.reactionsAccepted, isTrue);
    await render([
      dm,
      row('x', sent.single, out: true, status: MessageStatus.sent),
    ]);
    expect(
      find.bySemanticsLabel(RegExp('1 reaction. Show who reacted')),
      findsOneWidget,
    );
    final badge = find.bySemanticsLabel(RegExp('1 reaction. Show who reacted'));
    final rect = tester.getRect(badge);
    final body = tester.getRect(find.byKey(const ValueKey('message-body-dm')));
    expect(rect.size, const Size.square(32));
    expect(rect.left, body.left + 6);
    expect(rect.top, body.bottom - 4);
    expect(find.text('👍 1'), findsNothing);
    expect(tester.widget<Text>(find.text('👍')).style!.fontFamily, 'JoyPixels');
    await tester.tap(badge);
    await tester.pumpAndSettle();
    expect(find.text('You'), findsOneWidget);
  });
}
