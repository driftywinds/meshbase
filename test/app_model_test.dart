import 'package:flutter_test/flutter_test.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/core/app_model.dart';
import 'package:meshbase/core/chat_message.dart';
import 'package:meshbase/core/chat_text_size.dart';
import 'package:meshbase/core/delivery_status_display.dart';

import 'fixtures.dart';

void main() {
  group('AppModel', () {
    test('sending appends an outbound message to the thread', () {
      final model = testModel();
      final before = model.messagesFor('contact:mc-c').length;

      final message = model.sendMessage('contact:mc-c', 'hello');

      expect(message.isOutbound, isTrue);
      expect(message.status, MessageStatus.queued);
      expect(model.messagesFor('contact:mc-c').length, before + 1);
      expect(model.messagesFor('contact:mc-c').last.text, 'hello');
    });

    test('a channel send starts queued so it can be resumed', () {
      final model = testModel();
      final message = model.sendMessage('channel:public', 'hi all');
      expect(message.status, MessageStatus.queued);
    });

    test('chat text size defaults to Default and notifies only on change', () {
      final model = testModel();
      expect(model.chatTextSize, ChatTextSize.defaultSize);
      var notifications = 0;
      model.addListener(() => notifications++);

      model.setChatTextSize(ChatTextSize.large);
      expect(model.chatTextSize, ChatTextSize.large);
      expect(notifications, 1);

      model.setChatTextSize(ChatTextSize.large);
      expect(notifications, 1);
    });

    test(
      'delivery status display defaults to Compact and notifies only on change',
      () {
        final model = testModel();
        expect(model.deliveryStatusDisplay, DeliveryStatusDisplay.compact);
        var notifications = 0;
        model.addListener(() => notifications++);

        model.setDeliveryStatusDisplay(DeliveryStatusDisplay.descriptive);
        expect(model.deliveryStatusDisplay, DeliveryStatusDisplay.descriptive);
        expect(notifications, 1);

        model.setDeliveryStatusDisplay(DeliveryStatusDisplay.descriptive);
        expect(notifications, 1);

        model.setDeliveryStatusDisplay(DeliveryStatusDisplay.compact);
        expect(model.deliveryStatusDisplay, DeliveryStatusDisplay.compact);
        expect(notifications, 2);
      },
    );

    test('markRead clears the unread count for that thread only', () {
      final model = testModel();
      expect(model.unreadFor('channel:ops'), 2);
      model.markRead('channel:ops');
      expect(model.unreadFor('channel:ops'), 0);
      expect(model.channels.length, 2);
    });

    test('contact route labels distinguish flood, direct and hop counts', () {
      final contact = testModel().contactById('mc-c')!;
      expect(contact.copyWith(outPathLen: 0xFF).routeLabel, 'Flood');
      expect(contact.copyWith(outPathLen: 0x00).routeLabel, 'Direct');
      expect(contact.copyWith(outPathLen: 0x01).routeLabel, 'Direct · 1 hop');
      expect(contact.copyWith(outPathLen: 0x02).routeLabel, 'Direct · 2 hops');
      // The fuller label used by details and chat headers stays unchanged.
      expect(
        contact.copyWith(outPathLen: 0x02).pathLabel,
        'Path: Direct · 2 hops',
      );
    });

    test('latest received SNR uses only direct messages and keeps zero', () {
      final model = testModel();
      // Anne's only received message predates stored SNR; no thread means none.
      expect(model.latestReceivedSnrFor('contact:anne'), isNull);
      expect(model.latestReceivedSnrFor('contact:cabin'), isNull);
      expect(model.latestReceivedSnrFor('contact:missing'), isNull);

      model.addMessage(
        'contact:mc-c',
        ChatMessageView(
          id: 'rx-snr',
          text: 'with signal',
          isOutbound: false,
          time: DateTime(2026, 12, 18, 10),
          snr: -1.25,
        ),
      );
      expect(model.latestReceivedSnrFor('contact:mc-c'), -1.25);

      // A later outbound send never replaces the received SNR.
      model.addMessage(
        'contact:mc-c',
        ChatMessageView(
          id: 'tx-later',
          text: 'reply',
          isOutbound: true,
          time: DateTime(2026, 12, 18, 10, 1),
          snr: 9.0,
        ),
      );
      expect(model.latestReceivedSnrFor('contact:mc-c'), -1.25);

      // Zero is a real reported value, not a missing one.
      model.addMessage(
        'contact:mc-c',
        ChatMessageView(
          id: 'rx-zero',
          text: 'zero',
          isOutbound: false,
          time: DateTime(2026, 12, 18, 10, 2),
          snr: 0,
        ),
      );
      expect(model.latestReceivedSnrFor('contact:mc-c'), 0);

      // A newer legacy received row has no SNR: hide rather than reuse the
      // older value under a "last msg SNR" label.
      model.addMessage(
        'contact:mc-c',
        ChatMessageView(
          id: 'rx-legacy',
          text: 'legacy frame',
          isOutbound: false,
          time: DateTime(2026, 12, 18, 10, 3),
        ),
      );
      expect(model.latestReceivedSnrFor('contact:mc-c'), isNull);

      // Channel and CLI SNR never becomes a per-contact value.
      model.addMessage(
        'channel:public',
        ChatMessageView(
          id: 'channel-snr',
          text: 'channel frame',
          isOutbound: false,
          senderName: 'anne',
          time: DateTime(2026, 12, 18, 10, 4),
          snr: 12.5,
        ),
      );
      model.addMessage(
        'cli:mc-c',
        ChatMessageView(
          id: 'cli-snr',
          text: 'cli reply',
          isOutbound: false,
          time: DateTime(2026, 12, 18, 10, 5),
          snr: 15.5,
        ),
      );
      expect(model.latestReceivedSnrFor('channel:public'), isNull);
      expect(model.latestReceivedSnrFor('cli:mc-c'), isNull);
    });

    test('acknowledgeMessage stores the radio-reported trip time', () {
      final model = testModel();
      final message = model.sendMessage('contact:mc-c', 'ack me');
      model.updateMessageStatus(message.id, MessageStatus.sent);
      var notifications = 0;
      model.addListener(() => notifications++);

      model.acknowledgeMessage(message.id, tripTimeMs: 321);

      final updated = model.messageById(message.id)!;
      expect(updated.status, MessageStatus.acknowledged);
      expect(updated.ackTripTimeMs, 321);
      expect(updated.snr, isNull);
      expect(updated.pathLength, isNull);
      expect(notifications, 1);

      final zero = model.sendMessage('contact:mc-c', 'zero trip');
      model.updateMessageStatus(zero.id, MessageStatus.sent);
      model.acknowledgeMessage(zero.id, tripTimeMs: 0);
      expect(model.messageById(zero.id)!.ackTripTimeMs, 0);
    });

    test('removing a contact leaves its messages alone', () {
      final model = testModel();
      final count = model.messagesFor('contact:mc-c').length;
      model.removeContact('mc-c');
      expect(model.contactById('mc-c'), isNull);
      expect(model.messagesFor('contact:mc-c').length, count);
    });

    test('a channel sender resolves to a unique local alias only', () {
      final model = testModel();
      model.putContact(model.contactById('anne')!.copyWith(localName: 'Annie'));
      expect(model.channelSenderLabel('Anne'), 'Annie');
      expect(model.channelSenderLabel('anne'), 'anne');

      model.ensureContact(
        const ContactView(
          id: 'duplicate-anne',
          name: 'Anne',
          type: ContactType.chat,
          publicKeyHex: 'e6700e82faa3b1c4d5e6f7a8b9c0d1e2f3a4b5c6d7e8f9a0b1c2d3e4f5a6b7cc',
        ),
      );
      expect(model.channelSenderLabel('Anne'), 'Anne');
    });

    test('a renamed contact keeps matching its last advert name', () {
      final model = testModel();
      final contact = model.contactById('anne')!;
      model.putContact(contact.copyWith(name: 'Falroth', advertName: 'Anne'));
      expect(model.channelSenderLabel('Anne'), 'Falroth');
      model.putContact(model.contactById('anne')!.copyWith(localName: 'Annie'));
      expect(model.channelSenderLabel('Anne'), 'Annie');
    });

    test('a thread whose contact vanished stays visible as Unknown node', () {
      final model = testModel();
      model.removeContact('mc-c');
      expect(
        model.chatList.map((MapEntry<String, ChatMessageView?> e) => e.key),
        contains('contact:mc-c'),
      );
      expect(model.displayTitleFor('contact:mc-c'), 'Unknown node');
    });

    test('empty channels are hidden except the Public channel', () {
      final model = testModel();
      model.replaceContacts(model.contacts);
      // Add an empty, named channel and an empty chat contact.
      model.ensureChannel(
        const ChatChannelView(id: '40', name: 'Channel 2', hash: 0),
      );
      model.ensureContact(
        const ContactView(
          id: '010203040506',
          name: 'Fresh',
          type: ContactType.chat,
          publicKeyHex: '010203040506',
        ),
      );

      final keys = model.chatList.map((e) => e.key).toList();
      expect(keys, isNot(contains('channel:40')));
      // A chat contact is a DM row even with no messages yet.
      expect(keys, contains('contact:010203040506'));
      // The public channel is always a row.
      expect(keys, contains('channel:public'));
    });

    test('when a channel receives a message it joins the chat list', () {
      final model = testModel();
      model.ensureChannel(
        const ChatChannelView(id: '40', name: 'Channel 2', hash: 0),
      );
      expect(model.chatList.map((e) => e.key), isNot(contains('channel:40')));
      model.addMessage(
        'channel:40',
        ChatMessageView(
          id: 'x1',
          text: 'hello',
          isOutbound: false,
          time: DateTime(2026, 1, 1),
        ),
      );
      expect(model.chatList.map((e) => e.key), contains('channel:40'));
    });

    test('an unknown-type contact is not treated as chat', () {
      final model = testModel();
      model.ensureContact(
        const ContactView(
          id: 'zz',
          name: 'Transient',
          type: ContactType.unknown,
          publicKeyHex: 'zz',
        ),
      );
      expect(model.chatList.map((e) => e.key), isNot(contains('contact:zz')));
      model.addMessage(
        'contact:zz',
        ChatMessageView(
          id: 'z1',
          text: 'x',
          isOutbound: false,
          time: DateTime(2026, 1, 1),
        ),
      );
      expect(model.chatList.map((e) => e.key), contains('contact:zz'));
    });

    test(
      'the chat list carries channels first, then contacts with messages',
      () {
        final model = testModel();
        final keys = model.chatList.map((e) => e.key).toList();
        expect(keys.first, 'channel:public');
        expect(keys, containsAll(<String>['channel:ops', 'contact:mc-c']));
        // A contact with no messages has no row.
        expect(keys, isNot(contains('contact:cabin')));
      },
    );

    test('the chat list follows latest activity with Public pinned', () {
      final model = testModel();
      model.addMessage(
        'contact:anne',
        ChatMessageView(
          id: 'fresh',
          text: 'just now',
          isOutbound: false,
          time: DateTime.now(),
        ),
      );
      final keys = model.chatList
          .map((MapEntry<String, ChatMessageView?> e) => e.key)
          .toList();
      expect(keys.first, 'channel:public');
      expect(
        keys.indexOf('contact:anne'),
        lessThan(keys.indexOf('contact:mc-c')),
      );
    });

    test('the theme exposes the own-bubble blue', () {
      expect(MeshbasePalette.dark.ownBubble, isNotNull);
    });

    test('an older firmware version does not advertise newer features', () {
      const device = RadioDevice(
        name: 'Old radio',
        firmware: 'v1.8',
        nodeName: 'old',
        publicKeyHex: 'aa',
        channelSlots: 1,
        contactCap: 100,
        freqKhz: 867200,
        bwHz: 62500,
        sf: 7,
        cr: 5,
        txPowerDbm: 20,
        batteryMv: 4000,
        storageUsedKb: 1,
        storageTotalKb: 100,
        pathHashMode: 0,
        firmwareVersion: 8,
      );
      expect(device.supports(8), isTrue);
      expect(device.supports(9), isFalse);
      expect(device.supports(14), isFalse);
    });

    test('markRead tells the persistence callback', () {
      final model = testModel();
      final read = <String>[];
      model.onThreadRead = (String key) async => read.add(key);
      model.markRead('channel:ops');
      expect(read, <String>['channel:ops']);
    });

    test('older history is prepended in order', () {
      final model = testModel();
      final before = model.messagesFor('contact:mc-c').length;
      model.prependMessages('contact:mc-c', <ChatMessageView>[
        ChatMessageView(
          id: 'old',
          text: 'older',
          isOutbound: false,
          time: DateTime(2025, 1, 1),
        ),
      ]);
      final list = model.messagesFor('contact:mc-c');
      expect(list, hasLength(before + 1));
      expect(list.first.id, 'old');
    });

    test('removing or replacing a channel clears its old history', () {
      final model = testModel();
      expect(model.messagesFor('channel:ops'), isNotEmpty);
      model.putChannel(
        const ChatChannelView(id: 'ops', name: 'Ops 2', hash: 0xEE),
      );
      expect(model.messagesFor('channel:ops'), isEmpty);

      model.addMessage(
        'channel:ops',
        ChatMessageView(
          id: 'new',
          text: 'new channel',
          isOutbound: false,
          time: DateTime(2026, 1, 1),
        ),
      );
      model.removeChannel('ops');
      expect(model.messagesFor('channel:ops'), isEmpty);
    });

    test(
      'chat list ordering uses the phone receipt time, not the sender clock',
      () {
        final now = DateTime.now();
        final model = testModel();
        // Anne claims her message was sent tomorrow. The row keeps that
        // sender clock for display, but the conversation must not be lifted
        // above a thread whose message this phone actually received later.
        final claimedFuture = now.add(const Duration(hours: 23));
        model.addMessage(
          'contact:anne',
          ChatMessageView(
            id: 'future-anne',
            text: 'sent tomorrow, apparently',
            isOutbound: false,
            time: claimedFuture,
          ),
        );
        // MC C's message displays a clock five hours ago (a slow sender), but
        // this phone received it half a minute after now.
        model.addMessage(
          'contact:mc-c',
          ChatMessageView(
            id: 'fresh-mc',
            text: 'fresh now',
            isOutbound: false,
            time: now.subtract(const Duration(hours: 5)),
            receivedAt: now.add(const Duration(seconds: 30)),
          ),
        );
        final keys = <String>[
          for (final MapEntry<String, ChatMessageView?> e in model.chatList)
            e.key,
        ];
        expect(keys.first, 'channel:public');
        // The direct list follows receipt time: MC C arrived half a minute
        // after now, Anne's claimed tomorrow clock arrived just now.
        expect(
          keys.indexOf('contact:mc-c'),
          lessThan(keys.indexOf('contact:anne')),
        );
        // The sender-supplied time is kept on the row for display.
        expect(model.messagesFor('contact:anne').last.time, claimedFuture);
      },
    );
  });
}
