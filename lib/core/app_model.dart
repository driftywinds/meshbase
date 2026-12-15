import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'chat_message.dart';

enum RadioConnection { disconnected, connecting, connected }

/// The seam between the UI model and a live radio. The controller implements
/// it; the demo model leaves it null, so the UI never talks to a transport.
abstract interface class RadioLink {
  Future<void> send({
    required String threadKey,
    required String text,
    required String messageId,
  });
}

enum ContactType { chat, repeater, roomServer, sensor }

@immutable
class RadioDevice {
  const RadioDevice({
    required this.name,
    required this.firmware,
    required this.nodeName,
    required this.publicKeyHex,
    required this.channelSlots,
    required this.contactCap,
    required this.freqKhz,
    required this.bwHz,
    required this.sf,
    required this.cr,
    required this.txPowerDbm,
    required this.batteryMv,
    required this.storageUsedKb,
    required this.storageTotalKb,
    required this.pathHashMode,
  });

  final String name;
  final String firmware;
  final String nodeName;
  final String publicKeyHex;
  final int channelSlots;
  final int contactCap;
  final int freqKhz;
  final int bwHz;
  final int sf;
  final int cr;
  final int txPowerDbm;
  final int batteryMv;
  final int storageUsedKb;
  final int storageTotalKb;
  final int pathHashMode;

  String get publicKeyPrefix =>
      publicKeyHex.length <= 12 ? publicKeyHex : publicKeyHex.substring(0, 12);

  String get frequencyLabel => '${(freqKhz / 1000).toStringAsFixed(3)} MHz';
  String get bandwidthLabel => '${(bwHz / 1000).toStringAsFixed(1)} kHz';
  String get storageLabel => '$storageUsedKb / $storageTotalKb KB';
  String get batteryLabel => '${(batteryMv / 1000).toStringAsFixed(2)} V';
}

@immutable
class ChatChannelView {
  const ChatChannelView({
    required this.id,
    required this.name,
    required this.hash,
    this.unread = 0,
  });

  final String id;
  final String name;
  final int hash;
  final int unread;

  String get key => 'channel:$id';
  String get hashLabel => hash.toRadixString(16).toUpperCase().padLeft(2, '0');
}

@immutable
class ContactView {
  const ContactView({
    required this.id,
    required this.name,
    required this.type,
    required this.publicKeyHex,
    this.lastAdvert,
    this.pathDirect = true,
    this.hops,
    this.latE6,
    this.lonE6,
    this.favourite = false,
  });

  final String id;
  final String name;
  final ContactType type;
  final String publicKeyHex;
  final DateTime? lastAdvert;
  final bool pathDirect;
  final int? hops;
  final int? latE6;
  final int? lonE6;
  final bool favourite;

  String get key => 'contact:$id';
  String get publicKeyPrefix =>
      publicKeyHex.length <= 12 ? publicKeyHex : publicKeyHex.substring(0, 12);

  String get typeLabel => switch (type) {
    ContactType.chat => 'Chat',
    ContactType.repeater => 'Repeater',
    ContactType.roomServer => 'Room server',
    ContactType.sensor => 'Sensor',
  };

  String get pathLabel {
    if (pathDirect) return 'Path: Direct';
    return hops == null ? 'Path: Flood (unknown)' : 'Path: Flood · $hops hops';
  }

  ContactView copyWith({bool? pathDirect, int? hops}) => ContactView(
    id: id,
    name: name,
    type: type,
    publicKeyHex: publicKeyHex,
    lastAdvert: lastAdvert,
    pathDirect: pathDirect ?? this.pathDirect,
    hops: hops ?? this.hops,
    latE6: latE6,
    lonE6: lonE6,
    favourite: favourite,
  );
}

/// The live app state. A fake radio seeds it for now; the BLE connection will
/// replace the seed with the handshake from the protocol package.
class AppModel extends ChangeNotifier {
  AppModel({
    required this.connection,
    required this.device,
    required List<ChatChannelView> channels,
    required List<ContactView> contacts,
    required Map<String, List<ChatMessageView>> threads,
    Map<String, int>? unread,
    this.demoMode = true,
  }) : _channels = List<ChatChannelView>.of(channels),
       _contacts = List<ContactView>.of(contacts),
       _threads = <String, List<ChatMessageView>>{
         for (final entry in threads.entries)
           entry.key: List<ChatMessageView>.of(entry.value),
       },
       _unread = <String, int>{...?unread};

  /// Demo radio and sample data, clearly labelled as such in the UI.
  factory AppModel.demo() {
    final now = DateTime.now();
    final channels = <ChatChannelView>[
      const ChatChannelView(id: 'public', name: 'Public', hash: 0x0B),
      const ChatChannelView(id: 'ops', name: 'Ops', hash: 0x4D, unread: 2),
    ];
    final contacts = <ContactView>[
      ContactView(
        id: 'mc-c',
        name: 'MC C',
        type: ContactType.chat,
        publicKeyHex:
            'a2700e82faa3b1c4d5e6f7a8b9c0d1e2f3a4b5c6d7e8f9a0b1c2d3e4f5a6b7c8',
        lastAdvert: now.subtract(const Duration(minutes: 12)),
        pathDirect: true,
      ),
      ContactView(
        id: 'anne',
        name: 'Anne',
        type: ContactType.chat,
        publicKeyHex:
            'b3700e82faa3b1c4d5e6f7a8b9c0d1e2f3a4b5c6d7e8f9a0b1c2d3e4f5a6b7c9',
        lastAdvert: now.subtract(const Duration(hours: 3)),
        pathDirect: true,
        favourite: true,
      ),
      ContactView(
        id: 'north-repeater',
        name: 'North repeater',
        type: ContactType.repeater,
        publicKeyHex:
            'c4700e82faa3b1c4d5e6f7a8b9c0d1e2f3a4b5c6d7e8f9a0b1c2d3e4f5a6b7ca',
        lastAdvert: now.subtract(const Duration(minutes: 40)),
        pathDirect: false,
        hops: 2,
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
        pathDirect: false,
        hops: 3,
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
        name: 'Heltec V3 (demo)',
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
    );
  }

  final List<ChatChannelView> _channels;
  final List<ContactView> _contacts;
  final Map<String, List<ChatMessageView>> _threads;
  final Map<String, int> _unread;

  RadioConnection connection;
  RadioDevice device;

  /// True while the seeded sample data is showing; cleared once a real radio
  /// fills the model through [applyRadio].
  bool demoMode;

  /// Set once a radio is connected; null in demo mode.
  RadioLink? radioLink;

  /// The thread currently on screen, so an incoming message into it is not
  /// counted as unread.
  String? activeThread;

  List<ChatChannelView> get channels =>
      List<ChatChannelView>.unmodifiable(_channels);
  List<ContactView> get contacts => List<ContactView>.unmodifiable(_contacts);

  List<ChatMessageView> messagesFor(String threadKey) =>
      List<ChatMessageView>.unmodifiable(
        _threads[threadKey] ?? const <ChatMessageView>[],
      );

  /// Channels and contacts are ordered in the chat list, each with its latest
  /// message.
  List<MapEntry<String, ChatMessageView?>> get chatList {
    final out = <MapEntry<String, ChatMessageView?>>[];
    for (final channel in _channels) {
      final list = _threads[channel.key];
      final hasMessages = list != null && list.isNotEmpty;
      // Empty channel slots are not conversations: only the Public channel
      // and channels that have actually carried a message appear.
      if (!hasMessages && channel.name.toLowerCase() != 'public') continue;
      out.add(
        MapEntry(channel.key, list == null || list.isEmpty ? null : list.last),
      );
    }
    for (final contact in _contacts) {
      final list = _threads[contact.key];
      final hasMessages = list != null && list.isNotEmpty;
      if (hasMessages || contact.type == ContactType.chat) {
        out.add(
          MapEntry(
            contact.key,
            list == null || list.isEmpty ? null : list.last,
          ),
        );
      }
    }
    return out;
  }

  int unreadFor(String threadKey) => _unread[threadKey] ?? 0;

  void markRead(String threadKey) {
    if (_unread.remove(threadKey) != null) notifyListeners();
  }

  ChatMessageView sendMessage(String threadKey, String text) {
    final message = ChatMessageView(
      id: 'local-${DateTime.now().microsecondsSinceEpoch}',
      text: text,
      isOutbound: true,
      time: DateTime.now(),
      status: threadKey.startsWith('channel:') ? null : MessageStatus.queued,
    );
    (_threads[threadKey] ??= <ChatMessageView>[]).add(message);
    notifyListeners();
    return message;
  }

  ChatChannelView? channelById(String id) {
    for (final channel in _channels) {
      if (channel.id == id) return channel;
    }
    return null;
  }

  ContactView? contactById(String id) {
    for (final contact in _contacts) {
      if (contact.id == id) return contact;
    }
    return null;
  }

  ChatMessageView? messageById(String id) {
    for (final list in _threads.values) {
      for (final message in list) {
        if (message.id == id) return message;
      }
    }
    return null;
  }

  String displayTitleFor(String threadKey) {
    if (threadKey.startsWith('channel:')) {
      return channelById(threadKey.substring('channel:'.length))?.name ??
          threadKey;
    }
    return contactById(threadKey.substring('contact:'.length))?.name ??
        threadKey;
  }

  bool isChannelThread(String threadKey) => threadKey.startsWith('channel:');

  void removeContact(String id) {
    _contacts.removeWhere((ContactView c) => c.id == id);
    notifyListeners();
  }

  void resetPath(String id) {
    final index = _contacts.indexWhere((ContactView c) => c.id == id);
    if (index == -1) return;
    _contacts[index] = _contacts[index].copyWith(pathDirect: false);
    notifyListeners();
  }

  void replaceContacts(List<ContactView> contacts) {
    _contacts
      ..clear()
      ..addAll(contacts);
    notifyListeners();
  }

  void ensureContact(ContactView contact) {
    if (contactById(contact.id) != null) return;
    _contacts.add(contact);
    notifyListeners();
  }

  void ensureChannel(ChatChannelView channel) {
    if (channelById(channel.id) != null) return;
    _channels.add(channel);
    notifyListeners();
  }

  void setConnection(RadioConnection value) {
    if (connection == value) return;
    connection = value;
    notifyListeners();
  }

  /// Replaces the visible state with what a live radio reported.
  void applyRadio({
    required RadioDevice device,
    required List<ChatChannelView> channels,
    required List<ContactView> contacts,
    required Map<String, List<ChatMessageView>> threads,
  }) {
    this.device = device;
    demoMode = false;
    _channels
      ..clear()
      ..addAll(channels);
    _contacts
      ..clear()
      ..addAll(contacts);
    _threads
      ..clear()
      ..addEntries(
        threads.entries.map(
          (MapEntry<String, List<ChatMessageView>> e) =>
              MapEntry<String, List<ChatMessageView>>(
                e.key,
                List<ChatMessageView>.of(e.value),
              ),
        ),
      );
    _unread.clear();
    notifyListeners();
  }

  void addMessage(
    String threadKey,
    ChatMessageView message, {
    bool unread = false,
  }) {
    (_threads[threadKey] ??= <ChatMessageView>[]).add(message);
    if (unread && activeThread != threadKey) {
      _unread[threadKey] = (_unread[threadKey] ?? 0) + 1;
    }
    notifyListeners();
  }

  void updateMessageStatus(String messageId, MessageStatus status) {
    var changed = false;
    for (final list in _threads.values) {
      for (var i = 0; i < list.length; i++) {
        if (list[i].id == messageId) {
          list[i] = list[i].copyWith(status: status);
          changed = true;
        }
      }
    }
    if (changed) notifyListeners();
  }

  /// Appends the message and hands it to the connected radio, if any.
  void sendThreadMessage(String threadKey, String text) {
    final message = sendMessage(threadKey, text);
    final link = radioLink;
    if (link != null) {
      unawaited(
        link.send(threadKey: threadKey, text: text, messageId: message.id),
      );
    }
  }
}
