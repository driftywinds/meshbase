import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'app_font.dart';
import 'channel_notifications.dart';
import 'chat_message.dart';
import 'chat_text_size.dart';
import 'delivery_status_display.dart';
import 'heard_node.dart';
import 'onboarding.dart';
import 'strings.dart';
import 'theme_preference.dart';
import 'toolbar_config.dart';

enum RadioConnection { disconnected, connecting, connected }

/// The seam between the UI model and a live radio. The controller implements
/// it; while disconnected it is null, so the UI never talks to a transport.
abstract interface class RadioLink {
  Future<void> send({
    required String threadKey,
    required String text,
    required String messageId,
    int attempt = 0,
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
    this.maxTxPowerDbm = 0,
    this.firmwareVersion = 0,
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

  /// The board's maximum TX power from `SELF_INFO` byte 3; 0 when unknown.
  final int maxTxPowerDbm;

  /// Firmware protocol code from DEVICE_INFO; 0 means unknown (older data).
  final int firmwareVersion;

  /// Whether this firmware has the command introduced in [minVersion].
  /// Unknown versions allow the row so older saved records stay usable.
  bool supports(int minVersion) =>
      firmwareVersion == 0 || firmwareVersion >= minVersion;

  String get publicKeyPrefix =>
      publicKeyHex.length <= 12 ? publicKeyHex : publicKeyHex.substring(0, 12);

  String get frequencyLabel =>
      strings.appModelMHz((freqKhz / 1000).toStringAsFixed(3));
  String get bandwidthLabel =>
      strings.appModelKHz((bwHz / 1000).toStringAsFixed(1));

  /// The radio reports the LoRa coding rate as its denominator: the firmware
  /// accepts 5..8 (`MyMesh.cpp` CMD_SET_RADIO_PARAMS, v1.19.0) and hands it to
  /// RadioLib, whose `setCodingRate` documents `cr` as the "LoRa coding rate
  /// denominator" (`src/modules/SX126x/SX126x.h`). So 5 reads 4/5.
  String get codingRateLabel => '4/$cr';
  String get storageLabel => strings.appModelKB(storageUsedKb, storageTotalKb);
  String get batteryLabel => formatVolts(batteryMv);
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

/// A contact as the firmware reports it, plus the labels the UI derives.
///
/// Flags follow `src/helpers/ContactInfo.h:29-33` in
/// `meshcore-dev/MeshCore` at `companion-v1.19.0`: bit 0 favourite, bit 1
/// telemetry base, bit 2 telemetry location, bit 3 telemetry environment,
/// bit 4 remote CLI.
@immutable
class ContactView {
  const ContactView({
    required this.id,
    required this.name,
    required this.type,
    required this.publicKeyHex,
    this.lastAdvert,
    this.flags = 0,
    this.outPathLen = 0xFF,
    this.outPathHex = '',
    this.lastmod = 0,
    this.latE6,
    this.lonE6,
    this.localName = '',
    this.advertName = '',
  });

  final String id;
  final String name;
  final ContactType type;
  final String publicKeyHex;
  final DateTime? lastAdvert;

  /// The raw contact flags byte.
  final int flags;

  /// Encoded out-path length: low six bits the hop count, high two bits the
  /// hash size minus one; `0xFF` means unknown, so sends flood
  /// (`src/MeshCore.h:22`; `src/Packet.cpp:13-29`).
  final int outPathLen;

  /// The stored out-path bytes, lowercase hex.
  final String outPathHex;

  /// The radio's clock at last modification; drives incremental contact sync.
  final int lastmod;
  final int? latE6;
  final int? lonE6;

  /// App-only display label. The node's own [name] stays authoritative and is
  /// updated from every advert.
  final String localName;

  /// The node name last observed in an advert (or the initial contact-table
  /// name). It is app-only metadata used to recognise the unauthenticated
  /// claimed sender in channel messages; [name] is what the radio's contact
  /// table holds and may have been edited.
  final String advertName;

  /// The name a channel message would claim for this node.
  String get claimedNodeName => advertName.trim().isEmpty ? name : advertName;

  String get displayName {
    final local = localName.trim();
    return local.isEmpty ? name : local;
  }

  String get key => 'contact:$id';
  String get publicKeyPrefix =>
      publicKeyHex.length <= 12 ? publicKeyHex : publicKeyHex.substring(0, 12);

  bool get favourite => flags & 0x01 != 0;
  bool get telemetryBaseAllowed => flags & 0x02 != 0;
  bool get telemetryLocationAllowed => flags & 0x04 != 0;
  bool get telemetryEnvironmentAllowed => flags & 0x08 != 0;
  bool get remoteCliAllowed => flags & 0x10 != 0;

  /// `0xFF` means the path is unknown, so direct sends flood.
  bool get pathUnknown => outPathLen == 0xFF;
  bool get pathDirect => !pathUnknown;
  int get hopCount => pathUnknown ? 0 : outPathLen & 0x3F;

  /// 1, 2 or 3 bytes per hop hash (`(outPathLen >> 6) + 1`).
  int get pathHashSize => pathUnknown ? 1 : (outPathLen >> 6) + 1;

  String get typeLabel => switch (type) {
    ContactType.chat => strings.mapChatLabel,
    ContactType.repeater => strings.mapRepeaterLabel,
    ContactType.roomServer => strings.mapRoomServerLabel,
    ContactType.sensor => strings.mapSensorLabel,
    ContactType.unknown => strings.mapUnknownLabel,
  };

  String get pathLabel {
    if (pathUnknown) return strings.pathUnknown;
    if (hopCount == 0) return strings.appModelPathDirect;
    return strings.appModelPathDirect2(hopCount);
  }

  /// Compact route label for the contacts list: sends flood when the encoded
  /// path is unknown, otherwise the low six bits are the hop count.
  String get routeLabel {
    if (pathUnknown) return strings.appModelFlood;
    if (hopCount == 0) return strings.heardRouteDirect;
    return strings.appModelDirect(hopCount);
  }

  ContactView copyWith({
    String? name,
    String? advertName,
    int? flags,
    int? outPathLen,
    String? outPathHex,
    bool? favourite,
    bool? telemetryBaseAllowed,
    bool? telemetryLocationAllowed,
    bool? telemetryEnvironmentAllowed,
    bool? remoteCliAllowed,
    String? localName,
  }) {
    var nextFlags = flags ?? this.flags;
    void setBit(int mask, bool? value) {
      if (value == null) return;
      nextFlags = value ? (nextFlags | mask) : (nextFlags & ~mask);
    }

    setBit(0x01, favourite);
    setBit(0x02, telemetryBaseAllowed);
    setBit(0x04, telemetryLocationAllowed);
    setBit(0x08, telemetryEnvironmentAllowed);
    setBit(0x10, remoteCliAllowed);
    return ContactView(
      id: id,
      name: name ?? this.name,
      type: type,
      publicKeyHex: publicKeyHex,
      lastAdvert: lastAdvert,
      flags: nextFlags,
      outPathLen: outPathLen ?? this.outPathLen,
      outPathHex: outPathHex ?? this.outPathHex,
      lastmod: lastmod,
      latE6: latE6,
      lonE6: lonE6,
      localName: localName ?? this.localName,
      advertName: advertName ?? this.advertName,
    );
  }
}

/// The live app state. It starts empty and is filled from the SQLite store at
/// launch and from the handshake when a radio connects.
class AppModel extends ChangeNotifier {
  AppModel({
    AppFont? fonts,
    this.connection = RadioConnection.disconnected,
    this.device,
    List<ChatChannelView> channels = const <ChatChannelView>[],
    List<ContactView> contacts = const <ContactView>[],
    Map<String, List<ChatMessageView>> threads =
        const <String, List<ChatMessageView>>{},
    Map<String, int>? unread,
    Map<String, String>? unreadBoundaries,
    List<HeardNode> heardNodes = const <HeardNode>[],
  }) : fonts = fonts ?? AppFont(),
       _channels = List<ChatChannelView>.of(channels),
       _contacts = List<ContactView>.of(contacts),
       _threads = <String, List<ChatMessageView>>{
         for (final entry in threads.entries)
           entry.key: List<ChatMessageView>.of(entry.value),
       },
       _unread = <String, int>{...?unread},
       _unreadBoundaries = <String, String>{...?unreadBoundaries},
       _heard = List<HeardNode>.of(heardNodes);

  final List<ChatChannelView> _channels;
  final List<ContactView> _contacts;
  final Map<String, List<ChatMessageView>> _threads;
  final Map<String, int> _unread;
  final Map<String, String> _unreadBoundaries;
  final Set<String> _muted = <String>{};
  final Set<String> _mentionsOnly = <String>{};
  final List<HeardNode> _heard;

  RadioConnection connection;
  RadioDevice? device;
  int? reconnectSeconds;

  /// Set once a radio is connected; null while disconnected.
  RadioLink? radioLink;

  /// Changes on every attach, disconnect and dropped link. Screens use it to
  /// drop answers and readings that belong to an earlier radio link.
  int linkGeneration = 0;

  void setLinkGeneration(int value) {
    if (linkGeneration == value) return;
    linkGeneration = value;
    notifyListeners();
  }

  /// The thread currently on screen, so an incoming message into it is not
  /// counted as unread.
  String? activeThread;

  /// Whether the app is resumed in the foreground. Notifications and unread
  /// accounting for the open thread only pause while this is true.
  bool appActive = true;

  final AppFont fonts;
  String? _appFont;
  String? get appFont => _appFont;

  void setAppFont(String? family) {
    if (_appFont == family) return;
    _appFont = family;
    notifyListeners();
  }

  /// App-only chat bubble text size. Loaded from the store by the controller;
  /// defaults to the theme's current message body size.
  ChatTextSize _chatTextSize = ChatTextSize.defaultSize;
  ChatTextSize get chatTextSize => _chatTextSize;

  void setChatTextSize(ChatTextSize size) {
    if (_chatTextSize == size) return;
    _chatTextSize = size;
    notifyListeners();
  }

  /// How chat bubbles show delivery state. Loaded from the store by the
  /// controller; defaults to Compact, the existing icon-only display.
  DeliveryStatusDisplay _deliveryStatusDisplay = DeliveryStatusDisplay.compact;
  DeliveryStatusDisplay get deliveryStatusDisplay => _deliveryStatusDisplay;

  void setDeliveryStatusDisplay(DeliveryStatusDisplay display) {
    if (_deliveryStatusDisplay == display) return;
    _deliveryStatusDisplay = display;
    notifyListeners();
  }

  /// App-wide theme mode (ADR-0007). Loaded from the store by the controller;
  /// Dark is the default and matches the original appearance.
  AppThemeMode _themeMode = AppThemeMode.dark;
  AppThemeMode get themeMode => _themeMode;

  void setThemeMode(AppThemeMode mode) {
    if (_themeMode == mode) return;
    _themeMode = mode;
    notifyListeners();
  }

  /// Curated accent/highlight choice (ADR-0007). Green is the default.
  MeshbaseAccent _accent = MeshbaseAccent.green;
  bool _systemAccent = false;
  bool get systemAccent => _systemAccent;
  void setSystemAccent(bool value) {
    if (_systemAccent == value) return;
    _systemAccent = value;
    notifyListeners();
  }

  int? _accentSeed;
  int? get accentSeed => _accentSeed;
  void setAccentSeed(int? value) {
    if (value == _accentSeed) return;
    _accentSeed = value;
    notifyListeners();
  }

  MeshbaseAccent get accent => _accent;

  void setAccent(MeshbaseAccent accent) {
    if (_accent == accent) return;
    _accent = accent;
    notifyListeners();
  }

  /// Guided first-run progress. Loaded from the store by the controller; it
  /// is deliberately not derived from [device] (issue #138 / research #134).
  OnboardingState _onboarding = const OnboardingState();
  OnboardingState get onboarding => _onboarding;

  void setOnboarding(OnboardingState state) {
    if (_onboarding == state) return;
    _onboarding = state;
    notifyListeners();
  }

  /// Main-tab toolbar selection/order. Loaded from the store by the
  /// controller; defaults to Bluetooth + Signal Info with LoRa scan off.
  ToolbarConfig _toolbarConfig = ToolbarConfig.defaults;
  ToolbarConfig get toolbarConfig => _toolbarConfig;

  void setToolbarConfig(ToolbarConfig config) {
    if (_toolbarConfig == config) return;
    _toolbarConfig = config;
    notifyListeners();
  }

  void setAppActive(bool active) {
    if (appActive == active) return;
    appActive = active;
    notifyListeners();
  }

  /// Persists a thread's read mark; wired to the store by the controller.
  Future<void> Function(String threadKey)? onThreadRead;
  Future<void> Function(String threadKey, ChatMessageView message)?
  onRetryQueued;
  final Set<String> _pendingRetries = {};

  List<ChatChannelView> get channels =>
      List<ChatChannelView>.unmodifiable(_channels);
  List<ContactView> get contacts => List<ContactView>.unmodifiable(_contacts);

  /// Local advert counts need neither sorting nor matching the contact book.
  ({int nodes, int repeaters}) advertActivity(DateTime now) {
    final end = now.millisecondsSinceEpoch ~/ 1000;
    final start = end - const Duration(days: 1).inSeconds;
    var nodes = 0, repeaters = 0;
    for (final node in _heard) {
      if (!node.appObserved ||
          node.lastObservedAt <= start ||
          node.lastObservedAt > end)
        continue;
      nodes++;
      if (node.type == ContactType.repeater) repeaters++;
    }
    return (nodes: nodes, repeaters: repeaters);
  }

  /// The heard-device history for the current radio, newest last-heard first.
  ///
  /// `saved` is derived live from the radio contact table rather than trusted
  /// from a stale row: removing or overwriting a contact makes its heard row
  /// unsaved but never deletes it.
  List<HeardNode> get heardNodes {
    final savedKeys = <String>{
      for (final contact in _contacts)
        if (contact.publicKeyHex.length == 64)
          contact.publicKeyHex.toLowerCase(),
    };
    final rows = <HeardNode>[
      for (final node in _heard)
        node.saved == savedKeys.contains(node.publicKeyHex)
            ? node
            : node.copyWith(saved: savedKeys.contains(node.publicKeyHex)),
    ];
    rows.sort(compareHeardNodes);
    return List<HeardNode>.unmodifiable(rows);
  }

  HeardNode? heardNodeFor(String publicKeyHex) {
    final key = publicKeyHex.toLowerCase();
    for (final node in heardNodes) {
      if (node.publicKeyHex == key) return node;
    }
    return null;
  }

  /// Inserts or replaces one heard row (matched by radio + full public key).
  void putHeardNode(HeardNode node) {
    final index = _heard.indexWhere(
      (HeardNode h) =>
          h.radioId == node.radioId && h.publicKeyHex == node.publicKeyHex,
    );
    if (index == -1) {
      _heard.add(node);
    } else {
      _heard[index] = node;
    }
    notifyListeners();
  }

  void replaceHeardNodes(Iterable<HeardNode> nodes) {
    _heard
      ..clear()
      ..addAll(nodes);
    notifyListeners();
  }

  /// Drops the heard history from the visible model. The store side is
  /// cleared by the radio controller; contacts and messages are untouched.
  void clearHeardNodes() {
    if (_heard.isEmpty) return;
    _heard.clear();
    notifyListeners();
  }

  List<ChatMessageView> messagesFor(String threadKey) =>
      List<ChatMessageView>.unmodifiable(
        _threads[threadKey] ?? const <ChatMessageView>[],
      );

  /// The SNR reported by the radio on the newest received message in
  /// [threadKey], or null when unavailable.
  ///
  /// Only direct `contact:<id>` threads qualify: channel and CLI rows never
  /// supply a per-contact SNR. Outbound sends are skipped. When the newest
  /// received message has no stored SNR (legacy frame or not reported), this
  /// returns null instead of substituting an older message's value.
  double? latestReceivedSnrFor(String threadKey) {
    if (!threadKey.startsWith('contact:')) return null;
    final list = _threads[threadKey];
    if (list == null) return null;
    for (var i = list.length - 1; i >= 0; i--) {
      final message = list[i];
      if (message.isOutbound) continue;
      final snr = message.snr;
      return snr != null && snr.isFinite ? snr : null;
    }
    return null;
  }

  /// Channels and contacts are ordered in the chat list, each with its latest
  /// message.
  List<MapEntry<String, ChatMessageView?>> get chatList {
    final channelEntries = <MapEntry<String, ChatMessageView?>>[];
    for (final channel in _channels) {
      final list = _threads[channel.key];
      final hasMessages = list != null && list.isNotEmpty;
      // Empty channel slots are not conversations: only the Public channel
      // and channels that have actually carried a message appear.
      if (!hasMessages && channel.name.toLowerCase() != 'public') continue;
      channelEntries.add(
        MapEntry(channel.key, list == null || list.isEmpty ? null : list.last),
      );
    }
    // Public is pinned first; the remaining channels follow their latest
    // message by the same rule as direct conversations.
    final pinned = <MapEntry<String, ChatMessageView?>>[];
    final otherChannels = <MapEntry<String, ChatMessageView?>>[];
    for (final entry in channelEntries) {
      if (displayTitleFor(entry.key).toLowerCase() == 'public') {
        pinned.add(entry);
      } else {
        otherChannels.add(entry);
      }
    }
    _sortLatest(otherChannels);
    channelEntries
      ..clear()
      ..addAll(pinned)
      ..addAll(otherChannels);
    final directEntries = <MapEntry<String, ChatMessageView?>>[];
    for (final contact in _contacts) {
      final list = _threads[contact.key];
      final hasMessages = list != null && list.isNotEmpty;
      if (hasMessages || contact.type == ContactType.chat) {
        directEntries.add(
          MapEntry(
            contact.key,
            list == null || list.isEmpty ? null : list.last,
          ),
        );
      }
    }
    // A message from a node that is not in the radio's contact table still
    // belongs to a conversation. Keep its thread visible as an unknown node
    // instead of hiding it until the contact table happens to include it.
    final listed = directEntries
        .map((MapEntry<String, ChatMessageView?> e) => e.key)
        .toSet();
    for (final key in _threads.keys) {
      if (listed.contains(key)) continue;
      if (!key.startsWith('contact:') && !key.startsWith('cli:')) continue;
      final list = _threads[key];
      if (list == null || list.isEmpty) continue;
      directEntries.add(MapEntry(key, list.last));
    }
    _sortLatest(directEntries);
    return <MapEntry<String, ChatMessageView?>>[
      ...channelEntries,
      ...directEntries,
    ];
  }

  /// The instant a conversation's latest activity is ordered by.
  ///
  /// An inbound message's sender-supplied timestamp is unauthenticated and may
  /// be wrong or deliberately in the future, so this phone's receipt time is
  /// used instead; only a row that was never stored falls back to its display
  /// time. This phone's own outbound sends keep their send time.
  static DateTime _activityTime(ChatMessageView? message) {
    if (message == null) return DateTime.fromMillisecondsSinceEpoch(0);
    if (message.isOutbound) return message.time;
    return message.receivedAt ?? message.time;
  }

  /// Sorts [entries] newest activity first. A stable insertion sort, so the
  /// order of two conversations with the same activity time is preserved.
  static void _sortLatest(List<MapEntry<String, ChatMessageView?>> entries) {
    // Insertion sort, newest first. `entries[0..i)` stays ordered; element i
    // is moved left over every older entry until the entry before it is
    // newer or the start of the list is reached.
    for (var i = 1; i < entries.length; i++) {
      final entry = entries[i];
      final entryTime = _activityTime(entry.value);
      var j = i - 1;
      while (j >= 0 && _activityTime(entries[j].value).isBefore(entryTime)) {
        entries[j + 1] = entries[j];
        j--;
      }
      entries[j + 1] = entry;
    }
  }

  int unreadFor(String threadKey) => _unread[threadKey] ?? 0;

  /// Client id of the earliest unread inbound message for [threadKey], chosen
  /// by the store's row-id read mark rather than by timestamp display order.
  String? unreadFirstMessageIdFor(String threadKey) =>
      _unreadBoundaries[threadKey];

  bool isMuted(String threadKey) => _muted.contains(threadKey);

  Set<String> get mutedThreads => Set<String>.unmodifiable(_muted);

  /// The per-channel notification preference: Muted reuses the existing mute
  /// set, Mentions only is a separate local set, and an unset thread is All.
  ChannelNotificationMode notificationModeFor(String threadKey) {
    if (_muted.contains(threadKey)) return ChannelNotificationMode.muted;
    if (_mentionsOnly.contains(threadKey)) {
      return ChannelNotificationMode.mentionsOnly;
    }
    return ChannelNotificationMode.all;
  }

  /// Channel threads that opted in to notifications only for local mention
  /// text. Muted channels are not listed here.
  Set<String> get mentionsOnlyThreads =>
      Set<String>.unmodifiable(_mentionsOnly);

  void setMuted(String threadKey, bool muted) {
    final changedMuted = muted
        ? _muted.add(threadKey)
        : _muted.remove(threadKey);
    // Both directions settle the mode: muting drops a Mentions only entry and
    // unmuting always means All, never a stale Mentions only flag left by an
    // interrupted older save.
    final changedMention = _mentionsOnly.remove(threadKey);
    if (changedMuted || changedMention) notifyListeners();
  }

  void replaceMuted(Iterable<String> keys) {
    _muted
      ..clear()
      ..addAll(keys);
    // Muted wins when legacy or interrupted data contains both sets.
    _mentionsOnly.removeAll(_muted);
    notifyListeners();
  }

  void setNotificationMode(String threadKey, ChannelNotificationMode mode) {
    var changed = false;
    switch (mode) {
      case ChannelNotificationMode.all:
        changed = _muted.remove(threadKey) || changed;
        changed = _mentionsOnly.remove(threadKey) || changed;
      case ChannelNotificationMode.mentionsOnly:
        changed = _muted.remove(threadKey) || changed;
        changed = _mentionsOnly.add(threadKey) || changed;
      case ChannelNotificationMode.muted:
        changed = _muted.add(threadKey) || changed;
        changed = _mentionsOnly.remove(threadKey) || changed;
    }
    if (changed) notifyListeners();
  }

  void replaceMentionsOnly(Iterable<String> keys) {
    _mentionsOnly
      ..clear()
      ..addAll(keys.where((String key) => !_muted.contains(key)));
    notifyListeners();
  }

  /// Outbound messages composed offline that have not been sent yet.
  int get queuedCount {
    var count = 0;
    for (final list in _threads.values) {
      for (final message in list) {
        if (message.isOutbound && message.status == MessageStatus.queued) {
          count++;
        }
      }
    }
    return count;
  }

  void markRead(String threadKey) {
    final count = _unread.remove(threadKey);
    final boundary = _unreadBoundaries.remove(threadKey);
    if (count != null || boundary != null) notifyListeners();
    final persist = onThreadRead;
    if (persist != null) unawaited(persist(threadKey));
  }

  ChatMessageView sendMessage(String threadKey, String text) {
    final message = composeMessage(threadKey, text);
    publishMessage(threadKey, message);
    return message;
  }

  // Multiple submissions can share a clock tick, even across awaits.
  int _outgoingSequence = 0;

  ChatMessageView composeMessage(
    String threadKey,
    String text, {
    String? clientId,
  }) => ChatMessageView(
    id:
        clientId ??
        'local-${DateTime.now().microsecondsSinceEpoch}-${_outgoingSequence++}',
    text: text,
    isOutbound: true,
    time: DateTime.now(),
    status: MessageStatus.queued,
    txtType: threadKey.startsWith('cli:') ? 3 : 0,
  );
  void publishMessage(String threadKey, ChatMessageView message) {
    publishParts(threadKey, [message]);
  }

  void publishParts(String threadKey, Iterable<ChatMessageView> messages) {
    (_threads[threadKey] ??= <ChatMessageView>[]).addAll(messages);
    notifyListeners();
  }

  /// The separate transcript thread for remote CLI commands and replies to
  /// [contactId]. Kept apart from the plain chat thread because the firmware
  /// tags CLI frames with their own text types (`TXT_TYPE_CLI_DATA` = 1,
  /// `TXT_TYPE_CLI_COMMAND` = 3).
  String cliThreadKey(String contactId) => 'cli:$contactId';

  /// Removes every message of one thread from the visible model. The store
  /// side is cleared by the radio controller.
  void clearThread(String threadKey, {Set<String>? removed}) {
    final list = _threads[threadKey];
    if (removed != null && list != null) {
      list.removeWhere((message) => removed.contains(message.id));
      if (list.isNotEmpty) {
        // New arrivals during the store transaction survive the clear.
        final incoming = list.where((message) => !message.isOutbound).toList();
        final count = unreadFor(threadKey).clamp(0, incoming.length);
        if (count > 0) {
          _unread[threadKey] = count;
          _unreadBoundaries[threadKey] = incoming[incoming.length - count].id;
        } else {
          _unread.remove(threadKey);
          _unreadBoundaries.remove(threadKey);
        }
        notifyListeners();
        return;
      }
    }
    _threads.remove(threadKey);
    _unread.remove(threadKey);
    _unreadBoundaries.remove(threadKey);
    notifyListeners();
  }

  /// Drops every local message and unread mark while keeping contacts,
  /// channels and app preferences intact.
  void clearAllHistory() {
    _threads.clear();
    _unread.clear();
    _unreadBoundaries.clear();
    notifyListeners();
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

  /// Finds a contact by its full public key, never by a 6-byte prefix: two
  /// nodes can share the first six bytes, and the firmware rejects both.
  ContactView? contactByPublicKey(String publicKeyHex) {
    final key = publicKeyHex.toLowerCase();
    for (final contact in _contacts) {
      if (contact.publicKeyHex.toLowerCase() == key) return contact;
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
    if (threadKey.startsWith('cli:')) {
      final name = contactById(threadKey.substring('cli:'.length))?.displayName;
      return name == null
          ? strings.appModelCLI(strings.unknownNode)
          : strings.appModelCLI2(name);
    }
    return contactById(threadKey.substring('contact:'.length))?.displayName ??
        strings.unknownNode;
  }

  /// Channel messages carry only the firmware's `"<claimed name>: "` prefix,
  /// never a public key. When exactly one stored contact has that canonical
  /// node name, show the app-only local label for readability. This is a local
  /// lookup by a spoofable name, not sender verification; channel bubbles
  /// must still carry the claimed-sender shield.
  String channelSenderLabel(String claimedName) {
    ContactView? match;
    for (final contact in _contacts) {
      if (contact.claimedNodeName != claimedName) continue;
      if (match != null) return claimedName;
      match = contact;
    }
    if (match == null) return claimedName;
    return match.displayName;
  }

  bool isCliThread(String threadKey) => threadKey.startsWith('cli:');

  bool isChannelThread(String threadKey) => threadKey.startsWith('channel:');

  void removeContact(String id) {
    _contacts.removeWhere((ContactView c) => c.id == id);
    notifyListeners();
  }

  void resetPath(String id) {
    final index = _contacts.indexWhere((ContactView c) => c.id == id);
    if (index == -1) return;
    _contacts[index] = _contacts[index].copyWith(
      outPathLen: 0xFF,
      outPathHex: '',
    );
    notifyListeners();
  }

  /// Replaces one contact in place (used after a path/telemetry edit).
  void putContact(ContactView contact) {
    final index = _contacts.indexWhere((ContactView c) => c.id == contact.id);
    if (index == -1) {
      _contacts.add(contact);
    } else {
      _contacts[index] = contact;
    }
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
      if (_channels[index].hash != channel.hash) {
        // The slot now carries a different channel; its old history must not
        // appear under the new name.
        _threads.remove(channel.key);
        _unread.remove(channel.key);
        _unreadBoundaries.remove(channel.key);
      }
      _channels[index] = channel;
    }
    notifyListeners();
  }

  void removeChannel(String id) {
    final before = _channels.length;
    _channels.removeWhere((ChatChannelView c) => c.id == id);
    _threads.remove('channel:$id');
    _unread.remove('channel:$id');
    _unreadBoundaries.remove('channel:$id');
    if (_channels.length != before) notifyListeners();
  }

  void setConnection(RadioConnection value) {
    if (connection == value) return;
    connection = value;
    notifyListeners();
  }

  void setReconnectSeconds(int? seconds) {
    if (reconnectSeconds == seconds) return;
    reconnectSeconds = seconds;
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
    Map<String, int> unread = const <String, int>{},
    Map<String, String> unreadBoundaries = const <String, String>{},
    List<HeardNode>? heardNodes,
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
    _unread
      ..clear()
      ..addAll(unread);
    _unreadBoundaries
      ..clear()
      ..addAll(unreadBoundaries);
    if (heardNodes != null) {
      _heard
        ..clear()
        ..addAll(heardNodes);
    }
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
    String? frameSenderPrefix,
  }) {
    // A live inbound message arrives now: whether or not the caller stamped
    // it (the radio controller does), this phone's receipt time is the instant
    // the chat list orders it by, never the sender's unauthenticated clock.
    final stamped = message.isOutbound || message.receivedAt != null
        ? message
        : ChatMessageView(
            id: message.id,
            text: message.text,
            isOutbound: message.isOutbound,
            time: message.time,
            wireTimestamp: message.wireTimestamp,
            receivedAt: DateTime.now(),
            status: message.status,
            senderName: message.senderName,
            txtType: message.txtType,
            senderPrefix: message.senderPrefix,
            frameSenderPrefix: message.frameSenderPrefix,
            attempt: message.attempt,
            snr: message.snr,
            pathLength: message.pathLength,
            ackTripTimeMs: message.ackTripTimeMs,
          );
    final retained = frameSenderPrefix == null
        ? stamped
        : withFrameSenderPrefix(message, frameSenderPrefix);
    (_threads[threadKey] ??= <ChatMessageView>[]).add(
      retained.frameSenderPrefix == frameSenderPrefix ||
              frameSenderPrefix == null
          ? retained
          : withFrameSenderPrefix(retained, frameSenderPrefix),
    );
    if (unread && !(appActive && activeThread == threadKey)) {
      _unread[threadKey] = (_unread[threadKey] ?? 0) + 1;
      _unreadBoundaries.putIfAbsent(threadKey, () => message.id);
    }
    notifyListeners();
  }

  /// Prepends older history loaded by the pager, keeping chronological order.
  void prependMessages(String threadKey, List<ChatMessageView> older) {
    if (older.isEmpty) return;
    final list = _threads[threadKey];
    _threads[threadKey] = <ChatMessageView>[...older, ...?list];
    notifyListeners();
  }

  void updateMessageStatus(
    String messageId,
    MessageStatus status, {
    int? wireTimestamp,
  }) {
    var changed = false;
    for (final list in _threads.values) {
      for (var i = 0; i < list.length; i++) {
        if (list[i].id == messageId) {
          list[i] = list[i].copyWith(
            status: status,
            wireTimestamp: wireTimestamp,
          );
          changed = true;
        }
      }
    }
    if (changed) notifyListeners();
  }

  /// Marks [messageId] acknowledged with the radio-reported ACK trip time.
  /// Only a matched direct-message ACK calls this; channel and CLI sends have
  /// no recipient acknowledgement.
  void acknowledgeMessage(String messageId, {required int tripTimeMs}) {
    var changed = false;
    for (final list in _threads.values) {
      for (var i = 0; i < list.length; i++) {
        if (list[i].id == messageId) {
          list[i] = list[i].copyWith(
            status: MessageStatus.acknowledged,
            ackTripTimeMs: tripTimeMs,
          );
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

  /// Retries a failed direct message with the next attempt byte. The message
  /// keeps its identity, so the store updates rather than duplicating it.
  Future<void> retryMessage(String threadKey, String messageId) async {
    final list = _threads[threadKey];
    if (list == null) return;
    final index = list.indexWhere((ChatMessageView m) => m.id == messageId);
    if (index == -1) return;
    final current = list[index];
    if (!current.isOutbound ||
        current.status?.retryable != true ||
        current.attempt >= 255 ||
        threadKey.startsWith('cli:')) {
      return;
    }
    final next = current.copyWith(
      status: MessageStatus.queued,
      attempt: current.attempt + 1,
    );
    final persist = onRetryQueued;
    if (persist != null) {
      if (!_pendingRetries.add(messageId)) return;
      try {
        await persist(threadKey, next);
      } on Object {
        // Leave the failed message and its retry control intact.
        return;
      } finally {
        _pendingRetries.remove(messageId);
      }
      if (!identical(_threads[threadKey], list) ||
          index >= list.length ||
          !identical(list[index], current))
        return;
    }
    list[index] = next;
    notifyListeners();
    final link = radioLink;
    if (link != null) {
      unawaited(
        link.send(
          threadKey: threadKey,
          text: next.text,
          messageId: next.id,
          attempt: next.attempt,
        ),
      );
    }
  }

  /// Every thread key currently in memory, for reconnect housekeeping.
  List<String> get threadKeys => List<String>.unmodifiable(_threads.keys);
}
