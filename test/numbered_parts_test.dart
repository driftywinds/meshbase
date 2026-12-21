import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/core/multipart.dart';
import 'package:meshbase/core/numbered_parts.dart';
import 'package:meshbase/core/strings.dart';
import 'package:meshbase/features/chats/chat_thread_page.dart';

ChatMessageView _part(
  String text, {
  String? sender = 'Ada',
  bool outgoing = false,
  int type = 0,
  int minute = 0,
  String? prefix,
}) => ChatMessageView(
  id: text,
  text: text,
  time: DateTime(2026, 12, 20, 12, minute),
  isOutbound: outgoing,
  senderName: sender,
  txtType: type,
  frameSenderPrefix: prefix,
);
String? _join(List<ChatMessageView> frames, {bool channel = true}) =>
    joinedChatParts(
      frames,
      frames.length - 1,
      channel: channel,
      groupGap: const Duration(minutes: 5),
    );
void main() {
  test('direct and channel splits round trip through the reading view', () {
    final draft = List.filled(12, 'North 🌍  east\nwest').join(' ');
    final frames = splitChatText(draft, 24).map((text) => _part(text)).toList();
    expect(frames.length, greaterThan(9));
    expect(_join(frames), draft);
    expect(_join(frames, channel: false), draft);
  });
  test('read complete adjacent numbered text without guessing across senders or gaps', () {
    final start = _part('[1/2] Hi ');
    final finish = _part('[2/2] 🌍');
    expect(_join([start, finish]), 'Hi 🌍');
    expect(
      _join([
        _part('[1/2] a', sender: null),
        _part('[2/2] b', sender: null),
      ], channel: false),
      'ab',
    );
    for (final bad in [
      _part('[1/2] Hi ', sender: 'Jo'),
      _part('[1/2] a', outgoing: true),
      _part('[1/2] a', type: 3),
      _part('[1/2] a', prefix: '010203040506'),
      _part('[1/3] a'),
      _part('[2/2] a'),
      _part('[1/2] a', minute: -8),
    ]) {
      expect(_join([bad, finish]), isNull);
    }
    expect(_join([finish]), isNull);
    expect(_join([start, _part('other'), finish]), isNull);
    expect(
      _join([_part('[1/2] a', sender: null), _part('[2/2] b', sender: null)]),
      isNull,
    );
  });
  testWidgets(
    'complete series offers a reader without replacing either original',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: MeshbaseTheme.light(),
          home: ChatThreadPage(
            threadKey: 'channel:0',
            title: 'Public',
            isChannel: true,
            messages: [_part('[1/2] North'), _part('[2/2] bound')],
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('[1/2] North'), findsOneWidget);
      expect(find.text('[2/2] bound'), findsOneWidget);
      await tester.tap(find.text(strings.readParts));
      await tester.pumpAndSettle();
      expect(find.text('Northbound'), findsOneWidget);
      expect(find.text(strings.channelWarning), findsWidgets);
      await tester.tap(find.text(strings.closeAction));
      await tester.pumpAndSettle();
      expect(find.text('[2/2] bound'), findsOneWidget);
    },
  );
}
