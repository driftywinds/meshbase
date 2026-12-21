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
  test('channel phrases are literal and repeats require same channel, name and receipt window', () {
    final rules = MessageFilters.decode(
      MessageFilters(phrases: {'a.b'}, repeats: true).encode(),
    );
    expect(rules.reason('contact:abc', incoming(text: 'A.B')), isNull);
    expect(
      rules.reason('channel:0', incoming(text: 'A.B!')),
      'Filtered phrase',
    );
    String? check(String key, String name, int minute) => rules.reason(
      key,
      incoming(text: 'axb', sender: name),
      receivedAt: DateTime(2026, 1, 1, 1, minute),
    );
    expect(check('channel:0', 'Alice', 0), isNull);
    expect(check('channel:1', 'Alice', 0), isNull);
    expect(check('channel:1', 'Bob', 0), isNull);
    expect(check('channel:0', 'Alice', 0), 'Repeated message');
    expect(check('channel:0', 'Alice', 1), isNull);
  });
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
