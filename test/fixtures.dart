import 'package:meshbase/core/app_model.dart';
import 'package:meshbase/core/chat_message.dart';

/// Sample state for widget and model tests only. The app itself starts empty
/// and never seeds placeholder radios, channels, contacts or messages.
AppModel testModel() {
  final now = DateTime.now();
  final channels = <ChatChannelView>[
    const ChatChannelView(id: 'public', name: 'Public', hash: 0x0B),
    const ChatChannelView(id: 'ops', name: 'Ops', hash: 0x4D),
  ];
  final contacts = <ContactView>[
    ContactView(
      id: 'mc-c',
      name: 'MC C',
      type: ContactType.chat,
      publicKeyHex:
          'a2700e82faa3b1c4d5e6f7a8b9c0d1e2f3a4b5c6d7e8f9a0b1c2d3e4f5a6b7c8',
      lastAdvert: now.subtract(const Duration(minutes: 12)),
      outPathLen: 0x00,
    ),
    ContactView(
      id: 'anne',
      name: 'Anne',
      type: ContactType.chat,
      publicKeyHex:
          'b3700e82faa3b1c4d5e6f7a8b9c0d1e2f3a4b5c6d7e8f9a0b1c2d3e4f5a6b7c9',
      lastAdvert: now.subtract(const Duration(hours: 3)),
      outPathLen: 0x00,
      flags: 0x01,
    ),
    ContactView(
      id: 'north-repeater',
      name: 'North repeater',
      type: ContactType.repeater,
      publicKeyHex:
          'c4700e82faa3b1c4d5e6f7a8b9c0d1e2f3a4b5c6d7e8f9a0b1c2d3e4f5a6b7ca',
      lastAdvert: now.subtract(const Duration(minutes: 40)),
      outPathLen: 0x02,
      outPathHex: 'a1b2',
      latE6: 223572,
      lonE6: 11416923,
    ),
    ContactView(
      id: 'cabin',
      name: 'Cabin room',
      type: ContactType.roomServer,
      publicKeyHex:
          'd5700e82faa3b1c4d5e6f7a8b9c0d1e2f3a4b5c6d7e8f9a0b1c2d3e4f5a6b7cb',
      lastAdvert: now.subtract(const Duration(days: 1)),
      outPathLen: 0x03,
      outPathHex: 'c1d2e3',
    ),
  ];
  final threads = <String, List<ChatMessageView>>{
    'channel:public': <ChatMessageView>[
      ChatMessageView(
        id: 'p1',
        text: 'anyone hearing the repeater?',
        isOutbound: false,
        senderName: 'anne',
        time: now.subtract(const Duration(minutes: 31)),
      ),
      ChatMessageView(
        id: 'p2',
        text: 'loud and clear from here',
        isOutbound: true,
        time: now.subtract(const Duration(minutes: 28)),
      ),
    ],
    'channel:ops': <ChatMessageView>[
      ChatMessageView(
        id: 'o1',
        text: 'Net check at 20:00',
        isOutbound: false,
        senderName: 'north',
        time: now.subtract(const Duration(minutes: 7)),
      ),
      ChatMessageView(
        id: 'o2',
        text: 'bringing the spare antenna',
        isOutbound: false,
        senderName: 'anne',
        time: now.subtract(const Duration(minutes: 5)),
      ),
    ],
    'contact:mc-c': <ChatMessageView>[
      ChatMessageView(
        id: 'm1',
        text: 'hey, are you on the mesh?',
        isOutbound: false,
        time: now.subtract(const Duration(minutes: 18)),
      ),
      ChatMessageView(
        id: 'm2',
        text: 'yes — testing Meshbase',
        isOutbound: true,
        status: MessageStatus.acknowledged,
        time: now.subtract(const Duration(minutes: 17)),
      ),
    ],
    'contact:anne': <ChatMessageView>[
      ChatMessageView(
        id: 'a1',
        text: 'the new client looks good',
        isOutbound: false,
        time: now.subtract(const Duration(hours: 3)),
      ),
    ],
  };
  return AppModel(
    connection: RadioConnection.connected,
    device: const RadioDevice(
      name: 'Heltec V3',
      firmware: 'v1.19.0',
      nodeName: 'drifty',
      publicKeyHex:
          'e6700e82faa3b1c4d5e6f7a8b9c0d1e2f3a4b5c6d7e8f9a0b1c2d3e4f5a6b7cc',
      channelSlots: 8,
      contactCap: 100,
      freqKhz: 867200,
      bwHz: 62500,
      sf: 7,
      cr: 5,
      txPowerDbm: 22,
      batteryMv: 4150,
      storageUsedKb: 128,
      storageTotalKb: 2048,
      pathHashMode: 0,
    ),
    channels: channels,
    contacts: contacts,
    threads: threads,
    unread: const <String, int>{'channel:ops': 2},
    unreadBoundaries: const <String, String>{'channel:ops': 'o1'},
  );
}
