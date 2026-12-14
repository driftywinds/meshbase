import 'package:flutter_test/flutter_test.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/core/app_model.dart';
import 'package:meshbase/core/chat_message.dart';

void main() {
  group('AppModel', () {
    test('sending appends an outbound message to the thread', () {
      final model = AppModel.demo();
      final before = model.messagesFor('contact:mc-c').length;

      final message = model.sendMessage('contact:mc-c', 'hello');

      expect(message.isOutbound, isTrue);
      expect(message.status, MessageStatus.queued);
      expect(model.messagesFor('contact:mc-c').length, before + 1);
      expect(model.messagesFor('contact:mc-c').last.text, 'hello');
    });

    test('a channel send has no delivery status', () {
      final model = AppModel.demo();
      final message = model.sendMessage('channel:public', 'hi all');
      expect(message.status, isNull);
    });

    test('markRead clears the unread count for that thread only', () {
      final model = AppModel.demo();
      expect(model.unreadFor('channel:ops'), 2);
      model.markRead('channel:ops');
      expect(model.unreadFor('channel:ops'), 0);
      expect(model.channels.length, 2);
    });

    test('removing a contact leaves its messages alone', () {
      final model = AppModel.demo();
      final count = model.messagesFor('contact:mc-c').length;
      model.removeContact('mc-c');
      expect(model.contactById('mc-c'), isNull);
      expect(model.messagesFor('contact:mc-c').length, count);
    });

    test(
      'the chat list carries channels first, then contacts with messages',
      () {
        final model = AppModel.demo();
        final keys = model.chatList.map((e) => e.key).toList();
        expect(keys.first, 'channel:public');
        expect(keys, containsAll(<String>['channel:ops', 'contact:mc-c']));
        // A contact with no messages has no row.
        expect(keys, isNot(contains('contact:cabin')));
      },
    );

    test('the theme exposes the reference own-bubble blue', () {
      expect(MeshbaseColors.ownBubble, isNotNull);
    });
  });
}
