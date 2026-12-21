import 'dart:async';
import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:meshcore_protocol/meshcore_protocol.dart';

import '../admin_passwords.dart';
import '../app_model.dart';
import '../app_store.dart';
import '../channel_notifications.dart';
import '../chat_message.dart';
import '../chat_text_size.dart';
import '../delivery_status_display.dart';
import '../heard_node.dart';
import '../map_state.dart';
import '../message_time.dart';
import '../node_watchlist.dart';
import '../notifications.dart';
import '../notifications/alert_rules.dart';
import '../notifications/telemetry_alert.dart';
import '../onboarding.dart';
import '../reactions.dart';
import '../strings.dart';
import '../theme_preference.dart';
import '../toolbar_config.dart';
import 'framed_transport.dart';
import 'link_history.dart';
import 'link_rssi.dart';
import 'link_service.dart';
import 'lora_scan.dart';
import 'outbox_plan.dart';
import 'radio_presets.dart';
import 'send_clock.dart';

String hexOf(List<int> bytes) =>
    bytes.map((int b) => b.toRadixString(16).padLeft(2, '0')).join();

List<int> bytesFromHex(String hex) => <int>[
  for (var i = 0; i + 1 < hex.length; i += 2)
    int.parse(hex.substring(i, i + 2), radix: 16),
];

/// What the radio's read-back says after an onboarding preset write. Partial
/// cases are explicit: parameters can be applied while the optional path hash
/// is unsupported or unconfirmed.
enum RadioPresetApplyOutcome {
  applied,
  pathHashUnsupported,
  pathHashUnconfirmed,
  parametersUnconfirmed,
  parametersMismatch,
}

/// Turns a [MeshcoreTransport] into live app state: runs the handshake, drains
/// queued messages, sends what the UI asks for, and follows delivery pushes.
class RadioController implements RadioLink {
  RadioController(
    this.model, {
    this.store,
    this.onInboundNotification,
    this.reconnect,
    this.reconnectDelay,
    this.reconnectTimeout = const Duration(seconds: 25),
    this.onSessionError,
    this.passwords = const SecureAdminPasswordStore(),
    Random? loraScanRandom,
    Duration loraScanDuration = loraScanSessionDuration,
  }) {
    model.onThreadRead = _markThreadRead;
    model.onRetryQueued = store?.queueRetry;
    loraScan = LoraScanSession(
      request: (int tag) => _requireClient().sendDiscoveryRequest(tag: tag),
      random: loraScanRandom,
      duration: loraScanDuration,
    );
  }

  /// Reactive state for the on-demand LoRa nearby scan. The UI listens to it
  /// and starts/cancels sessions through the methods below.
  late final LoraScanSession loraScan;

  Future<void> _markThreadRead(String threadKey) async {
    await store?.markThreadRead(threadKey);
  }

  final history = LinkHistory();
  final AppModel model;
  final AppStore? store;

  /// Remembers admin passwords per node when the user asks for it.
  final AdminPasswordStore passwords;

  /// Opens a fresh transport to [radioId] after the link drops. Null in tests
  /// and on platforms without Bluetooth, which disables auto-reconnect.
  final Future<MeshcoreTransport> Function(String radioId)? reconnect;

  /// Override for the backoff in tests; the default is 1, 2, 4, 8, 16 then 30
  /// seconds (`docs/companion_protocol.md` "Connection Management").
  final Duration Function(int attempt)? reconnectDelay;

  /// How long one reconnect attempt may take before the next backoff step.
  final Duration reconnectTimeout;

  /// Test seam for rejected session frames. Null means [_onSessionError].
  final void Function(Object error)? onSessionError;

  /// Test seam for local notifications. The app leaves it null and the
  /// default [ChatNotifications.show] channel is used.
  final void Function(String threadKey, String title, String body)?
  onInboundNotification;

  MeshcoreSession? _session;
  MeshcoreClient? _client;
  MeshcoreTransport? _transport;
  StreamSubscription<Frame>? _pushSubscription;
  StreamSubscription<Object>? _errorSubscription;
  final StreamController<RadioEvent> _events =
      StreamController<RadioEvent>.broadcast();
  // SEND_CONFIRMED carries the tag, never a local message id. Keep every
  // owner until its slot retires so a collision cannot acknowledge the last
  // writer or prevent the preceding owner's timeout.
  final _ackByMessage = <String, int>{};
  final _ambiguousTags = <int>{};

  void _forgetAck(String id) {
    final tag = _ackByMessage.remove(id);
    if (tag != null && !_ackByMessage.containsValue(tag))
      _ambiguousTags.remove(tag);
  }

  final Map<String, Timer> _timeouts = <String, Timer>{};
  int _historyGeneration = 0;
  final Set<String> _loggedIn = <String>{};
  int _inboundSeq = 0;
  String? _radioId;
  bool _manualDisconnect = false;
  Timer? _reconnectTimer;
  Timer? _reconnectCountdown;
  int _reconnectAttempt = 0;
  bool _reconnecting = false;
  int _linkGeneration = 0;

  MeshcoreSession? get session => _session;
  MeshcoreClient? get client => _client;
  bool get isConnected => _session != null;

  /// An inbound message id that cannot collide with a stored row from an
  /// earlier launch. A counter restarting at zero collided with the unique
  /// `messages.client_id` column and silently dropped new messages (B1).
  String _inboundId() =>
      'in-${DateTime.now().microsecondsSinceEpoch}-${_inboundSeq++}';

  /// Asynchronous radio replies (telemetry, trace, login, status, binary…).
  Stream<RadioEvent> get events => _events.stream;

  /// A capped, in-memory log of asynchronous radio events for the activity
  /// screen. Nothing here is persisted; it exists so pushes the user did not
  /// explicitly ask for are still visible.
  final List<RadioActivity> activity = <RadioActivity>[];

  void _emit(RadioEvent event) {
    activity.add(RadioActivity(DateTime.now(), _describeEvent(event)));
    if (activity.length > 200) activity.removeAt(0);
    _events.add(event);
  }

  String _describeEvent(RadioEvent event) => switch (event) {
    TelemetryReceived e => strings.radioControllerTelemetryBytes(
      hexOf(e.response.pubkeyPrefix),
      e.response.data.length,
    ),
    TraceReceived e => strings.radioControllerTraceTag0xHopsDB(
      e.data.tag.toRadixString(16),
      e.data.hopCount,
      e.data.snrToNode.toStringAsFixed(2),
    ),
    LoginSucceeded e => strings.radioControllerLoginSuccess(
      hexOf(e.info.pubkeyPrefix),
    ),
    LoginFailed e => strings.radioControllerLoginFailed(
      hexOf(e.info.pubkeyPrefix),
    ),
    StatusReceived e => strings.radioControllerStatusBytes(
      hexOf(e.response.pubkeyPrefix),
      e.response.data.length,
    ),
    BinaryReceived e => strings.radioControllerBinaryResponseTag0xBytes(
      e.response.tag.toRadixString(16),
      e.response.data.length,
    ),
    PathDiscovered e => strings.radioControllerPathOutIn(
      hexOf(e.response.pubkeyPrefix),
      hexOf(e.response.outPath),
      hexOf(e.response.inPath),
    ),
    RawDataReceived e => strings.radioControllerRawDataSNRDBRSSIDBm(
      e.push.snr.toStringAsFixed(2),
      e.push.rssi,
      e.push.data.length,
    ),
    ControlDataReceived e => strings.radioControllerControlDataSNRDBRSSIDBm(
      e.push.snr.toStringAsFixed(2),
      e.push.rssi,
      e.push.data.length,
    ),
    LogRxReceived e => strings.radioControllerLogRXSNRDBRSSIDBm(
      e.push.snr.toStringAsFixed(2),
      e.push.rssi,
      e.push.data.length,
    ),
    AdvertReceived e =>
      e.isNew
          ? strings.activityUnstoredAdvert(hexOf(e.pubkey))
          : strings.activityAdvert(hexOf(e.pubkey)),
    PathUpdated e => strings.radioControllerPathUpdated(hexOf(e.pubkey)),
    ContactDeleted e => strings.radioControllerContactDeleted(hexOf(e.pubkey)),
    ContactsFull() => strings.radioControllerContactTableFull,
    RadioHistoryArchived e => strings.activityArchived(
      e.previousRadioName,
      e.newRadioName,
    ),
  };

  /// True after a `LOGIN_SUCCESS` from this node in the current link; cleared
  /// on disconnect, logout or when the contact is removed.
  ///
  /// [pubkeyHex] may be the contact's full public key or its 12-digit prefix
  /// (the contact id), which is how the model addresses contacts. The entry
  /// itself is kept under the full 32-byte key: the radio's login pushes carry
  /// only a 6-byte prefix, so they are resolved against the contact table
  /// first and never trusted as a login for whatever shares the prefix.
  bool isLoggedIn(String pubkeyHex) {
    final key = pubkeyHex.toLowerCase();
    if (_loggedIn.contains(key)) return true;
    if (key.length != 12) return false;
    return _loggedIn.any((String full) => full.startsWith(key));
  }

  /// Resolves a 6-byte response prefix (`pubkeyPrefixHex`, 12 hex digits) to
  /// exactly one contact with a full public key. Ambiguous or unknown
  /// prefixes resolve to null to avoid associating a reply with the wrong node.
  String? _contactKeyForPrefix(String pubkeyPrefixHex, {String? includeSelf}) {
    final prefix = pubkeyPrefixHex.toLowerCase();
    if (prefix.length != 12) return null;
    String? match = includeSelf != null && includeSelf.startsWith(prefix)
        ? includeSelf
        : null;
    for (final contact in model.contacts) {
      final key = contact.publicKeyHex.toLowerCase();
      if (key.length != 64 || !key.startsWith(prefix)) continue;
      if (match != null && match != key) return null;
      match = key;
    }
    return match;
  }

  Future<String?> rememberedPassword(String publicKeyHex) =>
      passwords.read(publicKeyHex);

  Future<void> rememberPassword(String publicKeyHex, String password) =>
      passwords.write(publicKeyHex, password);

  Future<void> forgetPassword(String publicKeyHex) =>
      passwords.delete(publicKeyHex);

  bool get manualLink => _transport is FramedTransport;
  bool get usbLink => switch (_transport) {
    FramedTransport(usb: true) => true,
    _ => false,
  };

  bool ownsTransport(MeshcoreTransport transport) =>
      identical(transport, _transport);

  /// Runs the full connect handshake over [transport] and fills the model.
  ///
  /// On any failure the session is closed, and if this attach is still the
  /// current one the model is left with no radio link and disconnected, and
  /// the error is rethrown so the UI can say what went wrong. A superseded
  /// attach (a newer attach or a disconnect has bumped the generation) closes
  /// its session and leaves the newer link's model state untouched.
  Future<void> attach(MeshcoreTransport transport) async {
    final previous = _session;
    final gen = ++_linkGeneration;
    model.setLinkGeneration(gen);
    _session = null;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _reconnectCountdown?.cancel();
    _reconnectCountdown = null;
    model.setReconnectSeconds(null);
    _manualDisconnect = false;
    final generation = gen;
    // The old session is detached before its close is awaited so a link-lost
    // callback still queued for it can only ever run for `previous`.
    _client = null;
    _transport = null;
    // Only clear the link once teardown below is done; a superseded attach
    // must not blank the model of the link that replaced it.
    // A fresh link is a fresh scan context; do not carry a previous radio's
    // live answers or an in-flight window across the handshake.
    loraScan.reset();
    // A second attach must never leave the old session subscribed to the
    // radio: two sessions would both consume the same notification stream and
    // every reply would arrive twice.
    await _pushSubscription?.cancel();
    _pushSubscription = null;
    await _errorSubscription?.cancel();
    _errorSubscription = null;
    for (final timer in _timeouts.values) {
      timer.cancel();
    }
    _timeouts.clear();
    _ackByMessage.clear();
    _ambiguousTags.clear();
    _resetOutbox();
    _loggedIn.clear();
    if (previous != null) {
      unawaited(LinkService.stop());
      await previous.close();
    }
    if (generation != _linkGeneration) {
      await transport.close();
      return;
    }
    model.radioLink = null;
    model.setConnection(RadioConnection.connecting);
    final session = MeshcoreSession(transport);
    final client = MeshcoreClient(session);
    // Broadcast streams discard events before the first listener. Buffer
    // until the handshake has installed this radio's model and login state.
    final pending = <Frame>[];
    var ready = false;
    final pushes = session.pushes.listen((frame) {
      if (generation != _linkGeneration) return;
      if (!ready) {
        pending.add(frame);
      } else {
        unawaited(_onPush(frame));
      }
    });
    try {
      final store = this.store;
      final stored = store == null ? null : await store.loadDevice();
      final storedLastmod = store == null
          ? 0
          : await store.highestContactLastmod();
      final incremental =
          stored != null && stored.publicKeyHex.isNotEmpty && storedLastmod > 0;
      final result = await client.handshake(
        contactsSince: (SelfInfo self) =>
            incremental && stored.publicKeyHex == self.publicKeyHex
            ? storedLastmod
            : null,
      );
      if (generation != _linkGeneration) {
        await pushes.cancel();
        await session.close();
        return;
      }
      final battery = await client.getBattery();
      if (generation != _linkGeneration) {
        await pushes.cancel();
        await session.close();
        return;
      }
      await _applyHandshake(
        result,
        battery,
        contactsSince:
            incremental && stored.publicKeyHex == result.self.publicKeyHex
            ? storedLastmod
            : 0,
      );
      if (generation != _linkGeneration) {
        await pushes.cancel();
        await session.close();
        return;
      }
      if (transport is FramedTransport) {
        // Experimental manual links must never fall back to an old BLE peer.
        await store?.forgetLastRadio();
        if (generation != _linkGeneration) {
          await pushes.cancel();
          await session.close();
          return;
        }
        _radioId = null;
      }
      _session = session;
      _client = client;
      _transport = transport;
      model.radioLink = this;
      _reconnectAttempt = 0;
      await _restoreLoginStates();
      if (generation != _linkGeneration) {
        await pushes.cancel();
        await session.close();
        return;
      }
      _pushSubscription = pushes;
      _errorSubscription = session.errors.listen(
        onSessionError ?? _onSessionError,
      );
      // The transport closing is the only signal that the BLE link died.
      unawaited(session.done.then((_) => _onLinkLost(session, generation)));
      history.add(LinkEvent.attached);
      _lostAlert?.cancel();
      alertRules.checkBattery(battery.millivolts);
      model.setConnection(RadioConnection.connected);
      ready = true;
      for (final frame in pending) {
        if (generation != _linkGeneration) break;
        unawaited(_onPush(frame));
      }
      pending.clear();
      // The connectedDevice service relies on Bluetooth permissions.
      if (_transport is! FramedTransport)
        unawaited(LinkService.start(_linkLabel()));
      await _resumeQueuedMessages();
    } on Object {
      await pushes.cancel();
      await session.close();
      if (generation != _linkGeneration) return;
      model.radioLink = null;
      model.setConnection(RadioConnection.disconnected);
      rethrow;
    }
  }

  Future<void> disconnect({bool notifyModel = true}) async {
    if (isConnected) history.add(LinkEvent.disconnected);
    _manualDisconnect = true;
    _lostAlert?.cancel();
    _linkGeneration++;
    model.setLinkGeneration(_linkGeneration);
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _reconnectCountdown?.cancel();
    _reconnectCountdown = null;
    model.setReconnectSeconds(null);
    _reconnectAttempt = 0;
    await _pushSubscription?.cancel();
    _pushSubscription = null;
    await _errorSubscription?.cancel();
    _errorSubscription = null;
    for (final timer in _timeouts.values) {
      timer.cancel();
    }
    _timeouts.clear();
    _ackByMessage.clear();
    _ambiguousTags.clear();
    _resetOutbox();
    _loggedIn.clear();
    loraScan.abort(strings.loraScanInterrupted);
    await _failUnconfirmedSends(persist: notifyModel);
    unawaited(LinkService.stop());
    final session = _session;
    _session = null;
    _client = null;
    _transport = null;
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
    BatteryInfo battery, {
    int contactsSince = 0,
  }) async {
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
      firmware: version.isEmpty
          ? strings.radioControllerCode(device.firmwareVersion)
          : version,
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
      latE6: self.latE6,
      lonE6: self.lonE6,
      multiAcks: self.multiAcks,
      advertLocationPolicy: self.advertLocationPolicy,
      telemetryMode: self.telemetryMode,
      manualAddContacts: self.manualAddContacts != 0,
      repeat: device.clientRepeat ?? false,
      maxTxPowerDbm: self.maxTxPowerDbm,
      firmwareVersion: device.firmwareVersion,
    );

    final store = this.store;
    final priorContacts = store == null
        ? model.contacts
        : await store.loadContacts();
    final priorById = <String, ContactView>{
      for (final contact in priorContacts) contact.id: contact,
    };
    for (var i = 0; i < contacts.length; i++) {
      final prior = priorById[contacts[i].id];
      if (prior != null) {
        contacts[i] = contacts[i].copyWith(
          localName: prior.localName,
          advertName: _advertNameFor(prior, contacts[i].name),
        );
      }
    }
    if (store != null && contactsSince > 0) {
      final byId = <String, ContactView>{
        for (final contact in priorContacts) contact.id: contact,
        for (final contact in contacts) contact.id: contact,
      };
      contacts
        ..clear()
        ..addAll(
          byId.values.toList()..sort(
            (ContactView a, b) =>
                a.name.toLowerCase().compareTo(b.name.toLowerCase()),
          ),
        );
    }
    if (store == null) {
      model.applyRadio(
        device: deviceView,
        channels: channels,
        contacts: contacts,
        threads: threads,
      );
      return;
    }
    ChatNotifications.hidePreviews = await store.loadHidePreviews();

    // The radio forgets a drained message the moment we take it; persist
    // first, then show the stored history (including anything from before
    // this connection).
    final previous = await store.loadDevice();
    if (previous != null &&
        previous.publicKeyHex.isNotEmpty &&
        previous.publicKeyHex != deviceView.publicKeyHex) {
      final archive = await store.archiveRadioData(previous.publicKeyHex);
      model.replaceHeardNodes(const <HeardNode>[]);
      _emit(
        RadioHistoryArchived(
          previousRadioName: previous.nodeName.trim().isEmpty
              ? previous.name
              : previous.nodeName,
          newRadioName: deviceView.nodeName.trim().isEmpty
              ? deviceView.name
              : deviceView.nodeName,
          archivePath: archive,
        ),
      );
    }
    await store.saveDevice(deviceView);
    await store.replaceContacts(contacts);
    await store.replaceChannels(channels);
    await store.loadFilters();
    for (final entry in threads.entries) {
      for (final message in entry.value) {
        final receipt = DateTime.now();
        if (store.filterReason(entry.key, message, receipt)
            case final reason?) {
          await store.hideInbound(entry.key, message, reason, receipt);
          continue;
        }
        await store.insertMessage(entry.key, message);
      }
    }
    final heardNodes = await _seedHeardForHandshake(
      store,
      deviceView,
      contacts,
    );
    await _readPlan(store);
    await store.expireChannelHistory();
    final unread = await store.loadUnreadState();
    model.applyRadio(
      device: deviceView,
      channels: await store.loadChannels(),
      contacts: await store.loadContacts(),
      threads: await store.loadThreads(),
      unread: unread.counts,
      unreadBoundaries: unread.boundaries,
      heardNodes: heardNodes,
    );
    model.replaceMuted(await store.loadMutedThreads());
    model.replaceMentionsOnly(await store.loadMentionsOnlyThreads());
    model.setChatTextSize(await store.loadChatTextSize());
    model.setDeliveryStatusDisplay(await store.loadDeliveryStatusDisplay());
    model.setToolbarConfig(await store.loadToolbarConfig());
    model.setThemeMode(await store.loadThemeMode());
    model.setAccent(await store.loadAccent());
    model.setSystemAccent(await store.loadSystemAccent());
    final savedOnboarding = await store.loadOnboarding();
    if (savedOnboarding != null) model.setOnboarding(savedOnboarding);
  }

  /// Loads the saved state into the model at app start. Returns false when
  /// nothing has been saved yet (the model stays empty).
  Future<bool> restore() async {
    final store = this.store;
    if (store == null) return false;
    await store.library.restore();
    await _readPlan(store);
    ChatNotifications.hidePreviews = await store.loadHidePreviews();
    activeRules = alertRules = AlertRules.parse(await store.loadAlertRules());
    model.setChatTextSize(await store.loadChatTextSize());
    model.setDeliveryStatusDisplay(await store.loadDeliveryStatusDisplay());
    model.setToolbarConfig(await store.loadToolbarConfig());
    model.setThemeMode(await store.loadThemeMode());
    model.setAccent(await store.loadAccent());
    model.setSystemAccent(await store.loadSystemAccent());
    final device = await store.loadDevice();
    final savedOnboarding = await store.loadOnboarding();
    if (savedOnboarding != null) {
      model.setOnboarding(savedOnboarding);
    } else {
      // Upgrade/first-run migration: an install that already has a saved
      // radio never saw the guided flow and must not be sent through it. A
      // genuinely empty store starts at connect. After this decision the
      // displayed step comes only from the persisted onboarding state, not
      // from `model.device` (issue #138 / research #134).
      final decided = device == null
          ? const OnboardingState()
          : OnboardingState.completedState;
      model.setOnboarding(decided);
      await store.saveOnboarding(decided);
    }
    if (device == null) return false;
    await store.expireChannelHistory();
    final unread = await store.loadUnreadState();
    model.applyRadio(
      device: device,
      channels: await store.loadChannels(),
      contacts: await store.loadContacts(),
      threads: await store.loadThreads(),
      unread: unread.counts,
      unreadBoundaries: unread.boundaries,
      heardNodes: await store.loadHeardNodes(device.publicKeyHex),
    );
    model.replaceMuted(await store.loadMutedThreads());
    model.replaceMentionsOnly(await store.loadMentionsOnlyThreads());
    await expirePending();
    model.setConnection(RadioConnection.disconnected);
    return true;
  }

  MeshcoreClient _requireClient() {
    final client = _client;
    if (client == null) {
      throw StateError('No radio connected');
    }
    return client;
  }

  /// Re-reads the radio's own state after a settings write.
  Future<void> refreshSelf() async {
    final client = _requireClient();
    final self = await client.appStart();
    final info = await client.deviceQuery();
    final battery = await client.getBattery();
    final device = model.device;
    if (device == null) return;
    // Preserve the limits the hardware reported at handshake: not every
    // firmware build fills them in DEVICE_INFO again.
    final merged = RadioDevice(
      name: device.name,
      firmware: device.firmware,
      nodeName: self.nodeName,
      publicKeyHex: self.publicKeyHex,
      channelSlots: info.maxChannels ?? device.channelSlots,
      contactCap: info.maxContacts ?? device.contactCap,
      freqKhz: self.freqKhz,
      bwHz: self.bandwidthHz,
      sf: self.spreadingFactor,
      cr: self.codingRate,
      txPowerDbm: self.txPowerDbm,
      batteryMv: battery.millivolts,
      storageUsedKb: battery.usedStorageKb,
      storageTotalKb: battery.totalStorageKb,
      pathHashMode: info.pathHashMode ?? device.pathHashMode,
      latE6: self.latE6,
      lonE6: self.lonE6,
      multiAcks: self.multiAcks,
      advertLocationPolicy: self.advertLocationPolicy,
      telemetryMode: self.telemetryMode,
      manualAddContacts: self.manualAddContacts != 0,
      repeat: info.clientRepeat ?? device.repeat,
      maxTxPowerDbm: self.maxTxPowerDbm,
      firmwareVersion: device.firmwareVersion,
    );
    model.updateDevice(merged);
    alertRules.checkBattery(battery.millivolts);
    await store?.saveDevice(merged);
    if (model.connection == RadioConnection.connected) {
      // A renamed node should update the keepalive notification too.
      // The connectedDevice service relies on Bluetooth permissions.
      if (_transport is! FramedTransport)
        unawaited(LinkService.start(_linkLabel()));
    }
  }

  /// The identity the ongoing link notification leads with: the node name, not
  /// the board name, before falling back to whatever the device reported.
  String _linkLabel() {
    final device = model.device;
    if (device == null) return 'radio';
    final node = device.nodeName.trim();
    return node.isEmpty ? device.name : node;
  }

  Future<void> setRadioParams({
    required int freqKhz,
    required int bandwidthHz,
    required int spreadingFactor,
    required int codingRate,
    required bool repeat,
  }) async {
    await _requireClient().setRadioParams(
      freqKhz: freqKhz,
      bandwidthHz: bandwidthHz,
      spreadingFactor: spreadingFactor,
      codingRate: codingRate,
      repeat: repeat,
    );
    await refreshSelf();
  }

  Future<void> setTxPower(int dbm) async {
    await _requireClient().setTxPower(dbm);
    await refreshSelf();
  }

  Future<void> setAdvertName(String name) async {
    final client = _requireClient();
    await client.setAdvertName(name);
    await refreshSelf();
    // CMD_SET_ADVERT_NAME only saves the preference; it does not transmit
    // (`MyMesh.cpp` SET_ADVERT_NAME handler). Announce the new name so peers
    // holding this node as a contact can refresh it.
    await client.sendSelfAdvert(flood: false);
  }

  Future<void> setAdvertLatLon({required int latE6, required int lonE6}) async {
    await _requireClient().setAdvertLatLon(latE6: latE6, lonE6: lonE6);
  }

  Future<void> sendSelfAdvert({required bool flood}) =>
      _requireClient().sendSelfAdvert(flood: flood);

  Future<void> setPathHashMode(int mode) async {
    await _requireClient().setPathHashMode(mode);
    await refreshSelf();
  }

  Future<void> setDefaultFloodScope({String? name, List<int>? key}) =>
      _requireClient().setDefaultFloodScope(name: name, key: key);

  Future<FloodScope> getDefaultFloodScope() =>
      _requireClient().getDefaultFloodScope();

  Future<void> setFloodScopeKey({List<int>? key, bool unscoped = false}) =>
      _requireClient().setFloodScopeKey(key: key, unscoped: unscoped);

  Future<AutoAddConfig> getAutoAddConfig() =>
      _requireClient().getAutoAddConfig();

  Future<void> setAutoAddConfig(int configMask, int maxHops) =>
      _requireClient().setAutoAddConfig(configMask, maxHops);

  Future<List<RepeatFrequencyRange>> getAllowedRepeatFreq() =>
      _requireClient().getAllowedRepeatFreq();

  Future<void> setOtherParams({
    required bool manualAddContacts,
    int? telemetryMode,
    int? advertLocationPolicy,
    int? multiAcks,
  }) async {
    await _requireClient().setOtherParams(
      manualAddContacts: manualAddContacts,
      telemetryMode: telemetryMode,
      advertLocationPolicy: advertLocationPolicy,
      multiAcks: multiAcks,
    );
    await refreshSelf();
  }

  Future<TuningParams> getTuningParams() => _requireClient().getTuningParams();

  Future<void> setTuningParams({
    required int rxDelayMilli,
    required int airtimeFactorMilli,
  }) => _requireClient().setTuningParams(
    rxDelayMilli: rxDelayMilli,
    airtimeFactorMilli: airtimeFactorMilli,
  );

  Future<Map<String, String>> getCustomVars() =>
      _requireClient().getCustomVars();

  Future<void> setCustomVar(String nameValue) =>
      _requireClient().setCustomVar(nameValue);

  Future<void> setPin(int pin) => _requireClient().setPin(pin);

  Future<String> runCli(String command) =>
      _requireClient().runCliCommand(command);

  Future<RadioStats> getStats(int statsType) =>
      _requireClient().getStats(statsType);

  /// Reads the connected BLE device's RSSI, when the attached transport can.
  ///
  /// This is the phone↔radio Bluetooth link measurement only. It never throws
  /// for a missing link or an unsupported/erroring transport: the caller gets
  /// an explicit unavailable [LinkRssiReading] instead of a guessed value.
  Future<LinkRssiReading> readLinkRssi() async {
    final session = _session;
    final transport = _transport;
    if (session == null || transport == null) {
      return const LinkRssiReading.unavailable(LinkRssiStatus.disconnected);
    }
    if (transport is! LinkRssiSource) {
      return const LinkRssiReading.unavailable(LinkRssiStatus.unsupported);
    }
    final source = transport as LinkRssiSource;
    try {
      final reading = await source.readLinkRssi();
      // A disconnect or a new session while the stack was answering makes
      // the value stale. Do not hand it to the UI as the current link.
      if (_session != session || _transport != transport) {
        return const LinkRssiReading.unavailable(LinkRssiStatus.disconnected);
      }
      return reading;
    } on Object {
      if (_session != session || _transport != transport) {
        return const LinkRssiReading.unavailable(LinkRssiStatus.disconnected);
      }
      return const LinkRssiReading.unavailable(LinkRssiStatus.error);
    }
  }

  /// Reads the clock of the attached radio. Unlike other reads, the result is
  /// tagged with the link it came from: a UI render cannot tell whether a
  /// late answer on a closing transport still belongs to this radio.
  Future<({int linkGeneration, int unixSeconds})> getDeviceTime() async {
    final generation = _linkGeneration;
    final unixSeconds = await _requireClient().getDeviceTime();
    return (linkGeneration: generation, unixSeconds: unixSeconds);
  }

  /// Writes the clock of the attached radio; the `OK` frame acknowledges the
  /// write, not a later read-back (`MyMesh.cpp:1278-1287`).
  Future<void> setDeviceTime(int unixSeconds) =>
      _requireClient().setDeviceTime(unixSeconds);

  /// Signs [data] with the radio's identity: SIGN_START, chunks of SIGN_DATA,
  /// SIGN_FINISH. The chunk is the host frame limit minus the opcode byte
  /// (`MAX_FRAME_SIZE = 176`), and the total is bounded by the length the
  /// radio reported in SIGN_START (`MyMesh.cpp:1772-1803`).
  Future<Uint8List> sign(List<int> data) async {
    final client = _requireClient();
    final maxLength = await client.signStart();
    if (data.length > maxLength) {
      throw ArgumentError.value(
        data.length,
        'data',
        'exceeds the radio signing limit of $maxLength bytes',
      );
    }
    const chunkSize = maxFrameSize - 1;
    for (var offset = 0; offset < data.length; offset += chunkSize) {
      final end = min(offset + chunkSize, data.length);
      await client.signData(data.sublist(offset, end));
    }
    return client.signFinish();
  }

  Future<void> sendRawData({
    required int pathLenEncoded,
    required List<int> path,
    required List<int> payload,
  }) => _requireClient().sendRawData(
    pathLenEncoded: pathLenEncoded,
    path: path,
    payload: payload,
  );

  Future<void> sendRawPacket({
    required int priority,
    required List<int> packet,
  }) => _requireClient().sendRawPacket(priority: priority, packet: packet);

  Future<void> sendControlData(List<int> payload) =>
      _requireClient().sendControlData(payload);

  /// Whether a nearby scan can start now. `CMD_SEND_CONTROL_DATA` and
  /// `PUSH_CODE_CONTROL_DATA` are firmware code 8+ features
  /// (`examples/companion_radio/MyMesh.cpp:57,131`; the version is reported by
  /// `DEVICE_INFO` from `FIRMWARE_VER_CODE`, `MyMesh.h:7`,
  /// `MyMesh.cpp:1048-1064`). [RadioDevice.supports] keeps unknown versions
  /// usable, matching the existing capability gates.
  bool get canStartLoraScan =>
      isConnected &&
      (model.device?.supports(8) ?? false) &&
      !loraScan.isScanning;

  /// Sends one discovery request and opens a 12 s receiving window. Returns
  /// false without sending when disconnected, unsupported or already scanning;
  /// there is no automatic retry.
  Future<bool> startLoraScan() async {
    if (!isConnected) return false;
    final device = model.device;
    if (device == null || !device.supports(8)) return false;
    return loraScan.start();
  }

  /// Ends an in-flight nearby scan, keeping answers already received.
  void cancelLoraScan() => loraScan.cancel();

  Future<void> reboot() => _requireClient().reboot();

  Future<void> factoryReset() => _requireClient().factoryReset();

  Future<List<int>?> exportPrivateKey() => _requireClient().exportPrivateKey();

  Future<bool> importPrivateKey(List<int> key) async {
    final ok = await _requireClient().importPrivateKey(key);
    if (ok) await refreshSelf();
    return ok;
  }

  /// Re-reads the radio's contact table into the model and the store.
  Future<void> refreshContacts({bool full = false}) async {
    final store = this.store;
    final existing = store == null
        ? model.contacts
        : await store.loadContacts();
    final since = store == null || full
        ? 0
        : await store.highestContactLastmod();
    final aliases = <String, String>{
      for (final contact in existing) contact.id: contact.localName,
    };
    final priorById = <String, ContactView>{
      for (final contact in existing) contact.id: contact,
    };
    final fetched =
        (await _requireClient().getContacts(since: since > 0 ? since : null))
            .map((Contact c) {
              final prior = priorById[_contactId(c)];
              return _contactView(
                c,
                localName: prior?.localName ?? aliases[_contactId(c)],
                advertName: _advertNameFor(prior, c.name),
              );
            })
            .toList();
    final List<ContactView> views;
    if (since > 0) {
      // A since query returns only changed contacts; merge them into what is
      // already stored instead of dropping the untouched ones.
      final byId = <String, ContactView>{
        for (final contact in existing) contact.id: contact,
        for (final contact in fetched) contact.id: contact,
      };
      views = byId.values.toList()
        ..sort(
          (ContactView a, b) =>
              a.name.toLowerCase().compareTo(b.name.toLowerCase()),
        );
    } else {
      views = fetched;
    }
    model.replaceContacts(views);
    await store?.replaceContacts(views);
    await _refreshHeardFromContacts(views);
    await _restoreLoginStates();
  }

  /// Restores who this radio still holds a keep-alive connection to.
  ///
  /// `CMD_HAS_CONNECTION` is the only way to ask (`MyMesh.cpp:1732-1738`);
  /// the radio does not announce an existing session after reconnect. Room
  /// servers need it for posting and repeaters/sensors for their admin CLI.
  Future<void> _restoreLoginStates() async {
    final client = _client;
    if (client == null) return;
    final prefixes = <String>{};
    for (final contact in model.contacts) {
      // A short prefix is a thread stub, not a full public key: asking
      // HAS_CONNECTION for it would send the firmware a malformed key.
      if (contact.publicKeyHex.length != 64) continue;
      if (contact.type == ContactType.chat ||
          contact.type == ContactType.unknown) {
        continue;
      }
      try {
        if (await client.hasConnection(bytesFromHex(contact.publicKeyHex))) {
          prefixes.add(contact.publicKeyHex.toLowerCase());
        }
      } on Object {
        // A radio that does not answer HAS_CONNECTION is simply treated as
        // having no connection; the login button is still available.
      }
    }
    var changed = false;
    for (final key in prefixes) {
      if (_loggedIn.add(key)) changed = true;
    }
    if (changed) model.touch();
  }

  /// Re-reads one contact by its full public key (`CMD_GET_CONTACT_BY_KEY`).
  Future<ContactView> refreshContact(String contactId) async {
    final contact = model.contactById(contactId);
    if (contact == null) {
      throw StateError('Unknown contact $contactId');
    }
    if (contact.publicKeyHex.length != 64) {
      throw StateError('This node has no full public key on this device');
    }
    final refreshed = await _requireClient().getContactByKey(
      bytesFromHex(contact.publicKeyHex),
    );
    final view = _contactView(
      refreshed,
      localName: contact.localName,
      advertName: _advertNameFor(contact, refreshed.name),
    );
    model.putContact(view);
    await store?.upsertContact(view);
    if (view.lastAdvert != null) {
      // A radio contact with an advert timestamp is radio-retained evidence,
      // even when this app never saw the advert push (it was heard while the
      // app was away, or before this install).
      await _recordHeard(
        _heardFromContact(
          view,
          observedAt: _nowSeconds(),
          appObserved: false,
          radioRetained: true,
        ),
      );
    }
    return view;
  }

  /// Writes a whole contact back (`CMD_ADD_UPDATE_CONTACT`): the firmware has
  /// no dedicated flag or path command. The frame omits lastmod so the radio
  /// stamps its own current time, which also makes the edit visible to the
  /// next incremental `GET_CONTACTS since` refresh.
  Future<void> updateContact(Contact contact) async {
    await _requireClient().addUpdateContact(contact, includeLastmod: false);
    final id = hexOf(contact.pubkey).substring(0, 12);
    final existing = model.contactById(id);
    if (existing != null && existing.name != contact.name) {
      // Record the new radio contact name before the full refresh, so the
      // refresh keeps the last advert name for channel-sender matching.
      final renamed = existing.copyWith(name: contact.name);
      model.putContact(renamed);
      await store?.upsertContact(renamed);
    }
    await refreshContacts(full: true);
  }

  /// Sets or clears the firmware's favourite flag on [contact] and returns
  /// the new state.
  Future<bool> toggleFavourite(ContactView contact) async {
    final favourite = !contact.favourite;
    final flags = favourite ? contact.flags | 0x01 : contact.flags & ~0x01;
    await updateContact(contactFrameFor(contact, flags: flags));
    return favourite;
  }

  /// Saves or clears the app-only display name for [contact]. Nothing is sent
  /// to the radio; the node name in [contact.name] remains the firmware's.
  Future<void> setContactLocalName(String contactId, String name) async {
    final contact = model.contactById(contactId);
    if (contact == null) return;
    final view = contact.copyWith(localName: name.trim());
    await store?.upsertContact(view);
    final latest = model.contactById(contactId);
    if (latest != null && latest.publicKeyHex == contact.publicKeyHex) {
      model.putContact(latest.copyWith(localName: view.localName));
    }
  }

  /// Builds the frame fields for updating [contact] with new flags or path,
  /// keeping the fields the radio already knows.
  Contact contactFrameFor(
    ContactView contact, {
    int? flags,
    int? outPathLen,
    String? outPathHex,
    String? name,
    ContactType? type,
  }) {
    final pathHex = outPathHex ?? contact.outPathHex;
    final path = <int>[
      ...bytesFromHex(pathHex),
      ...List<int>.filled(64, 0),
    ].sublist(0, 64);
    return Contact(
      pubkey: Uint8List.fromList(bytesFromHex(contact.publicKeyHex)),
      type: _typeByte(type ?? contact.type),
      flags: flags ?? contact.flags,
      outPathLen: outPathLen ?? contact.outPathLen,
      outPath: Uint8List.fromList(path),
      name: name ?? contact.name,
      lastAdvertTimestamp:
          (contact.lastAdvert?.millisecondsSinceEpoch ?? 0) ~/ 1000,
      latE6: contact.latE6 ?? 0,
      lonE6: contact.lonE6 ?? 0,
      lastmod: contact.lastmod,
    );
  }

  int _typeByte(ContactType type) => switch (type) {
    ContactType.chat => 1,
    ContactType.repeater => 2,
    ContactType.roomServer => 3,
    ContactType.sensor => 4,
    ContactType.unknown => 0,
  };

  /// Sends a trace along [contact]'s known out-path and waits for the matching
  /// `TRACE_DATA` push, within the timeout the radio suggested in `SENT`.
  Future<TraceReceived> tracePath(ContactView contact) async {
    if (contact.pathUnknown || contact.hopCount == 0) {
      throw StateError('No known path to trace');
    }
    final random = Random.secure();
    final tag = random.nextInt(0x100000000);
    final authCode = random.nextInt(0x100000000);
    final flags = (contact.pathHashSize - 1) & 0x03;
    final completer = Completer<TraceReceived>();
    late StreamSubscription<RadioEvent> subscription;
    subscription = _events.stream.listen((RadioEvent event) {
      if (event is TraceReceived &&
          event.data.tag == tag &&
          !completer.isCompleted) {
        completer.complete(event);
      }
    });
    try {
      final sent = await _requireClient().sendTracePath(
        tag: tag,
        authCode: authCode,
        flags: flags,
        path: bytesFromHex(contact.outPathHex),
      );
      // The radio suggested this timeout in its SENT response; the app does
      // not invent one. A radio that reports none (0) gets no local timer:
      // wait for the trace push or the link closing, never an invented limit.
      final timeout = sent.estimatedTimeoutMs;
      if (timeout <= 0) {
        return await completer.future;
      }
      return await completer.future.timeout(Duration(milliseconds: timeout));
    } finally {
      unawaited(subscription.cancel());
    }
  }

  /// Writes a path-discovery result back onto the contact. The firmware
  /// intercepts the response and does not update the contact itself
  /// (`MyMesh.cpp:766-795`); the client applies it with ADD_UPDATE_CONTACT.
  Future<void> applyDiscoveredPath(
    ContactView contact,
    PathDiscoveryResponse response,
  ) => updateContact(
    contactFrameFor(
      contact,
      outPathLen: response.outPathLength,
      outPathHex: hexOf(response.outPath),
    ),
  );

  Future<void> resetContactPath(List<int> pubkey) async {
    await _requireClient().resetPath(pubkey);
    await refreshContacts(full: true);
  }

  Future<void> removeContact(List<int> pubkey) async {
    await _requireClient().removeContact(pubkey);
    // The contact is gone: anything still holding a login to its key must not
    // keep the CLI/room unlocked or its transcript log-off state.
    void dropLogin() {
      if (pubkey.length < 6) return;
      final prefix = hexOf(pubkey.sublist(0, 6));
      _loggedIn.removeWhere((String key) => key.startsWith(prefix));
    }

    dropLogin();
    try {
      await refreshContacts(full: true);
    } finally {
      // A refresh that fails, or a radio that has not processed the removal
      // yet, must not leave the removed node's login behind.
      dropLogin();
      model.touch();
    }
  }

  Future<void> addUpdateContact(Contact contact) async {
    await _requireClient().addUpdateContact(contact, includeLastmod: false);
    await refreshContacts(full: true);
  }

  /// Adds a heard snapshot that is not in the radio's contacts.
  ///
  /// The radio must acknowledge `CMD_ADD_UPDATE_CONTACT`, and the contact must
  /// then come back from `CMD_GET_CONTACTS` with the same full public key.
  /// Returns false when the write was acknowledged but the contact is not in
  /// the radio's table afterwards; the heard row stays unsaved.
  Future<bool> addHeardNodeToContacts(HeardNode node) async {
    final radioId = _heardRadioId();
    if (radioId == null || node.radioId.toLowerCase() != radioId) {
      throw StateError('This heard record belongs to another radio');
    }
    if (!node.canAddToContacts) {
      throw StateError('This heard record has no complete advert snapshot');
    }
    final client = _requireClient();
    final path = <int>[
      ...bytesFromHex(node.outPathHex),
      ...List<int>.filled(64, 0),
    ].sublist(0, 64);
    final contact = Contact(
      pubkey: Uint8List.fromList(bytesFromHex(node.publicKeyHex)),
      type: _typeByte(node.type),
      flags: 0,
      outPathLen: node.outPathLen,
      outPath: Uint8List.fromList(path),
      name: node.name,
      lastAdvertTimestamp: node.advertTimestamp,
      latE6: node.latE6 ?? 0,
      lonE6: node.lonE6 ?? 0,
      lastmod: 0,
    );
    await client.addUpdateContact(contact, includeLastmod: false);
    await refreshContacts(full: true);
    return model.contactByPublicKey(node.publicKeyHex) != null;
  }

  Future<void> shareContact(List<int> pubkey) =>
      _requireClient().shareContact(pubkey);

  Future<List<int>> exportContact(List<int> pubkey) =>
      _requireClient().exportContact(pubkey: pubkey);

  Future<void> importContact(List<int> packet) =>
      _requireClient().importContact(packet);

  Future<AdvertPath> getAdvertPath(List<int> pubkey) =>
      _requireClient().getAdvertPath(pubkey);

  /// Peer telemetry is answered later by a `TelemetryReceived` event.
  Future<SentInfo> requestTelemetry(List<int> pubkey) =>
      _requireClient().requestTelemetry(pubkey);

  Future<void> requestSelfTelemetry() =>
      _requireClient().requestSelfTelemetry();

  Future<SentInfo> discoverPath(List<int> pubkey) =>
      _requireClient().sendPathDiscoveryReq(pubkey);

  Future<SentInfo> requestStatus(List<int> pubkey) =>
      _requireClient().sendStatusReq(pubkey);

  Future<SentInfo> login({
    required List<int> pubkey,
    required String password,
  }) => _requireClient().sendLogin(pubkey: pubkey, password: password);

  Future<void> logout(List<int> pubkey) async {
    await _requireClient().logout(pubkey);
    // The radio addresses a contact by its 6-byte prefix; drop the full-key
    // entry it identifies (the lookup matches by full-key length).
    if (pubkey.length >= 6) {
      final prefix = hexOf(pubkey.sublist(0, 6));
      _loggedIn.removeWhere((String key) => key.startsWith(prefix));
    }
    model.touch();
  }

  Future<SentInfo> sendBinaryRequest({
    required List<int> pubkey,
    required List<int> data,
  }) => _requireClient().sendBinaryReq(pubkey: pubkey, data: data);

  Future<SentInfo> sendAnonymousRequest({
    required List<int> pubkey,
    required List<int> data,
  }) => _requireClient().sendAnonReq(pubkey: pubkey, data: data);

  /// Sends a CLI command to a repeater, sensor or room server through
  /// `TXT_TYPE_CLI_COMMAND` (3). The firmware accepts text from an admin
  /// client only (`examples/simple_repeater/MyMesh.cpp:829-886`). Replies
  /// arrive as contact messages with `TXT_TYPE_CLI_DATA` (1) and are stored in
  /// the separate `cli:<contact id>` transcript.
  Future<SentInfo> sendRemoteCommand({
    required List<int> pubkey,
    required String command,
  }) {
    if (pubkey.length < 6) {
      throw ArgumentError.value(pubkey.length, 'pubkey', 'needs 6 bytes');
    }
    return _requireClient().sendText(
      pubkeyPrefix: pubkey.sublist(0, 6),
      text: command,
      timestamp: DateTime.now().millisecondsSinceEpoch ~/ 1000,
      txtType: 3,
    );
  }

  Future<void> _acceptTail = Future<void>.value();

  /// Preserve submission order even if the first database write stalls.
  /// A failed draft reports to its own caller and releases the next draft.
  Future<T> _acceptInOrder<T>(Future<T> Function() write) {
    final result = _acceptTail.then((_) => write());
    _acceptTail = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  /// Accept locally before clearing the composer. Transmission is independent.
  Future<ChatMessageView> enqueueMessage(String threadKey, String text) =>
      _acceptInOrder(() async {
        final message = model.composeMessage(threadKey, text);
        final generation = _historyGeneration;
        final inserted = await store?.insertMessage(threadKey, message);
        if (inserted == false) throw StateError('Message was not saved');
        if (generation != _historyGeneration) return message;
        if (model.messageById(message.id) == null) {
          model.publishMessage(threadKey, message);
          if (model.connection == RadioConnection.connected) {
            unawaited(
              send(threadKey: threadKey, text: text, messageId: message.id),
            );
          }
        }
        return message;
      });

  /// Persist the whole draft before handing numbered parts to the radio.
  /// Each is a normal message with its own ACK, timeout and retry state.
  Future<void> enqueueMultipart(String threadKey, List<String> parts) =>
      _acceptInOrder(() async {
        if (parts.length < 2 ||
            !(threadKey.startsWith('contact:') ||
                threadKey.startsWith('channel:'))) {
          throw ArgumentError('Expected multiple chat messages');
        }
        final history = _historyGeneration;
        final batch = model.composeMessage(threadKey, parts.first).id;
        final messages = [
          for (final (index, part) in parts.indexed)
            model.composeMessage(
              threadKey,
              part,
              clientId: '$batch/${index.toString().padLeft(8, "0")}',
            ),
        ];
        await store?.insertMultipart(threadKey, messages);
        if (history != _historyGeneration) return;
        final pending = messages
            .where((m) => model.messageById(m.id) == null)
            .toList();
        if (pending.isEmpty) return;
        model.publishParts(threadKey, pending);
        if (model.connection == RadioConnection.connected) {
          for (final message in pending) {
            _outbox[message.id] = (threadKey, message);
          }
          unawaited(_pumpOutbox());
        }
      });

  /// Clears one conversation's history from the model and the store. The
  /// radio holds no history, so there is nothing to tell it.
  Future<void> clearThread(String threadKey) async {
    final removed = model.messagesFor(threadKey).map((m) => m.id).toSet();
    await store?.clearThread(threadKey);
    for (final id in removed) {
      _timeouts.remove(id)?.cancel();
    }
    for (final id in removed) {
      _forgetAck(id);
    }
    model.clearThread(threadKey, removed: removed);
    _outbox.removeWhere((key, _) => removed.contains(key));
    unawaited(_pumpOutbox());
    if (model.unreadFor(threadKey) == 0)
      unawaited(ChatNotifications.cancel(threadKey));
  }

  /// Clears all message history locally and invalidates timers, ACK mappings
  /// and sends that were in flight when the clear happened. Contacts,
  /// channels, mutes and app settings stay intact.
  Future<void> clearAllHistory() async {
    // Keep tracking live while SQLite commits. A failed transaction must
    // not prevent existing messages from receiving their ACK or timeout.
    final keys = model.threadKeys.toSet();
    await store?.clearAllHistory();
    _historyGeneration++;
    for (final timer in _timeouts.values) {
      timer.cancel();
    }
    _timeouts.clear();
    _ackByMessage.clear();
    _ambiguousTags.clear();
    _resetOutbox();
    model.clearAllHistory();
    for (final key in keys) {
      unawaited(ChatNotifications.cancel(key));
    }
  }

  /// Clears the heard-device history stored for this radio. Contacts,
  /// messages and settings are untouched. Radio-retained rows are seeded
  /// again from the radio's contact table on the next contact sync; app
  /// observations stay gone until another advert is accepted.
  Future<void> clearHeardDevices() async {
    final radioId = _heardRadioId();
    if (radioId != null) await store?.clearHeardNodes(radioId);
    model.clearHeardNodes();
  }

  /// Visible for tests: confirms no timer or ACK map survived a clear.
  int get pendingSendTrackingCountForTesting =>
      _timeouts.length + _ackByMessage.length;

  Future<void> setThreadMuted(String threadKey, bool muted) async {
    model.setMuted(threadKey, muted);
    await _persistNotificationState();
  }

  /// Sets a channel thread's local notification mode and persists both
  /// preference sets together. Nothing is sent to the radio.
  Future<void> setThreadNotificationMode(
    String threadKey,
    ChannelNotificationMode mode,
  ) async {
    model.setNotificationMode(threadKey, mode);
    await _persistNotificationState();
  }

  /// One transaction writes both preference rows, so an interrupted save
  /// cannot leave a channel both muted and mentions-only.
  Future<void> _persistNotificationState() async {
    await store?.saveThreadNotificationState(
      mutedThreads: model.mutedThreads,
      mentionsOnlyThreads: model.mentionsOnlyThreads,
    );
  }

  Future<void> setChatTextSize(ChatTextSize size) async {
    model.setChatTextSize(size);
    await store?.saveChatTextSize(size);
  }

  Future<void> setDeliveryStatusDisplay(DeliveryStatusDisplay display) async {
    model.setDeliveryStatusDisplay(display);
    await store?.saveDeliveryStatusDisplay(display);
  }

  /// Applies and persists the main-tab toolbar selection/order.
  Future<void> setToolbarConfig(ToolbarConfig config) async {
    model.setToolbarConfig(config);
    await store?.saveToolbarConfig(config);
  }

  /// Applies and persists the app theme mode (ADR-0007).
  Future<void> setThemeMode(AppThemeMode mode) async {
    model.setThemeMode(mode);
    await store?.saveThemeMode(mode);
  }

  /// Applies and persists the curated accent choice (ADR-0007).
  Future<void> setAccent(MeshbaseAccent accent) async {
    model.setAccent(accent);
    await store?.saveAccent(accent);
  }

  /// Persists the guided-onboarding stage. This is app metadata only and
  /// never sends a radio command.
  Future<void> setOnboardingStage(OnboardingStage stage) async {
    final current = model.onboarding;
    if (current.isDone) return;
    final next = current.atStage(stage);
    if (next == current) return;
    await store?.saveOnboarding(next);
    model.setOnboarding(next);
  }

  /// Marks the guided flow finished. App metadata only; no radio write.
  Future<void> completeOnboarding() async {
    const next = OnboardingState.completedState;
    if (model.onboarding == next) return;
    await store?.saveOnboarding(next);
    model.setOnboarding(next);
  }

  /// Explicit Skip: persist "skipped" and send nothing to the radio.
  Future<void> skipOnboarding() async {
    final current = model.onboarding;
    if (current.isDone) return;
    final next = current.skip();
    await store?.saveOnboarding(next);
    model.setOnboarding(next);
  }

  /// Reads every channel slot the radio reports, including empty ones.
  ///
  /// A failed slot read stays `null` (unknown), so callers can never mistake
  /// an unreadable slot for an empty one. `DEVICE_INFO` supplies the count
  /// (1, 8 or 40 depending on the firmware build).
  Future<List<ChannelInfo?>> readChannelSlots() async {
    final device = model.device;
    if (device == null) throw StateError('No radio connected');
    final client = _requireClient();
    final slots = <ChannelInfo?>[];
    for (var i = 0; i < device.channelSlots; i++) {
      try {
        slots.add(await client.getChannel(i));
      } on Object {
        slots.add(null);
      }
    }
    return slots;
  }

  /// Applies an offline starter preset and reports only what the radio's
  /// read-back supports.
  ///
  /// Order: `CMD_SET_RADIO_PARAMS` (keeps the radio's current repeat flag),
  /// read back and compare, then optional `CMD_SET_PATH_HASH_MODE` only when
  /// the firmware reports code 10+ (`supports(10)`), read back and compare.
  /// A failed write is never retried; one read-only refresh is used to learn
  /// whether a timeout/error actually changed the radio. The firmware has no
  /// transaction or rollback (`MyMesh.cpp:1415-1450`, `1495-1503`), so
  /// outcomes are partial where the parameters applied but the hash did not.
  Future<RadioPresetApplyOutcome> applyRadioPreset(RadioPreset preset) async {
    final before = model.device;
    if (before == null) throw StateError('No radio connected');
    final client = _requireClient();
    try {
      await client.setRadioParams(
        freqKhz: preset.freqKhz,
        bandwidthHz: preset.bwHz,
        spreadingFactor: preset.sf,
        codingRate: preset.cr,
        repeat: before.repeat,
      );
    } on Object {
      // The write may have applied without its response arriving. Fall
      // through to a read-only refresh; never re-send the command.
    }
    final verified = await _refreshAndCheckPreset(preset);
    if (verified == null) return RadioPresetApplyOutcome.parametersUnconfirmed;
    if (!verified) return RadioPresetApplyOutcome.parametersMismatch;
    final wantedMode = preset.pathHashMode;
    if (wantedMode == null) return RadioPresetApplyOutcome.applied;
    final current = model.device;
    if (current == null) return RadioPresetApplyOutcome.parametersUnconfirmed;
    if (!current.supports(10)) {
      return RadioPresetApplyOutcome.pathHashUnsupported;
    }
    if (current.pathHashMode != wantedMode) {
      try {
        await client.setPathHashMode(wantedMode);
      } on Object {
        // Refresh below; no retry of the write.
      }
    }
    try {
      await refreshSelf();
    } on Object {
      return RadioPresetApplyOutcome.pathHashUnconfirmed;
    }
    return model.device?.pathHashMode == wantedMode
        ? RadioPresetApplyOutcome.applied
        : RadioPresetApplyOutcome.pathHashUnconfirmed;
  }

  /// One read-only read-back after a preset write. Null means the refresh
  /// failed, so the radio's actual state is unknown.
  Future<bool?> _refreshAndCheckPreset(RadioPreset preset) async {
    try {
      await refreshSelf();
    } on Object {
      return null;
    }
    final device = model.device;
    if (device == null) return null;
    return device.freqKhz == preset.freqKhz &&
        device.bwHz == preset.bwHz &&
        device.sf == preset.sf &&
        device.cr == preset.cr;
  }

  Future<SavedMapState?> loadMapState() async => store?.loadMapState();

  Future<void> saveMapState(SavedMapState state) async {
    await store?.saveMapState(state);
  }

  Future<String?> loadContactsSort() async => store?.loadContactsSort();

  Future<void> saveContactsSort(String value) async {
    await store?.saveContactsSort(value);
  }

  /// Loads the next older page of [threadKey] into the model. Returns how
  /// many messages were added so the caller can hide its pager at the start.
  Future<int> loadOlderMessages(String threadKey, {int limit = 200}) async {
    final store = this.store;
    final generation = _historyGeneration;
    final current = model.messagesFor(threadKey);
    if (store == null || current.isEmpty) return 0;
    final older = await store.loadOlderMessages(
      threadKey,
      current.first.id,
      limit: limit,
    );
    if (generation != _historyGeneration) return 0;
    if (older.isEmpty) return 0;
    model.prependMessages(threadKey, older);
    return older.length;
  }

  String? replyIdentity(String key) {
    final radio = model.device;
    if (radio == null || !key.startsWith('contact:')) return null;
    final contact = model.contactById(key.substring('contact:'.length));
    if (contact == null || contact.type != ContactType.chat) return null;
    return '${radio.publicKeyHex}:${contact.publicKeyHex}';
  }

  Future<bool> quickReply(String thread, String identity, String text) async {
    final body = text.trim();
    if (ChatNotifications.hidePreviews ||
        identity != replyIdentity(thread) ||
        model.isMuted(thread) ||
        body.isEmpty ||
        utf8.encode(body).length > maxDirectTextBytes ||
        body.contains('\x00'))
      return false;
    try {
      await enqueueMessage(thread, body);
      return true;
    } on Object {
      return false;
    }
  }

  /// A local notification for a newly drained inbound message. CLI data and
  /// channel-data frames are admin/diagnostic traffic, not conversations, and
  /// the open thread is already visible, so neither notifies.
  void _notifyInbound(
    String threadKey,
    ReceivedMessage message,
    ChatMessageView view,
  ) {
    if ((model.appActive && model.activeThread == threadKey) ||
        model.isMuted(threadKey)) {
      return;
    }
    // Mentions only is a local, spoofable text filter on the channel body
    // after `_splitSender` (view.text), never on the claimed sender name.
    // It changes whether this notification is shown, not unread accounting.
    if (threadKey.startsWith('channel:') &&
        model.notificationModeFor(threadKey) ==
            ChannelNotificationMode.mentionsOnly &&
        !channelBodyMentionsLocalNode(
          view.text,
          model.device?.nodeName ?? '',
        )) {
      return;
    }
    final preview = Reaction.preview(
      view,
      channel: threadKey.startsWith('channel:'),
    );
    final body = switch (message) {
      ContactMessage m when m.textType == 1 || m.textType == 3 => null,
      ChannelDataMessage() => null,
      _ =>
        view.senderName == null
            ? preview
            : '${model.channelSenderLabel(view.senderName!)}: $preview',
    };
    if (body == null || body.isEmpty) return;
    final channel = threadKey.startsWith('channel:')
        ? model.channelById(threadKey.substring('channel:'.length))
        : null;
    if (!alertRules.allows(
      threadKey,
      DateTime.now(),
      channelScope: channel == null
          ? null
          : AlertRules.scope(channel.key, channel.name, channel.hash),
      channelText: threadKey.startsWith('channel:') ? view.text : null,
      peer: threadKey.startsWith('contact:')
          ? model
                .contactById(threadKey.substring('contact:'.length))
                ?.publicKeyHex
          : null,
    ))
      return;
    final title = model.displayTitleFor(threadKey);
    final notify = onInboundNotification;
    if (notify != null) {
      notify(threadKey, title, body);
    } else {
      unawaited(
        ChatNotifications.show(
          threadKey: threadKey,
          title: title,
          body: body,
          replyIdentity: replyIdentity(threadKey),
        ),
      );
    }
  }

  /// Writes one channel slot and updates the model/store with what the radio
  /// read back. An empty name clears the slot.
  Future<void> saveChannel({
    required int index,
    required String name,
    required List<int> secret,
    bool onlyIfEmpty = false,
  }) async {
    final client = _requireClient();
    ChannelInfo? before;
    try {
      before = await client.getChannel(index);
    } on Object {
      // A new slot has no old channel to compare with.
    }
    if (onlyIfEmpty &&
        (before == null ||
            before.index != index ||
            before.name.isNotEmpty ||
            !identical(client, _client))) {
      throw StateError(strings.channelQrUnread);
    }
    await client.setChannel(index: index, name: name, secret: secret);
    final info = await client.getChannel(index);
    if (info.name.isEmpty) {
      model.removeChannel('$index');
      await clearThread('channel:$index');
    } else {
      final secretChanged =
          before != null &&
          before.name.isNotEmpty &&
          !_sameBytes(before.secret, info.secret);
      if (secretChanged) {
        // The firmware's one-byte channel hash can collide; compare the full
        // secret so a new key never inherits the old channel's history.
        await clearThread('channel:$index');
      }
      model.putChannel(
        ChatChannelView(id: '${info.index}', name: info.name, hash: info.hash),
      );
    }
    await store?.replaceChannels(model.channels);
  }

  /// Reconciles one channel slot that was already read back from the radio
  /// into the app model and store. Sends no radio command.
  ///
  /// Used after [saveChannel]'s own response/read-back timed out but a later
  /// read showed the write did apply: without this, the radio would hold
  /// Public while Chats (the app's copy) still lacked it.
  Future<void> reconcileObservedChannel(ChannelInfo info) async {
    final key = '${info.index}';
    if (info.name.isEmpty) {
      model.removeChannel(key);
      await store?.replaceChannels(model.channels);
      return;
    }
    final existing = model.channelById(key);
    if (existing != null && existing.hash != info.hash) {
      // The firmware's one-byte hash can collide; a changed slot must not keep
      // the previous channel's thread. [saveChannel] compares the full secret
      // before clearing; this observation only has the slot's reported hash.
      await clearThread('channel:$key');
    }
    model.putChannel(
      ChatChannelView(id: key, name: info.name, hash: info.hash),
    );
    await store?.replaceChannels(model.channels);
  }

  static bool _sameBytes(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  Future<ChannelInfo> channelInfo(int index) =>
      _requireClient().getChannel(index);

  /// Remembers the BLE address/name of the radio for the next launch.
  Future<void> rememberRadio({required String id, required String name}) async {
    _radioId = id;
    await store?.saveLastRadio(id: id, name: name);
  }

  Future<({String id, String name})?> rememberedRadio() async {
    return store?.loadLastRadio();
  }

  Future<void> _onLinkLost(MeshcoreSession session, int generation) async {
    // Only the session this controller currently holds may report the link
    // lost. A callback from an earlier attach is inert even when it runs
    // after a newer attach has begun and bumped the generation.
    if (!identical(_session, session) ||
        _manualDisconnect ||
        generation != _linkGeneration) {
      return;
    }
    history.add(LinkEvent.lost);
    _lostAlert?.cancel();
    if (alertRules.enabled.contains('lost'))
      _lostAlert = Timer(Duration(minutes: alertRules.disconnect), () {
        if (!isConnected && !_manualDisconnect)
          unawaited(
            alertRules.alert(
              'lost',
              'radio',
              strings.radioControllerRadioDisconnected,
              strings.radioControllerOpenMeshbaseToCheckYourConnection,
            ),
          );
      });
    // The session has already failed its waiters. Retire this link now, before
    // any await yields, so a clock read from the lost radio is never accepted
    // even if the next reconnect reuses the same generation number.
    _linkGeneration++;
    model.setLinkGeneration(_linkGeneration);
    _session = null;
    _client = null;
    _transport = null;
    model.radioLink = null;
    await _pushSubscription?.cancel();
    _pushSubscription = null;
    await _errorSubscription?.cancel();
    _errorSubscription = null;
    for (final timer in _timeouts.values) {
      timer.cancel();
    }
    _timeouts.clear();
    _ackByMessage.clear();
    _ambiguousTags.clear();
    _resetOutbox();
    _loggedIn.clear();
    loraScan.abort(strings.loraScanInterrupted);
    final canReconnect =
        !_manualDisconnect &&
        reconnect != null &&
        (_radioId != null || await store?.loadLastRadio() != null);
    if (canReconnect) {
      unawaited(
        LinkService.start(
          _linkLabel(),
          status: strings.linkStatusReconnectingTo(_linkLabel()),
        ),
      );
    } else {
      unawaited(LinkService.stop());
    }
    _session = null;
    _client = null;
    _transport = null;
    model.radioLink = null;
    model.setConnection(RadioConnection.disconnected);
    await _failUnconfirmedSends();
    await session.close();
    await _scheduleReconnect();
  }

  /// A direct frame marked `sent` has no delivery proof yet. Once the link is
  /// gone no ACK can arrive, so leave that message unconfirmed (and retryable)
  /// instead of showing a hopeful tick forever.
  ///
  /// Channel and CLI sends never expect `PUSH_CODE_SEND_CONFIRMED`
  /// (`MyMesh.cpp` CMD_SEND_CHANNEL_TXT_MSG / CMD_SEND_TXT_MSG CLI branches).
  /// Their `sent` state only means the radio accepted the frame, so a
  /// disconnect must not rewrite them as `Not sent`.
  Future<void> _failUnconfirmedSends({bool persist = true}) async {
    for (final threadKey in model.threadKeys) {
      for (final message in model.messagesFor(threadKey)) {
        if (!message.isOutbound ||
            !(message.status == MessageStatus.sending ||
                (threadKey.startsWith('contact:') &&
                    message.status == MessageStatus.sent))) {
          continue;
        }
        model.updateMessageStatus(message.id, MessageStatus.unconfirmed);
        if (persist) {
          await store?.updateMessageStatus(
            message.id,
            MessageStatus.unconfirmed,
          );
        }
      }
    }
  }

  Future<void> _scheduleReconnect() async {
    if (_manualDisconnect || reconnect == null) return;
    _radioId ??= (await store?.loadLastRadio())?.id;
    if (_radioId == null) return;
    if (_reconnectTimer != null || _reconnecting) return;
    final delay =
        reconnectDelay?.call(_reconnectAttempt) ??
        Duration(seconds: min(30, 1 << min(_reconnectAttempt, 4)));
    if (delay.inSeconds > 0) {
      _reconnectCountdown?.cancel();
      model.setReconnectSeconds(delay.inSeconds);
      _reconnectCountdown = Timer.periodic(const Duration(seconds: 1), (
        Timer timer,
      ) {
        final left = (model.reconnectSeconds ?? 1) - 1;
        if (left <= 0) {
          timer.cancel();
          _reconnectCountdown = null;
          model.setReconnectSeconds(null);
        } else {
          model.setReconnectSeconds(left);
        }
      });
    }
    _reconnectTimer = Timer(delay, () {
      _reconnectTimer = null;
      _reconnectCountdown?.cancel();
      _reconnectCountdown = null;
      model.setReconnectSeconds(null);
      unawaited(_attemptReconnect());
    });
  }

  /// Skips the remaining backoff and tries the last radio immediately.
  Future<void> reconnectNow() async {
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _reconnectCountdown?.cancel();
    _reconnectCountdown = null;
    model.setReconnectSeconds(null);
    if (isConnected || _reconnecting) return;
    await _attemptReconnect();
  }

  Future<void> _attemptReconnect() async {
    final connector = reconnect;
    final radioId = _radioId;
    if (_manualDisconnect || connector == null || radioId == null) return;
    if (isConnected) return;
    _reconnectCountdown?.cancel();
    _reconnectCountdown = null;
    model.setReconnectSeconds(null);
    history.add(LinkEvent.reconnect);
    _reconnecting = true;
    model.setConnection(RadioConnection.connecting);
    var failed = false;
    try {
      final connecting = connector(radioId);
      final transport = await connecting.timeout(
        reconnectTimeout,
        onTimeout: () {
          // `BleMeshcoreTransport.connect` can outlive our wait. The late
          // result has no owner, so close it rather than leaking the GATT
          // connection and its notification subscriptions.
          unawaited(
            connecting.then((MeshcoreTransport late) async {
              await late.close();
            }, onError: (Object _) {}),
          );
          throw TimeoutException('reconnect timed out');
        },
      );
      await attach(transport);
    } on Object {
      failed = true;
      history.add(LinkEvent.failed);
      _reconnectAttempt++;
    } finally {
      _reconnecting = false;
    }
    if (failed && !_manualDisconnect && !isConnected) {
      model.setConnection(RadioConnection.disconnected);
      await _scheduleReconnect();
    }
  }

  /// Re-sends direct messages that were persisted as `queued` but never
  /// accepted by the radio. Messages in `sent` state may already be on the air,
  /// so they are never replayed.
  Future<void> _resumeQueuedMessages() async {
    final generation = _historyGeneration;
    for (final threadKey in model.threadKeys) {
      if (generation != _historyGeneration) return;
      if (!threadKey.startsWith('contact:') &&
          !threadKey.startsWith('channel:')) {
        continue;
      }
      for (final message in model.messagesFor(threadKey)) {
        if (generation != _historyGeneration) return;
        if (!message.isOutbound || message.status != MessageStatus.queued) {
          continue;
        }
        _outbox[message.id] = (threadKey, message);
      }
    }
    await expirePending();
    await _pumpOutbox();
  }

  /// Sends a channel data datagram; flood unless a direct path is supplied.
  Future<void> sendChannelData({
    required int channelIndex,
    required int dataType,
    required List<int> payload,
    int pathLenEncoded = 0xFF,
    List<int> path = const <int>[],
  }) => _requireClient().sendChannelData(
    channelIndex: channelIndex,
    pathLenEncoded: pathLenEncoded,
    path: path,
    dataType: dataType,
    payload: payload,
  );

  String _contactId(Contact c) => hexOf(c.pubkey).substring(0, 12);

  static final RegExp _fullKeyHex = RegExp(r'^[0-9a-f]{64}$');

  /// Full 32-byte identity of the radio currently in the model, when known.
  /// Heard rows are scoped to it; without it nothing is recorded or seeded.
  String? _heardRadioId() {
    final raw = model.device?.publicKeyHex.toLowerCase();
    return raw != null && _fullKeyHex.hasMatch(raw) ? raw : null;
  }

  int _nowSeconds() => DateTime.now().millisecondsSinceEpoch ~/ 1000;

  HeardObservation _heardFromContact(
    ContactView contact, {
    required int observedAt,
    required bool appObserved,
    required bool radioRetained,
  }) {
    return HeardObservation(
      radioId: _heardRadioId() ?? '',
      publicKeyHex: contact.publicKeyHex,
      observedAt: observedAt,
      name: claimedAdvertName(contact),
      type: contact.type,
      advertTimestamp:
          (contact.lastAdvert?.millisecondsSinceEpoch ?? 0) ~/ 1000,
      lastmod: contact.lastmod,
      latE6: contact.latE6,
      lonE6: contact.lonE6,
      outPathLen: contact.outPathLen,
      outPathHex: contact.outPathHex,
      hasDetails: true,
      appObserved: appObserved,
      radioRetained: radioRetained,
    );
  }

  /// Coalesces one accepted advert observation into the durable store and the
  /// live model. A store failure is logged and the row is still kept in
  /// memory for this session, like a drained message that could not be saved.
  Future<void> _recordHeard(HeardObservation observation) async {
    final radioId = _heardRadioId();
    final publicKeyHex = observation.publicKeyHex.toLowerCase();
    if (radioId == null ||
        observation.radioId.toLowerCase() != radioId ||
        !_fullKeyHex.hasMatch(publicKeyHex)) {
      return;
    }
    final store = this.store;
    HeardNode? merged;
    if (store != null) {
      try {
        merged = await store.recordHeardObservation(observation);
      } on Object catch (error) {
        developer.log(
          'could not persist heard advert: $error',
          name: 'meshbase',
        );
      }
    }
    merged ??= mergeHeardObservation(
      model.heardNodeFor(publicKeyHex),
      observation,
    );
    // A different radio may have connected while the write was in flight.
    if (radioId != _heardRadioId()) return;
    model.putHeardNode(merged);
  }

  /// Seeds/refreshes radio-retained heard rows from the radio's contacts
  /// after the contact table was replaced. A store failure keeps the current
  /// model rows instead of blanking them.
  Future<void> _refreshHeardFromContacts(List<ContactView> contacts) async {
    final store = this.store;
    final radioId = _heardRadioId();
    if (store == null || radioId == null) return;
    try {
      final rows = await store.syncHeardFromContacts(
        radioPublicKeyHex: radioId,
        contacts: contacts,
        nowSeconds: _nowSeconds(),
      );
      if (radioId == _heardRadioId()) model.replaceHeardNodes(rows);
    } on Object catch (error) {
      developer.log(
        'could not refresh heard devices: $error',
        name: 'meshbase',
      );
    }
  }

  /// Handshake variant: [deviceView] is not in the model yet, so the radio
  /// identity comes from the freshly reported device.
  Future<List<HeardNode>> _seedHeardForHandshake(
    AppStore store,
    RadioDevice deviceView,
    List<ContactView> contacts,
  ) async {
    final radioId = deviceView.publicKeyHex.toLowerCase();
    if (!_fullKeyHex.hasMatch(radioId)) return const <HeardNode>[];
    try {
      return await store.syncHeardFromContacts(
        radioPublicKeyHex: radioId,
        contacts: contacts,
        nowSeconds: _nowSeconds(),
      );
    } on Object catch (error) {
      developer.log('could not seed heard devices: $error', name: 'meshbase');
      return const <HeardNode>[];
    }
  }

  ContactView _contactView(Contact c, {String? localName, String? advertName}) {
    final hex = hexOf(c.pubkey);
    final id = _contactId(c);
    var outPathLen = c.outPathLen;
    var outPathHex = '';
    if (!c.pathUnknown) {
      try {
        final count = encodedPathByteLength(c.outPathLen);
        outPathHex = hexOf(c.outPath.sublist(0, count));
      } on FormatException {
        // A malformed path from the radio is treated as unknown (flood) rather
        // than crashing the handshake or claiming a route that is not there.
        outPathLen = 0xFF;
        outPathHex = '';
      }
    }
    return ContactView(
      id: id,
      name: c.name.isEmpty ? id : c.name,
      type: _contactType(c.type),
      publicKeyHex: hex,
      lastAdvert: c.lastAdvertTimestamp == 0
          ? null
          : DateTime.fromMillisecondsSinceEpoch(c.lastAdvertTimestamp * 1000),
      flags: c.flags,
      outPathLen: outPathLen,
      outPathHex: outPathHex,
      lastmod: c.lastmod,
      latE6: c.latE6 == 0 && c.lonE6 == 0 ? null : c.latE6,
      lonE6: c.latE6 == 0 && c.lonE6 == 0 ? null : c.lonE6,
      localName: localName ?? '',
      advertName: advertName ?? c.name,
    );
  }

  /// Keeps the advert-derived node name separate from a manual contact-table
  /// rename. A changed radio name is treated as an external (advert) update;
  /// an unchanged name preserves the previous advert claim.
  String _advertNameFor(ContactView? prior, String radioName) {
    if (prior == null) return radioName;
    if (prior.name != radioName) return radioName;
    return prior.advertName.trim().isEmpty ? radioName : prior.advertName;
  }

  ContactType _contactType(int type) => switch (type) {
    0 => ContactType.unknown,
    1 => ContactType.chat,
    2 => ContactType.repeater,
    3 => ContactType.roomServer,
    4 => ContactType.sensor,
    _ => ContactType.unknown,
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
        final key = _contactThreadKey(contact?.id ?? hex, m.textType);
        (threads[key] ??= <ChatMessageView>[]).add(
          ChatMessageView(
            id: _inboundId(),
            text: m.text,
            isOutbound: false,
            time: _timeOf(m.timestamp),
            wireTimestamp: m.timestamp,
            txtType: m.textType,
            senderPrefix: m.senderPrefix == null
                ? null
                : hexOf(m.senderPrefix!),
            snr: m.snr,
            pathLength: decodeIncomingPathLength(m.pathLength),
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
        // Channel frames are unauthenticated group traffic: stored with
        // plain-text semantics (txtType 0) under the channel slot, never
        // routed by the peer-supplied text type or claimed sender name.
        (threads[key] ??= <ChatMessageView>[]).add(
          ChatMessageView(
            id: _inboundId(),
            text: parts.$2,
            isOutbound: false,
            senderName: parts.$1,
            time: _timeOf(m.timestamp),
            wireTimestamp: m.timestamp,
            txtType: 0,
            snr: m.snr,
            pathLength: decodeIncomingPathLength(m.pathLength),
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
        final key = 'channel:${channel.id}';
        (threads[key] ??= <ChatMessageView>[]).add(
          ChatMessageView(
            id: _inboundId(),
            text: '[data 0x${m.dataType.toRadixString(16)}] $hex',
            isOutbound: false,
            time: DateTime.now(),
            snr: m.snr,
            pathLength: decodeIncomingPathLength(m.pathLength),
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

  DateTime _timeOf(int unixSeconds) => messageTimeFromUnix(unixSeconds);

  /// Frames the session rejected never vanish silently. Log only type/length
  /// fields from the exception, never the payload or arbitrary transport text.
  void _onSessionError(Object error) {
    history.add(LinkEvent.error);
    developer.log(_describeSessionError(error), name: 'meshbase');
  }

  /// The log line for a rejected session event. Never includes payload bytes.
  String describeSessionError(Object error) => _describeSessionError(error);

  static String _describeSessionError(Object error) {
    final message = switch (error) {
      MalformedFrameException() =>
        'malformed frame: type '
            '${error.type == null ? '(none)' : '0x${error.type!.toRadixString(16)}'}, '
            'length ${error.length}',
      MeshcoreUnexpectedResponse() =>
        'unexpected frame: type 0x${error.frameType.toRadixString(16)}, '
            'command ${error.command < 0 ? '(none)' : '0x${error.command.toRadixString(16)}'}',
      _ =>
        // A transport error can carry arbitrary text; identify the error type
        // but never echo its message.
        'transport error: ${error.runtimeType}',
    };
    return message;
  }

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
    try {
      await _handlePush(frame, client);
    } on FormatException catch (error) {
      // One truncated or garbled push is dropped; it must not surface as an
      // unhandled asynchronous error or stop the remaining pushes from being
      // handled. Log only the frame type and length, never its payload.
      developer.log(
        'dropping malformed push: ${error.message}',
        name: 'meshbase',
      );
    }
  }

  MeshcoreClient? _draining;
  bool _checkAgain = false;

  /// Recover a missed queue notification when the app returns to the foreground.
  Future<void> refreshMessages() async {
    final client = _client;
    if (client == null || model.connection != RadioConnection.connected) return;
    if (identical(client, _draining)) {
      _checkAgain = true;
      return;
    }
    _draining = client;
    try {
      do {
        _checkAgain = false;
        await _readWaiting(client);
      } while (identical(client, _client) && _checkAgain);
    } finally {
      if (identical(client, _draining)) _draining = null;
    }
  }

  Future<void> _readWaiting(MeshcoreClient client) async {
    final generation = _historyGeneration;
    final messages = <ReceivedMessage>[];
    try {
      await client.drainInto(messages);
    } on Object catch (error) {
      // Retry on the next notification, resume or reconnect.
      developer.log('drain failed: $error', name: 'meshbase');
    }
    // The radio has already removed every one of these frames. A clear
    // that finished while the drain was awaiting owns the visible reset:
    // those frames are dropped, not persisted into erased history.
    if (generation != _historyGeneration || !identical(client, _client)) return;
    // Persist and show each in its own try so one store error cannot
    // drop the rest of the queue.
    for (final message in messages) {
      if (generation != _historyGeneration || !identical(client, _client))
        return;
      try {
        final (threadKey, view) = _toThreadMessage(message);
        // This phone's receipt time orders the conversation in the chat
        // list; view.time keeps the sender-supplied clock for display.
        final receivedAt = DateTime.now();
        if (store?.filterReason(threadKey, view, receivedAt)
            case final reason?) {
          await store?.hideInbound(threadKey, view, reason, receivedAt);
          continue;
        }
        // A clear may have finished while an earlier frame in this loop
        // awaited the store: never re-add a message it erased.
        if (generation != _historyGeneration || !identical(client, _client))
          return;
        model.addMessage(
          threadKey,
          view,
          unread: true,
          frameSenderPrefix: switch (message) {
            ContactMessage m => hexOf(m.pubkeyPrefix),
            _ => null,
          },
        );
        final inserted = await store?.insertMessage(
          threadKey,
          view,
          receivedAt: receivedAt,
        );
        // The clear may have finished while this insert was pending:
        // never touch read state or notify for a cleared message.
        if (generation != _historyGeneration || !identical(client, _client))
          return;
        if (inserted == false) {
          developer.log(
            'message ${view.id} was already stored',
            name: 'meshbase',
          );
        }
        if (model.appActive && model.activeThread == threadKey) {
          await _markThreadRead(threadKey);
          if (generation != _historyGeneration) {
            await store?.clearThreadReadState(threadKey);
            return;
          }
        }
        _notifyInbound(threadKey, message, view);
      } on Object catch (error) {
        developer.log('could not store a message: $error', name: 'meshbase');
      }
    }
  }

  Future<void> _handlePush(Frame frame, MeshcoreClient client) async {
    switch (frame.type) {
      case PushCode.messagesWaiting:
        await refreshMessages();
      case PushCode.sendConfirmed:
        final confirmed = parseSendConfirmed(frame);
        if (_ambiguousTags.contains(confirmed.ack)) break;
        final messageId = _ackByMessage.entries
            .where((entry) => entry.value == confirmed.ack)
            .firstOrNull
            ?.key;
        if (messageId != null) {
          _forgetAck(messageId);
          _timeouts.remove(messageId)?.cancel();
          // Only a direct send is entered into `_ackByMessage`, so this trip
          // time is stored only for a direct ACK matched by the radio.
          model.acknowledgeMessage(messageId, tripTimeMs: confirmed.tripTimeMs);
          unawaited(_pumpOutbox());
          await store?.acknowledgeMessage(
            messageId,
            tripTimeMs: confirmed.tripTimeMs,
          );
        }
      case PushCode.telemetryResponse:
        final response = parseTelemetryResponse(frame);
        final radio = _heardRadioId();
        final prefix = hexOf(response.pubkeyPrefix);
        final node = _contactKeyForPrefix(prefix, includeSelf: radio);
        final receipt = DateTime.now().millisecondsSinceEpoch;
        _emit(TelemetryReceived(response));
        if (radio != null && node != null) {
          try {
            await store?.recordTelemetry(radio, node, receipt, response.data);
          } on Object {
            // Do not interrupt a live response if local storage fails.
            developer.log('Unable to persist telemetry', name: 'meshbase');
          }
        }
      case PushCode.traceData:
        _emit(TraceReceived(parseTraceData(frame)));
      case PushCode.loginSuccess:
        final success = parseLoginSuccess(frame);
        // LOGIN_SUCCESS carries only the 6-byte prefix. Mark the node logged
        // in only when it identifies exactly one known full-key contact.
        final key = _contactKeyForPrefix(hexOf(success.pubkeyPrefix));
        if (key != null) _loggedIn.add(key);
        model.touch();
        _emit(LoginSucceeded(success));
      case PushCode.loginFail:
        final failure = parseLoginFail(frame);
        final key = _contactKeyForPrefix(hexOf(failure.pubkeyPrefix));
        if (key != null) _loggedIn.remove(key);
        model.touch();
        _emit(LoginFailed(failure));
      case PushCode.statusResponse:
        _emit(StatusReceived(parseStatusResponse(frame)));
      case PushCode.binaryResponse:
        _emit(BinaryReceived(parseBinaryResponse(frame)));
      case PushCode.pathDiscoveryResponse:
        _emit(PathDiscovered(parsePathDiscoveryResponse(frame)));
      case PushCode.rawData:
        _emit(RawDataReceived(parseRawDataPush(frame)));
      case PushCode.controlData:
        final push = parseControlDataPush(frame);
        final selfHex = model.device?.publicKeyHex ?? '';
        loraScan.handleControlData(
          push,
          selfPublicKey: selfHex.isEmpty ? null : bytesFromHex(selfHex),
        );
        _emit(ControlDataReceived(push));
      case PushCode.logRxData:
        _emit(LogRxReceived(parseLogRxData(frame)));
      case PushCode.advert:
        final pubkey = parsePubkeyPush(frame);
        final pubkeyHex = hexOf(pubkey);
        final observedAt = _nowSeconds();
        _emit(AdvertReceived(pubkey, isNew: false));
        unawaited(
          _advertAlert(client, pubkeyHex, model.contactByPublicKey(pubkeyHex)),
        );
        // Persist the observation before the lookup: the radio has already
        // accepted this advert, so a failed or missing contact read must not
        // lose the fact that it was heard.
        await _recordHeard(
          HeardObservation.advertSeen(
            radioId: _heardRadioId() ?? '',
            publicKeyHex: pubkeyHex,
            observedAt: observedAt,
          ),
        );
        await _refreshContactQuietly(
          client,
          pubkey,
          advertObservedAt: observedAt,
        );
      case PushCode.newAdvert:
        // NEW_ADVERT carries the whole contact frame (MyMesh.cpp
        // onDiscoveredContact) because the radio did NOT store the node.
        // Keep it as an unsaved heard snapshot: it is not a radio contact, so
        // no chat, telemetry or path tool may be offered for it until the user
        // explicitly adds it and the radio confirms the contact.
        final contact = parseContact(frame);
        final view = _contactView(contact);
        await _recordHeard(
          _heardFromContact(
            view,
            observedAt: _nowSeconds(),
            appObserved: true,
            radioRetained: false,
          ),
        );
        _emit(AdvertReceived(contact.pubkey, isNew: true));
        unawaited(_advertAlert(client, view.publicKeyHex, view));
      case PushCode.pathUpdated:
        final pubkey = parsePubkeyPush(frame);
        _emit(PathUpdated(pubkey));
        await _refreshContactQuietly(client, pubkey);
      case PushCode.contactDeleted:
        _emit(ContactDeleted(parsePubkeyPush(frame)));
        await _refreshContactsQuietly(client);
      case PushCode.contactsFull:
        _emit(const ContactsFull());
      default:
        break;
    }
  }

  /// CLI data (1) and CLI command (3) frames belong to the node's CLI
  /// transcript; plain and signed plain text belongs to its chat thread.
  String _contactThreadKey(String contactId, int textType) =>
      textType == 1 || textType == 3 ? 'cli:$contactId' : 'contact:$contactId';

  Future<void> _refreshContactsQuietly(MeshcoreClient client) async {
    try {
      final contacts = await client.getContacts();
      final priorById = <String, ContactView>{
        for (final contact in model.contacts) contact.id: contact,
      };
      final views = contacts.map((Contact c) {
        final prior = priorById[_contactId(c)];
        return _contactView(
          c,
          localName: prior?.localName,
          advertName: _advertNameFor(prior, c.name),
        );
      }).toList();
      model.replaceContacts(views);
      await store?.replaceContacts(views);
      await _refreshHeardFromContacts(views);
    } on Object {
      // Keep the old contact list rather than blanking it on a hiccup.
    }
  }

  /// An advert, path or contact update names one node. Read that node only
  /// instead of downloading and rewriting the whole table for every advert.
  ///
  /// With [advertObservedAt] this is the follow-up to an ordinary ADVERT push:
  /// a successful read enriches the already-recorded observation (radio
  /// retained, app observed). Without it (path update, manual refresh) the
  /// contact only marks the heard row radio-retained.
  Future<ContactView?> _refreshContactQuietly(
    MeshcoreClient client,
    List<int> pubkey, {
    int? advertObservedAt,
  }) async {
    try {
      final contact = await client.getContactByKey(pubkey);
      final existing = model.contactById(_contactId(contact));
      final view = _contactView(
        contact,
        localName: existing?.localName,
        advertName: _advertNameFor(existing, contact.name),
      );
      model.putContact(view);
      await store?.upsertContact(view);
      if (advertObservedAt != null) {
        await _recordHeard(
          _heardFromContact(
            view,
            observedAt: advertObservedAt,
            appObserved: true,
            radioRetained: true,
          ),
        );
      } else if (view.lastAdvert != null) {
        await _recordHeard(
          _heardFromContact(
            view,
            observedAt: _nowSeconds(),
            appObserved: false,
            radioRetained: true,
          ),
        );
      }
      return view;
    } on Object {
      // Not stored on the radio (a heard advert) or a hiccup: keep what the
      // app already knows rather than blanking the contact list. The bare
      // observation recorded before this lookup stays in heard_nodes.
      return null;
    }
  }

  (String, ChatMessageView) _toThreadMessage(ReceivedMessage message) {
    switch (message) {
      case ContactMessage m:
        final hex = hexOf(m.pubkeyPrefix);
        return (
          _contactThreadKey(hex, m.textType),
          ChatMessageView(
            id: _inboundId(),
            text: m.text,
            isOutbound: false,
            time: _timeOf(m.timestamp),
            wireTimestamp: m.timestamp,
            txtType: m.textType,
            senderPrefix: m.senderPrefix == null
                ? null
                : hexOf(m.senderPrefix!),
            snr: m.snr,
            pathLength: decodeIncomingPathLength(m.pathLength),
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
        // Channel frames are unauthenticated group traffic: stored with
        // plain-text semantics (txtType 0) under the channel slot, never
        // routed by the peer-supplied text type or claimed sender name.
        return (
          'channel:$id',
          ChatMessageView(
            id: _inboundId(),
            text: parts.$2,
            isOutbound: false,
            senderName: parts.$1,
            time: _timeOf(m.timestamp),
            wireTimestamp: m.timestamp,
            txtType: 0,
            snr: m.snr,
            pathLength: decodeIncomingPathLength(m.pathLength),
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
        return (
          'channel:$id',
          ChatMessageView(
            id: _inboundId(),
            text: '[data 0x${m.dataType.toRadixString(16)}] $hex',
            isOutbound: false,
            time: DateTime.now(),
            snr: m.snr,
            pathLength: decodeIncomingPathLength(m.pathLength),
          ),
        );
    }
  }

  void Function()? onRulesChanged;
  AlertRules alertRules = AlertRules();
  Timer? _lostAlert;
  Future<void> saveAlertRules(AlertRules rules) async {
    await store?.saveAlertRules(rules.encode());
    activeRules = alertRules = rules;
    onRulesChanged?.call();
    if (!rules.enabled.contains('lost')) _lostAlert?.cancel();
  }

  Future<void> _advertAlert(
    MeshcoreClient client,
    String key,
    ContactView? contact,
  ) async {
    final radio = _heardRadioId();
    if (!identical(client, _client)) return;
    if (radio != null && store != null && key != radio) {
      try {
        final action = await store!.watchlist.claim(
          radio,
          key,
          DateTime.now(),
          alertRules,
        );
        if (!identical(client, _client) ||
            radio != _heardRadioId() ||
            action == WatchDecision.suppress)
          return;
        if (action == WatchDecision.notify) {
          if (alertRules.quiet(DateTime.now())) return;
          final label = contact?.displayName ?? model.heardNodeFor(key)?.name;
          await ChatNotifications.show(
            threadKey: NodeWatchlist.notificationId(radio),
            title: strings.radioControllerWatchlistAdvertReceived,
            body: ChatNotifications.hidePreviews
                ? strings.radioControllerPreviewHidden
                : label == null || label.trim().isEmpty
                ? key.substring(0, 12)
                : label,
          );
          return;
        }
      } on Object {
        // Local watch storage must not interrupt the radio or normal alerts.
        if (!identical(client, _client) || radio != _heardRadioId()) return;
      }
    }
    if (contact == null) return;
    final event = contact.favourite && alertRules.enabled.contains('favourite')
        ? 'favourite'
        : contact.type == ContactType.repeater &&
              alertRules.matchesRepeater(contact.publicKeyHex)
        ? 'repeater'
        : null;
    if (event != null)
      unawaited(
        alertRules.alert(
          event,
          contact.publicKeyHex,
          strings.radioControllerAdvertReceived,
          contact.displayName,
        ),
      );
  }

  OutboxPlan _plan = OutboxPlan();
  final outboxChanges = ValueNotifier<int>(0);
  bool _editing = false;
  bool get paused => _plan.paused;
  int get retryLimit => _plan.retryLimit;
  Future<void> setRetryLimit(int count) => _changePlan((plan, _) {
    plan.retryLimit = RangeError.checkValueInInterval(
      count,
      0,
      OutboxPlan.maxRetries,
    );
  });
  bool get editingOutbox => _editing;
  DateTime? expiresAt(String id) {
    final value = _plan.deadlines[id];
    return value == null ? null : DateTime.fromMillisecondsSinceEpoch(value);
  }

  Iterable<PendingSend> get outbound sync* {
    for (final thread in model.threadKeys) {
      if (thread.startsWith('cli:')) continue;
      for (final m in model.messagesFor(thread)) {
        if (m.isOutbound) yield (thread, m);
      }
    }
  }

  List<PendingSend> get waiting =>
      _plan.sorted(outbound.where((e) => e.$2.status == MessageStatus.queued));
  bool get waitingForAckSlot {
    final id = _ackSlots[_nextAck];
    return id != null && model.messageById(id)?.status == MessageStatus.sent;
  }

  bool awaitingAck(String id) => _ackByMessage.containsKey(id);

  Future<void> _readPlan(AppStore store) async {
    _plan = OutboxPlan.parse(await store.loadOutboxPlan());
    outboxChanges.value++;
  }

  Future<void> _changePlan(
    void Function(OutboxPlan, List<String>) apply,
  ) async {
    if (_editing) throw StateError('An outbox change is in progress');
    _editing = true;
    outboxChanges.value++;
    try {
      final ids = waiting.map((e) => e.$2.id).toList();
      final plan = OutboxPlan.parse(_plan.encode())
        ..prune({
          ...ids,
          for (final (_, m) in outbound)
            if (m.status == MessageStatus.sending) m.id,
        });
      apply(plan, ids);
      await store?.saveOutboxPlan(plan.encode());
      _plan = plan;
    } finally {
      _editing = false;
      outboxChanges.value++;
      unawaited(_pumpOutbox());
    }
  }

  Future<void> pauseOutbox(bool value) =>
      _changePlan((plan, _) => plan.paused = value);
  Future<void> moveFirst(String id) => _changePlan((plan, ids) {
    final batch = ids.where((v) => batchOf(v) == batchOf(id)).toList();
    plan.order
      ..clear()
      ..addAll(batch)
      ..addAll(ids.where((v) => batchOf(v) != batchOf(id)));
  });
  Future<void> setExpiry(String id, DateTime? deadline) async {
    await _changePlan((plan, ids) {
      for (final item in ids.where((v) => batchOf(v) == batchOf(id))) {
        if (deadline == null) {
          plan.deadlines.remove(item);
        } else {
          plan.deadlines[item] = deadline.millisecondsSinceEpoch;
        }
      }
    });
    await expirePending();
  }

  Future<void> expirePending() async {
    if (_plan.deadlines.isEmpty) return;
    final now = DateTime.now();
    for (final id in _plan.deadlines.keys.toList()) {
      if (_plan.expired(id, now)) await _retire(id, MessageStatus.expired);
    }
  }

  Future<void> cancelPending(String id, {bool remaining = false}) async {
    for (final (_, m) in waiting) {
      if (m.id == id || (remaining && batchOf(m.id) == batchOf(id)))
        await _retire(m.id, MessageStatus.cancelled);
    }
  }

  final _retiring = <String>{};
  Future<void> _retire(
    String id,
    MessageStatus state, {
    MessageStatus from = MessageStatus.queued,
  }) async {
    if (model.messageById(id)?.status != from || !_retiring.add(id)) return;
    try {
      await store?.updateMessageStatus(id, state);
      _outbox.remove(id);
      model.updateMessageStatus(id, state);
      if (state == MessageStatus.expired)
        unawaited(
          alertRules.alert(
            'expiry',
            'outbox',
            strings.radioControllerMessageExpired,
            strings.radioControllerQueuedTextExpiredBeforeItWas,
          ),
        );
    } finally {
      _retiring.remove(id);
    }
    unawaited(_pumpOutbox());
  }

  // A single drain owns radio acceptance. Other radio requests keep
  // using the session while the chat outbox waits for a free ACK slot.
  final _outbox = <String, (String, ChatMessageView)>{};
  Completer<void>? _outboxDrain;
  final _sendClock = SendClock();

  // Companion v1.19.0 MyMesh.h EXPECTED_ACK_TABLE_SIZE and MyMesh.cpp
  // CMD_SEND_TXT_MSG: each non-zero expected_ack advances a circular index.
  // Releasing a newer slot cannot make the oldest slot safe to overwrite.
  final _ackSlots = List<String?>.filled(8, null);
  int _nextAck = 0;

  void _resetOutbox() {
    _outbox.clear();
    _nextAck = 0;
    _ackSlots.fillRange(0, _ackSlots.length, null);
  }

  void _recordAckSlot(String messageId) {
    // A timed-out attempt can still receive a late ACK until its slot is
    // overwritten. A retry of the same message supersedes the old attempt.
    final expired = _ackSlots[_nextAck];
    if (expired != null) _forgetAck(expired);
    final prior = _ackSlots.indexOf(messageId);
    if (prior >= 0) _ackSlots[prior] = null;
    _ackSlots[_nextAck] = messageId;
    _nextAck = (_nextAck + 1) % _ackSlots.length;
  }

  Future<void> _pumpOutbox() async {
    if (_outbox.isEmpty || _client == null) return;
    final active = _outboxDrain;
    if (active != null) return active.future;
    final done = _outboxDrain = Completer<void>();
    try {
      while (_outbox.isNotEmpty && _client != null && !_editing) {
        final next = paused
            ? _outbox.values.where((e) => e.$1.startsWith('cli:')).firstOrNull
            : _plan.sorted(_outbox.values).first;
        if (next == null) return;
        final (threadKey, message) = next;
        final id = message.id;
        if (model.messageById(id)?.status != MessageStatus.queued) {
          _outbox.remove(id);
          continue;
        }
        if (_retiring.contains(id)) return;
        if (_plan.expired(id, DateTime.now())) {
          try {
            await _retire(id, MessageStatus.expired);
          } on Object catch (error) {
            _onSessionError(error);
            return;
          }
          continue;
        }
        final oldest = _ackSlots[_nextAck];
        if (threadKey.startsWith('contact:') &&
            oldest != null &&
            model.messageById(oldest)?.status == MessageStatus.sent) {
          // Do not block attach or the session. Confirmation, expiry or
          // clearing a conversation will restart the pump.
          return;
        }
        try {
          await _sendNow(
            threadKey: threadKey,
            text: message.text,
            messageId: id,
            attempt: message.attempt,
          );
        } on Object catch (error) {
          // A failed status update cannot strand the rest of the queue.
          _onSessionError(error);
          if (model.messageById(id)?.status == MessageStatus.queued) return;
        }
        if (model.messageById(id)?.status != MessageStatus.queued)
          _outbox.remove(id);
      }
    } finally {
      _outboxDrain = null;
      done.complete();
    }
  }

  @override
  Future<void> send({
    required String threadKey,
    required String text,
    required String messageId,
    int attempt = 0,
  }) async {
    final message = model.messageById(messageId);
    if (message == null || _client == null) return;
    _outbox[messageId] = (threadKey, message);
    await _pumpOutbox();
  }

  Future<void> _sendNow({
    required String threadKey,
    required String text,
    required String messageId,
    int attempt = 0,
  }) async {
    final busyRetries = _plan.refusals['$messageId:$attempt'] ?? 0;
    final client = _client;
    if (client == null) return;
    final generation = _historyGeneration;
    final link = _linkGeneration;
    final outgoing = model.messageById(messageId);
    if (outgoing == null) return;
    if (busyRetries > retryLimit) {
      model.updateMessageStatus(messageId, MessageStatus.rejected);
      await store?.updateMessageStatus(messageId, MessageStatus.rejected);
      return;
    }
    try {
      await store?.insertMessage(threadKey, outgoing);
      await store?.setMessageAttempt(messageId, attempt);
    } on Object {
      if (_isCurrentSend(generation, messageId)) {
        model.updateMessageStatus(messageId, MessageStatus.localFailure);
        try {
          await store?.updateMessageStatus(
            messageId,
            MessageStatus.localFailure,
          );
        } on Object {
          // Preserve the recoverable bubble even if storage is unavailable.
        }
      }
      return;
    }
    if (!_isCurrentSend(generation, messageId) || link != _linkGeneration)
      return;
    final timestamp = threadKey.startsWith('cli:')
        ? DateTime.now().millisecondsSinceEpoch ~/ 1000
        : await _sendClock.reserve(threadKey, text);
    if (!_isCurrentSend(generation, messageId) || link != _linkGeneration)
      return;
    if (model.messageById(messageId)?.status != MessageStatus.queued ||
        _retiring.contains(messageId) ||
        _editing ||
        (paused && !threadKey.startsWith('cli:')) ||
        _plan.expired(messageId, DateTime.now()) ||
        (!paused &&
            _plan.order.isNotEmpty &&
            _plan.sorted(_outbox.values).firstOrNull?.$2.id != messageId))
      return;
    var submitted = false;
    void beforeSend() {
      if (!_isCurrentSend(generation, messageId) || link != _linkGeneration) {
        throw StateError('Message or connection changed before submission');
      }
      if (_plan.expired(messageId, DateTime.now())) throw const _ExpiredSend();
      submitted = true;
    }

    try {
      model.updateMessageStatus(
        messageId,
        MessageStatus.sending,
        wireTimestamp: timestamp,
      );
      await store?.updateMessageStatus(
        messageId,
        MessageStatus.sending,
        wireTimestamp: timestamp,
      );
      if (!_isCurrentSend(generation, messageId) || link != _linkGeneration)
        return;
      if (threadKey.startsWith('cli:')) {
        final id = threadKey.substring('cli:'.length);
        final contact = model.contactById(id);
        if (contact == null) throw StateError('Unknown contact $id');
        final prefix = bytesFromHex(contact.publicKeyHex.substring(0, 12));
        submitted = true;
        await client.sendText(
          pubkeyPrefix: prefix,
          text: text,
          timestamp: timestamp,
          txtType: 3,
        );
        if (!_isCurrentSend(generation, messageId) || link != _linkGeneration)
          return;
        // The firmware sends CLI commands with no expected ACK
        // (`MyMesh.cpp:1138-1144`), so `sent` is the only delivery signal.
        model.updateMessageStatus(messageId, MessageStatus.sent);
        await store?.updateMessageStatus(messageId, MessageStatus.sent);
      } else if (threadKey.startsWith('channel:')) {
        final id = threadKey.substring('channel:'.length);
        final index = int.tryParse(id);
        if (index == null) throw StateError('Unknown channel $id');
        await client.sendChannelText(
          beforeSend: beforeSend,
          channelIndex: index,
          text: text,
          timestamp: timestamp,
        );
        if (!_isCurrentSend(generation, messageId) || link != _linkGeneration)
          return;
        model.updateMessageStatus(messageId, MessageStatus.sent);
        await store?.updateMessageStatus(messageId, MessageStatus.sent);
      } else {
        final id = threadKey.substring('contact:'.length);
        final contact = model.contactById(id);
        if (contact == null) throw StateError('Unknown contact $id');
        final prefix = bytesFromHex(contact.publicKeyHex.substring(0, 12));
        // The air limit is 160 bytes, but the recipient's V3 companion push
        // frame only survives BLE delivery up to 157 text bytes. Staying under
        // that budget also covers the 158-byte retry trailer limit.
        const maxBytes = maxDirectTextBytes;
        if (utf8.encode(text).length > maxBytes) {
          throw ArgumentError.value(
            text,
            'text',
            'is over $maxBytes bytes for attempt $attempt',
          );
        }
        final sent = await client.sendText(
          beforeSend: beforeSend,
          pubkeyPrefix: prefix,
          text: text,
          timestamp: timestamp,
          attempt: attempt,
        );
        if (!_isCurrentSend(generation, messageId) || link != _linkGeneration)
          return;
        // A retry replaces this message's attempt, so an old ACK for an
        // earlier attempt must not mark the new one acknowledged.
        _forgetAck(messageId);
        if (sent.expectedAck == 0) {
          model.updateMessageStatus(messageId, MessageStatus.sent);
          await store?.updateMessageStatus(messageId, MessageStatus.sent);
          return;
        }
        _recordAckSlot(messageId);
        if (_ackByMessage.containsValue(sent.expectedAck))
          _ambiguousTags.add(sent.expectedAck);
        _ackByMessage[messageId] = sent.expectedAck;
        model.updateMessageStatus(messageId, MessageStatus.sent);
        await store?.setAckTag(messageId, sent.expectedAck);
        // A confirmation may have consumed this entry during the write.
        if (_ackByMessage[messageId] != sent.expectedAck) return;
        if (!_isCurrentSend(generation, messageId)) {
          _forgetAck(messageId);
          return;
        }
        await store?.updateMessageStatus(messageId, MessageStatus.sent);
        // A confirmation may have consumed this entry during the write.
        if (_ackByMessage[messageId] != sent.expectedAck) return;
        if (!_isCurrentSend(generation, messageId)) {
          _forgetAck(messageId);
          return;
        }
        _timeouts.remove(messageId)?.cancel();
        // The radio suggested this timeout in its SENT response; the app does
        // not invent one.
        // A radio that reports 0 (no timeout) gets no local failure timer:
        // the message stays sent until an ACK arrives or the link is lost.
        final timeoutMs = sent.estimatedTimeoutMs;
        if (timeoutMs > 0) {
          _timeouts[messageId] = Timer(Duration(milliseconds: timeoutMs), () {
            if (_ackByMessage[messageId] == sent.expectedAck) {
              model.updateMessageStatus(messageId, MessageStatus.unconfirmed);
              unawaited(
                store?.updateMessageStatus(
                  messageId,
                  MessageStatus.unconfirmed,
                ),
              );
            }
            _timeouts.remove(messageId);
            unawaited(_pumpOutbox());
          });
        }
      }
    } on Object catch (error) {
      if (!_isCurrentSend(generation, messageId) ||
          link != _linkGeneration ||
          model.messageById(messageId)?.status == MessageStatus.acknowledged)
        return;
      if (error is _ExpiredSend) {
        await _retire(
          messageId,
          MessageStatus.expired,
          from: MessageStatus.sending,
        );
        return;
      }
      // companion-v1.19.0 MyMesh.cpp CMD_SEND_TXT_MSG explicitly
      // rejects MSG_SEND_FAILED with ERR_CODE_TABLE_FULL. Retry only
      // that refusal, never a timeout, CLI, or an ambiguous response.
      // 1s, 2s, 4s is bounded app backoff, not a radio time estimate.
      if (error is MeshcoreProtocolException &&
          error.errorCode == ErrorCode.tableFull &&
          threadKey.startsWith('contact:') &&
          !_editing &&
          busyRetries < retryLimit) {
        // Record the reservation before queuing again. A restart, pause or
        // reorder cannot restart the automatic retry allowance. Only explicit
        // user retry increments attempt and gives this ID a fresh allowance.
        try {
          await _changePlan(
            (plan, _) => plan.refusals['$messageId:$attempt'] = busyRetries + 1,
          );
        } on Object {
          if (_isCurrentSend(generation, messageId) &&
              link == _linkGeneration) {
            model.updateMessageStatus(messageId, MessageStatus.rejected);
            await store?.updateMessageStatus(messageId, MessageStatus.rejected);
          }
          return;
        }
        if (!_isCurrentSend(generation, messageId) || link != _linkGeneration)
          return;
        model.updateMessageStatus(messageId, MessageStatus.queued);
        await store?.updateMessageStatus(messageId, MessageStatus.queued);
        await Future<void>.delayed(Duration(seconds: 1 << busyRetries));
        return;
      }
      final status = !submitted || error is ArgumentError
          ? MessageStatus.localFailure
          : error is MeshcoreProtocolException && error.errorCode != null
          ? MessageStatus.rejected
          : MessageStatus.unconfirmed;
      model.updateMessageStatus(messageId, status);
      await store?.updateMessageStatus(messageId, status);
    }
  }

  bool _isCurrentSend(int generation, String messageId) =>
      generation == _historyGeneration && model.messageById(messageId) != null;
}

/// Asynchronous radio replies surfaced for tool UIs rather than threads.
sealed class RadioEvent {
  const RadioEvent();
}

final class TelemetryReceived extends RadioEvent {
  const TelemetryReceived(this.response);
  final TelemetryResponse response;
}

final class TraceReceived extends RadioEvent {
  const TraceReceived(this.data);
  final TraceData data;
}

final class LoginSucceeded extends RadioEvent {
  const LoginSucceeded(this.info);
  final LoginSuccess info;
}

final class LoginFailed extends RadioEvent {
  const LoginFailed(this.info);
  final LoginFail info;
}

final class StatusReceived extends RadioEvent {
  const StatusReceived(this.response);
  final StatusResponse response;
}

final class BinaryReceived extends RadioEvent {
  const BinaryReceived(this.response);
  final BinaryResponse response;
}

final class PathDiscovered extends RadioEvent {
  const PathDiscovered(this.response);
  final PathDiscoveryResponse response;
}

final class RawDataReceived extends RadioEvent {
  const RawDataReceived(this.push);
  final RawDataPush push;
}

final class ControlDataReceived extends RadioEvent {
  const ControlDataReceived(this.push);
  final ControlDataPush push;
}

final class LogRxReceived extends RadioEvent {
  const LogRxReceived(this.push);
  final LogRxDataPush push;
}

final class AdvertReceived extends RadioEvent {
  const AdvertReceived(this.pubkey, {required this.isNew});
  final List<int> pubkey;

  /// `PUSH_CODE_NEW_ADVERT` was received rather than `PUSH_CODE_ADVERT`.
  /// Note that an auto-added contact produces the *advert* push, not this one
  /// (`src/helpers/BaseChatMesh.cpp:158-202`), so this only means the push
  /// type, not membership.
  final bool isNew;
}

final class PathUpdated extends RadioEvent {
  const PathUpdated(this.pubkey);
  final List<int> pubkey;
}

final class ContactDeleted extends RadioEvent {
  const ContactDeleted(this.pubkey);
  final List<int> pubkey;
}

final class ContactsFull extends RadioEvent {
  const ContactsFull();
}

/// A different radio was connected, so the previous radio's history was
/// archived and its contacts, channels and messages were cleared.
final class RadioHistoryArchived extends RadioEvent {
  const RadioHistoryArchived({
    required this.previousRadioName,
    required this.newRadioName,
    required this.archivePath,
  });

  final String previousRadioName;
  final String newRadioName;
  final String? archivePath;
}

/// One line of the in-memory radio activity log.
final class RadioActivity {
  const RadioActivity(this.time, this.label);
  final DateTime time;
  final String label;
}

class _ExpiredSend implements Exception {
  const _ExpiredSend();
}
