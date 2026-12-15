import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'chat_message.dart';

enum RadioConnection { disconnected, connecting, connected }

/// The seam between the UI model and a live radio. The controller implements
/// it; while disconnected it is null, so the UI never talks to a transport.
abstract interface class RadioLink {
  Future<void> send({
    required String threadKey,
    required String text,
    required String messageId,
  });
}

enum ContactType { chat, repeater, roomServer, sensor, unknown }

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
    this.latE6 = 0,
    this.lonE6 = 0,
    this.multiAcks = 0,
    this.advertLocationPolicy = 0,
    this.telemetryMode = 0,
    this.manualAddContacts = false,
    this.repeat = false,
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

  /// Advertised position, millionths of a degree.
  final int latE6;
  final int lonE6;
  final int multiAcks;
  final int advertLocationPolicy;

  /// Packed: bits 0–1 base, 2–3 location, 4–5 environment (SELF_INFO).
  final int telemetryMode;
  final bool manualAddContacts;

  /// Client repeat as DEVICE_INFO reports it.
  final bool repeat;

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
    ContactType.unknown => 'Unknown',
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

/// The live app state. It starts empty and is filled from the SQLite store at
/// launch and from the handshake when a radio connects.
class AppModel extends ChangeNotifier {
  AppModel({
    this.connection = RadioConnection.disconnected,
    this.device,
    List<ChatChannelView> channels = const <ChatChannelView>[],
    List<ContactView> contacts = const <ContactView>[],
    Map<String, List<ChatMessageView>> threads =
        const <String, List<ChatMessageView>>{},
    Map<String, int>? unread,
  }) : _channels = List<ChatChannelView>.of(channels),
       _contacts = List<ContactView>.of(contacts),
       _threads = <String, List<ChatMessageView>>{
         for (final entry in threads.entries)
           entry.key: List<ChatMessageView>.of(entry.value),
       },
       _unread = <String, int>{...?unread};

  final List<ChatChannelView> _channels;
  final List<ContactView> _contacts;
  final Map<String, List<ChatMessageView>> _threads;
  final Map<String, int> _unread;

  RadioConnection connection;
  RadioDevice? device;

  /// Set once a radio is connected; null while disconnected.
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

  /// Inserts or replaces one channel slot.
  void putChannel(ChatChannelView channel) {
    final index = _channels.indexWhere(
      (ChatChannelView c) => c.id == channel.id,
    );
    if (index == -1) {
      _channels.add(channel);
    } else {
      _channels[index] = channel;
    }
    notifyListeners();
  }

  void removeChannel(String id) {
    final before = _channels.length;
    _channels.removeWhere((ChatChannelView c) => c.id == id);
    if (_channels.length != before) notifyListeners();
  }

  void setConnection(RadioConnection value) {
    if (connection == value) return;
    connection = value;
    notifyListeners();
  }

  /// Lets non-thread state (mostly login/auth) rebuild the UI.
  void touch() => notifyListeners();

  /// Replaces the visible state with what a live radio reported.
  void applyRadio({
    required RadioDevice device,
    required List<ChatChannelView> channels,
    required List<ContactView> contacts,
    required Map<String, List<ChatMessageView>> threads,
  }) {
    this.device = device;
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

  /// Replaces only the device summary (after a settings write).
  void updateDevice(RadioDevice device) {
    this.device = device;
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
