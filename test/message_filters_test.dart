import 'package:flutter_test/flutter_test.dart';
import 'package:meshbase/core/chat_message.dart';
import 'package:meshbase/core/message_filters.dart';

ChatMessageView incoming({
  String? sender,
  String text = 'hello',
  bool outbound = false,
}) => ChatMessageView(
  id: 'one',
  text: text,
  isOutbound: outbound,
  senderName: sender,
  time: DateTime(2026),
);

void main() {
  test('blocks contact threads and claimed channel names separately', () {
    final rules = MessageFilters.decode(
      MessageFilters(
        contacts: {'contact:abc': 'Alpha'},
        names: {'bob'},
      ).encode(),
    );
    expect(rules.reason('contact:abc', incoming()), 'Blocked contact');
    expect(rules.reason('cli:abc', incoming()), isNull);
    expect(rules.reason('channel:1', incoming(sender: 'Alpha')), isNull);
    expect(
      rules.reason('channel:1', incoming(sender: ' BOB ')),
      'Blocked channel name',
    );
    expect(rules.reason('channel:1', incoming(sender: 'Bobcat')), isNull);
    expect(rules.reason('contact:abc', incoming(outbound: true)), isNull);
  });
}
