import 'dart:async';

import 'package:meshcore_protocol/meshcore_protocol.dart';

import '../app_model.dart';
import '../app_store.dart';
import '../chat_message.dart';

String hexOf(List<int> bytes) =>
    bytes.map((int b) => b.toRadixString(16).padLeft(2, '0')).join();

List<int> bytesFromHex(String hex) => <int>[
  for (var i = 0; i + 1 < hex.length; i += 2)
    int.parse(hex.substring(i, i + 2), radix: 16),
];

/// Turns a [MeshcoreTransport] into live app state: runs the handshake, drains
/// queued messages, sends what the UI asks for, and follows delivery pushes.
class RadioController implements RadioLink {
  RadioController(this.model, {this.store});

  final AppModel model;
  final AppStore? store;

  MeshcoreSession? _session;
  MeshcoreClient? _client;
  StreamSubscription<Frame>? _pushSubscription;
  final Map<int, String> _ackToMessage = <int, String>{};
  final Map<String, Timer> _timeouts = <String, Timer>{};
  int _rxCounter = 0;

  MeshcoreSession? get session => _session;
  MeshcoreClient? get client => _client;
  bool get isConnected => _session != null;

  /// Runs the full connect handshake over [transport] and fills the model.
  ///
  /// On any failure the session is closed, the model is left disconnected and
  /// the error is rethrown so the UI can say what went wrong.
  Future<void> attach(MeshcoreTransport transport) async {
    model.setConnection(RadioConnection.connecting);
    final session = MeshcoreSession(transport);
    final client = MeshcoreClient(session);
    try {
      final result = await client.handshake();
      final battery = await client.getBattery();
      await _applyHandshake(result, battery);
      _session = session;
      _client = client;
      model.radioLink = this;
      _pushSubscription = session.pushes.listen((Frame frame) {
        unawaited(_onPush(frame));
      });
      model.setConnection(RadioConnection.connected);
    } on Object {
      await session.close();
      model.setConnection(RadioConnection.disconnected);
      rethrow;
    }
  }

  Future<void> disconnect({bool notifyModel = true}) async {
    await _pushSubscription?.cancel();
    _pushSubscription = null;
    for (final timer in _timeouts.values) {
      timer.cancel();
    }
    _timeouts.clear();
    _ackToMessage.clear();
    final session = _session;
    _session = null;
    _client = null;
    model.radioLink = null;
    await session?.close();
    if (notifyModel) {
      model.setConnection(RadioConnection.disconnected);
    } else {
      model.connection = RadioConnection.disconnected;
    }
  }

  Future<void> _applyHandshake(
    HandshakeResult result,
    BatteryInfo battery,
  ) async {
    final device = result.device;
    final self = result.self;
    final channels = <ChatChannelView>[];
    for (final c in result.channels) {
      // Empty channel slots are returned by the firmware too; they are not
      // conversations, so only named channels enter the app model.
      if (c.name.isEmpty) continue;
      channels.add(
        ChatChannelView(
          id: '${c.index}',
          name: c.name.isEmpty ? 'Channel ${c.index + 1}' : c.name,
          hash: c.hash,
        ),
      );
    }
    final contacts = <ContactView>[];
    for (final c in result.contacts) {
      contacts.add(_contactView(c));
    }
    final threads = <String, List<ChatMessageView>>{};
    for (final message in result.messages) {
      _ingest(message, threads, contacts, channels);
    }
    final modelName = device.model ?? '';
    final version = device.version ?? '';
    final deviceView = RadioDevice(
      name: modelName.isEmpty ? 'MeshCore radio' : modelName,
      firmware: version.isEmpty ? 'code ${device.firmwareVersion}' : version,
      nodeName: self.nodeName,
      publicKeyHex: self.publicKeyHex,
      channelSlots: device.maxChannels ?? channels.length,
      contactCap: device.maxContacts ?? contacts.length,
      freqKhz: self.freqKhz,
      bwHz: self.bandwidthHz,
      sf: self.spreadingFactor,
      cr: self.codingRate,
      txPowerDbm: self.txPowerDbm,
      batteryMv: battery.millivolts,
      storageUsedKb: battery.usedStorageKb,
      storageTotalKb: battery.totalStorageKb,
      pathHashMode: device.pathHashMode ?? 0,
    );

    final store = this.store;
    if (store == null) {
      model.applyRadio(
        device: deviceView,
        channels: channels,
        contacts: contacts,
        threads: threads,
      );
      return;
    }

    // The radio forgets a drained message the moment we take it; persist
    // first, then show the stored history (including anything from before
    // this connection).
    await store.saveDevice(deviceView);
    await store.replaceContacts(contacts);
    await store.replaceChannels(channels);
    for (final entry in threads.entries) {
      for (final message in entry.value) {
        await store.insertMessage(entry.key, message);
      }
    }
    model.applyRadio(
      device: deviceView,
      channels: await store.loadChannels(),
      contacts: await store.loadContacts(),
      threads: await store.loadThreads(),
    );
  }

  /// Loads the saved state into the model at app start. Returns false when
  /// nothing has been saved yet (the model stays empty).
  Future<bool> restore() async {
    final store = this.store;
    if (store == null) return false;
    final device = await store.loadDevice();
    if (device == null) return false;
    model.applyRadio(
      device: device,
      channels: await store.loadChannels(),
      contacts: await store.loadContacts(),
      threads: await store.loadThreads(),
    );
    model.setConnection(RadioConnection.disconnected);
    return true;
  }

  ContactView _contactView(Contact c) {
    final hex = hexOf(c.pubkey);
    final id = hex.substring(0, 12);
    return ContactView(
      id: id,
      name: c.name.isEmpty ? id : c.name,
      type: _contactType(c.type),
      publicKeyHex: hex,
      lastAdvert: c.lastAdvertTimestamp == 0
          ? null
          : DateTime.fromMillisecondsSinceEpoch(c.lastAdvertTimestamp * 1000),
      pathDirect: !c.pathUnknown,
      latE6: c.latE6 == 0 && c.lonE6 == 0 ? null : c.latE6,
      lonE6: c.latE6 == 0 && c.lonE6 == 0 ? null : c.lonE6,
      favourite: c.favourite,
    );
  }

  ContactType _contactType(int type) => switch (type) {
    1 => ContactType.chat,
    2 => ContactType.repeater,
    3 => ContactType.roomServer,
    4 => ContactType.sensor,
    _ => ContactType.chat,
  };

  /// Adds [message] to a scratch thread map during the handshake.
  void _ingest(
    ReceivedMessage message,
    Map<String, List<ChatMessageView>> threads,
    List<ContactView> contacts,
    List<ChatChannelView> channels,
  ) {
    switch (message) {
      case ContactMessage m:
        final hex = hexOf(m.pubkeyPrefix);
        var contact = _findContact(contacts, hex);
        if (contact == null) {
          contact = ContactView(
            id: hex,
            name: 'Unknown $hex',
            type: ContactType.chat,
            publicKeyHex: hex,
          );
          contacts.add(contact);
        }
        final key = 'contact:${contact.id}';
        (threads[key] ??= <ChatMessageView>[]).add(
          ChatMessageView(
            id: 'rx-${_rxCounter++}',
            text: m.text,
            isOutbound: false,
            time: _timeOf(m.timestamp),
          ),
        );
      case ChannelMessage m:
        final id = '${m.channelIndex}';
        var channel = _findChannel(channels, id);
        if (channel == null) {
          channel = ChatChannelView(
            id: id,
            name: 'Channel ${m.channelIndex + 1}',
            hash: 0,
          );
          channels.add(channel);
        }
        final parts = _splitSender(m.text);
        final key = 'channel:${channel.id}';
        (threads[key] ??= <ChatMessageView>[]).add(
          ChatMessageView(
            id: 'rx-${_rxCounter++}',
            text: parts.$2,
            isOutbound: false,
            senderName: parts.$1,
            time: _timeOf(m.timestamp),
          ),
        );
      case ChannelDataMessage m:
        final id = '${m.channelIndex}';
        var channel = _findChannel(channels, id);
        if (channel == null) {
          channel = ChatChannelView(
            id: id,
            name: 'Channel ${m.channelIndex + 1}',
            hash: 0,
          );
          channels.add(channel);
        }
        final hex = hexOf(m.data);
        final preview = hex.length <= 32 ? hex : '${hex.substring(0, 32)}…';
        final key = 'channel:${channel.id}';
        (threads[key] ??= <ChatMessageView>[]).add(
          ChatMessageView(
            id: 'rx-${_rxCounter++}',
            text: '[data 0x${m.dataType.toRadixString(16)}] $preview',
            isOutbound: false,
            time: DateTime.now(),
          ),
        );
    }
  }

  ContactView? _findContact(List<ContactView> contacts, String prefix) {
    for (final contact in contacts) {
      if (contact.id == prefix) return contact;
    }
    return null;
  }

  ChatChannelView? _findChannel(List<ChatChannelView> channels, String id) {
    for (final channel in channels) {
      if (channel.id == id) return channel;
    }
    return null;
  }

  DateTime _timeOf(int unixSeconds) => unixSeconds == 0
      ? DateTime.now()
      : DateTime.fromMillisecondsSinceEpoch(unixSeconds * 1000);

  /// A channel message arrives as `"<name>: <body>"`; the name is claimed, not
  /// authenticated (no sender field on the wire).
  (String?, String) _splitSender(String text) {
    final index = text.indexOf(': ');
    if (index > 0 && index <= 32) {
      return (text.substring(0, index), text.substring(index + 2));
    }
    return (null, text);
  }

  Future<void> _onPush(Frame frame) async {
    final client = _client;
    if (client == null) return;
    switch (frame.type) {
      case PushCode.messagesWaiting:
        try {
          final messages = await client.drainMessages();
          for (final message in messages) {
            final (threadKey, view) = _toThreadMessage(message);
            model.addMessage(threadKey, view, unread: true);
            await store?.insertMessage(threadKey, view);
          }
        } on Object {
          // A failed drain leaves the queue on the radio for the next
          // reconnect; nothing is lost and nothing is invented.
        }
      case PushCode.sendConfirmed:
        final confirmed = parseSendConfirmed(frame);
        final messageId = _ackToMessage.remove(confirmed.ack);
        if (messageId != null) {
          _timeouts.remove(messageId)?.cancel();
          model.updateMessageStatus(messageId, MessageStatus.acknowledged);
          await store?.updateMessageStatus(
            messageId,
            MessageStatus.acknowledged,
          );
        }
      case PushCode.advert:
      case PushCode.newAdvert:
      case PushCode.pathUpdated:
      case PushCode.contactDeleted:
        try {
          final contacts = await client.getContacts();
          final views = contacts.map(_contactView).toList();
          model.replaceContacts(views);
          await store?.replaceContacts(views);
        } on Object {
          // Keep the old contact list rather than blanking it on a hiccup.
        }
      default:
        break;
    }
  }

  (String, ChatMessageView) _toThreadMessage(ReceivedMessage message) {
    switch (message) {
      case ContactMessage m:
        final hex = hexOf(m.pubkeyPrefix);
        model.ensureContact(
          ContactView(
            id: hex,
            name: 'Unknown $hex',
            type: ContactType.chat,
            publicKeyHex: hex,
          ),
        );
        return (
          'contact:$hex',
          ChatMessageView(
            id: 'rx-${_rxCounter++}',
            text: m.text,
            isOutbound: false,
            time: _timeOf(m.timestamp),
          ),
        );
      case ChannelMessage m:
        final id = '${m.channelIndex}';
        model.ensureChannel(
          ChatChannelView(
            id: id,
            name: 'Channel ${m.channelIndex + 1}',
            hash: 0,
          ),
        );
        final parts = _splitSender(m.text);
        return (
          'channel:$id',
          ChatMessageView(
            id: 'rx-${_rxCounter++}',
            text: parts.$2,
            isOutbound: false,
            senderName: parts.$1,
            time: _timeOf(m.timestamp),
          ),
        );
      case ChannelDataMessage m:
        final id = '${m.channelIndex}';
        model.ensureChannel(
          ChatChannelView(
            id: id,
            name: 'Channel ${m.channelIndex + 1}',
            hash: 0,
          ),
        );
        final hex = hexOf(m.data);
        final preview = hex.length <= 32 ? hex : '${hex.substring(0, 32)}…';
        return (
          'channel:$id',
          ChatMessageView(
            id: 'rx-${_rxCounter++}',
            text: '[data 0x${m.dataType.toRadixString(16)}] $preview',
            isOutbound: false,
            time: DateTime.now(),
          ),
        );
    }
  }

  @override
  Future<void> send({
    required String threadKey,
    required String text,
    required String messageId,
  }) async {
    final client = _client;
    if (client == null) return;
    final timestamp = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final outgoing = model.messageById(messageId);
    if (outgoing != null) {
      await store?.insertMessage(threadKey, outgoing);
    }
    try {
      if (threadKey.startsWith('channel:')) {
        final id = threadKey.substring('channel:'.length);
        final index = int.tryParse(id);
        if (index == null) throw StateError('Unknown channel $id');
        await client.sendChannelText(
          channelIndex: index,
          text: text,
          timestamp: timestamp,
        );
      } else {
        final id = threadKey.substring('contact:'.length);
        final contact = model.contactById(id);
        if (contact == null) throw StateError('Unknown contact $id');
        final prefix = bytesFromHex(contact.publicKeyHex.substring(0, 12));
        final sent = await client.sendText(
          pubkeyPrefix: prefix,
          text: text,
          timestamp: timestamp,
        );
        _ackToMessage[sent.expectedAck] = messageId;
        model.updateMessageStatus(messageId, MessageStatus.sent);
        await store?.setAckTag(messageId, sent.expectedAck);
        await store?.updateMessageStatus(messageId, MessageStatus.sent);
        _timeouts.remove(messageId)?.cancel();
        // The radio suggested this timeout in its SENT response; the app does
        // not invent one.
        _timeouts[messageId] = Timer(
          Duration(milliseconds: sent.estimatedTimeoutMs),
          () {
            if (_ackToMessage[sent.expectedAck] == messageId) {
              _ackToMessage.remove(sent.expectedAck);
              model.updateMessageStatus(messageId, MessageStatus.failed);
              unawaited(
                store?.updateMessageStatus(messageId, MessageStatus.failed),
              );
            }
          },
        );
      }
    } on Object {
      model.updateMessageStatus(messageId, MessageStatus.failed);
      await store?.updateMessageStatus(messageId, MessageStatus.failed);
    }
  }
}
