import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:material_ui/material_ui.dart';

import '../core/app_model.dart';
import '../core/app_store.dart';
import '../core/location/device_location.dart';
import '../core/node_watchlist.dart';
import '../core/notifications.dart';
import '../core/notifications/activity_digest.dart';
import '../core/notifications/telemetry_alert.dart';
import '../core/profile_link.dart';
import '../core/radio/ble_transport.dart';
import '../core/radio/radio_controller.dart';
import '../core/strings.dart';
import '../core/theme_preference.dart';
import '../features/chats/message_search_page.dart';
import '../features/chats/outbox_page.dart';
import '../features/chats/share_text_page.dart';
import '../features/chats/thread_route.dart';
import '../features/connect/connect_page.dart';
import '../features/contacts/watchlist_page.dart';
import '../features/onboarding/onboarding_flow.dart';
import '../features/settings/profile_transfer.dart';
import 'shell/home_shell.dart';
import 'shell/usable_screen.dart';
import 'theme/meshbase_theme.dart';
import 'theme/motion.dart';

/// The application shell. Theme mode and accent are app preferences
/// (ADR-0007, superseding ADR-0002's dark-only decision).
class MeshbaseApp extends StatefulWidget {
  const MeshbaseApp({
    this.model,
    this.store,
    this.mapTileProvider,
    this.deviceLocation,
    super.key,
  });

  /// Injected by tests; the app creates an empty model when omitted.
  final AppModel? model;

  /// The on-device SQLite store; null in tests, so no plugin is needed.
  final AppStore? store;

  /// Test seam for the Maps tab; production uses the network tile provider.
  final TileProvider? mapTileProvider;

  /// Test seam for phone location; production uses `geolocator`.
  final DeviceLocationService? deviceLocation;

  @override
  State<MeshbaseApp> createState() => _MeshbaseAppState();
}

class _MeshbaseAppState extends State<MeshbaseApp> {
  bool _confirmingExit = false;

  Future<void> _confirmExit(BuildContext context) async {
    if (_confirmingExit ||
        _model.connection != RadioConnection.connected ||
        ModalRoute.of(context)?.isCurrent != true)
      return;
    _confirmingExit = true;
    final link = _model.linkGeneration;
    try {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          scrollable: true,
          actionsOverflowButtonSpacing: MeshbaseSpace.md,
          title: Text(strings.appExitMeshbase),
          content: Text(strings.appExitingWillStopTheConnectionService),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: Text(strings.cancelAction),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: Text(strings.appOK),
            ),
          ],
        ),
      );
      if (confirmed != true ||
          !context.mounted ||
          ModalRoute.of(context)?.isCurrent != true)
        return;
      if (link != _model.linkGeneration &&
          _model.connection == RadioConnection.connected)
        return;
      try {
        await _controller.disconnect();
      } finally {
        if (mounted) await SystemNavigator.pop();
      }
    } finally {
      _confirmingExit = false;
    }
  }

  late final AppModel _model = widget.model ?? AppModel();
  late final bool _ownsModel = widget.model == null;
  late final RadioController _controller = RadioController(
    _model,
    store: widget.store,
    reconnect: (String id) => BleRadioScanner().connect(
      DiscoveredRadio(
        id: id,
        name: strings.appMeshCoreRadio,
        device: BluetoothDevice.fromId(id),
      ),
    ),
  );
  final GlobalKey<ScaffoldMessengerState> _messengerKey =
      GlobalKey<ScaffoldMessengerState>();
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();
  StreamSubscription<RadioEvent>? _eventSubscription;
  StreamSubscription<String>? _notificationTapSubscription;
  final _digest = ActivityDigest();
  Timer? _digestTimer;
  void _scheduleSummary() {
    _digestTimer?.cancel();
    final store = widget.store;
    final rules = _controller.alertRules;
    if (!mounted || store == null || _booting || rules.digest == 'off') return;
    final now = DateTime.now();
    _digestTimer = Timer(
      _digest.next(now, rules).difference(now),
      _scheduleSummary,
    );
    unawaited(
      _digest
          .check(
            store: store,
            rules: rules,
            now: now,
            muted: _model.isMuted,
            active: () => mounted && identical(_controller.alertRules, rules),
          )
          .catchError((Object _) {
            // A failed summary must not block restore or link recovery.
          }),
    );
  }

  bool _booting = false;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    unawaited(_refreshAccent());
    _lifecycle = AppLifecycleListener(onStateChange: _onLifecycleState);
    _eventSubscription = _controller.events.listen(_onRadioEvent);
    _controller.onRulesChanged = _scheduleSummary;
    ChatNotifications.ensureHandler();
    ChatNotifications.commandReady = _takeCommand;
    ChatNotifications.reply = _controller.quickReply;
    _notificationTapSubscription = ChatNotifications.taps.listen(
      _openThreadFromNotification,
    );
    if (widget.store != null) {
      _booting = true;
      unawaited(_boot());
    }
  }

  Timer? _staleTimer;
  Future<void> _checkStale() async {
    if (!mounted || activeRules?.enabled.contains('telemetry') != true) return;
    try {
      await widget.store?.monitor.checkStale(DateTime.now());
    } on Object {
      // No radio request. Retry the local check while the app remains open.
    }
  }

  Future<void> _refreshAccent() async {
    try {
      final seed = await const MethodChannel('com.dw.meshbase/link')
          .invokeMethod<int>('systemAccent');
      if (mounted) _model.setAccentSeed(seed);
    } on MissingPluginException {
      return;
    } on PlatformException {
      return;
    }
  }

  void _onLifecycleState(AppLifecycleState state) {
    final active = state == AppLifecycleState.resumed;
    _model.setAppActive(active);
    if (active) unawaited(_refreshAccent());
    if (active) {
      unawaited(_checkStale());
      _scheduleSummary();
      unawaited(_controller.refreshMessages());
      final threadKey = _model.activeThread;
      if (threadKey != null) {
        _model.markRead(threadKey);
        unawaited(ChatNotifications.cancel(threadKey));
      }
    }
  }

  /// How long the first frame may wait for the local store. Reading SQLite is
  /// quick; a store that does not answer must not hold the app on a spinner.
  static const Duration _restoreTimeout = Duration(seconds: 8);

  /// How long the background reconnect to the last radio may take before the
  /// app stops waiting for it. The user can always connect by hand.
  static const Duration _reconnectTimeout = Duration(seconds: 25);

  void _onRadioEvent(RadioEvent event) {
    final message = switch (event) {
      ContactsFull() => strings.contactsFullNotice,
      ContactDeleted() => strings.contactDeletedNotice,
      RadioHistoryArchived e => strings.radioHistoryArchived(
        e.previousRadioName,
        e.newRadioName,
      ),
      _ => null,
    };
    if (message == null) return;
    final messenger = _messengerKey.currentState;
    if (messenger != null) {
      messenger.showSnackBar(SnackBar(content: Text(message)));
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _messengerKey.currentState?.showSnackBar(
          SnackBar(content: Text(message)),
        );
      });
    }
  }

  /// Boot waits only for what lives on the phone. Reaching the radio over
  /// Bluetooth can take a minute or never answer (radio off, out of range,
  /// Bluetooth disabled), so it runs after the first frame, never before it.
  Future<void> _boot() async {
    final font = _model.fonts.restore();
    try {
      await _controller.restore().timeout(_restoreTimeout);
      if (!mounted) return;
      widget.store?.monitor.notify = notifyTelemetry;
      _staleTimer = Timer.periodic(
        const Duration(minutes: 5),
        (_) => unawaited(_checkStale()),
      );
      unawaited(_checkStale());
    } on Object {
      // A bad or slow store: the app stays usable with an empty model.
    }
    if (!mounted) return;
    final family = await font.timeout(
      const Duration(seconds: 2),
      onTimeout: () => null,
    );
    if (!mounted) return;
    _model.setAppFont(family);
    final recovered = widget.store?.recoveryBackupPath;
    if (recovered != null) {
      _messengerKey.currentState?.showSnackBar(
        SnackBar(content: Text(strings.historyRecoveredNotice)),
      );
    }
    setState(() => _booting = false);
    _scheduleSummary();
    unawaited(_reconnectInBackground());
    unawaited(_openLaunchNotification());
    unawaited(_takeCommand());
  }

  Future<void> _takeCommand() async {
    if (_booting || !mounted) return;
    final command = await ChatNotifications.takeCommand();
    if (command == null || !mounted) return;
    final text = command['share'];
    final Widget page;
    final profile =
        command['profile'] ??
        (text?.trim().startsWith(ProfileLink.prefix) == true
            ? text?.trim()
            : null);
    if (profile != null && profile.length <= 1024) {
      page = ProfileImportPage(radio: _controller, link: profile);
    } else if (text != null &&
        text.trim().isNotEmpty &&
        text.length <= 16384 &&
        !text.contains('\x00')) {
      page = ShareTextPage(radio: _controller, text: text);
    } else if (command['page'] == 'connect') {
      page = ConnectPage(controller: _controller);
    } else if (command['page'] == 'outbox') {
      page = OutboxPage(radio: _controller);
    } else if (command['page'] == 'search') {
      page = MessageSearchPage(model: _model, controller: _controller);
    } else {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted)
        _navigatorKey.currentState?.push(
          MaterialPageRoute<void>(builder: (_) => page),
        );
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  Future<void> _openLaunchNotification() async {
    final threadKey = await ChatNotifications.takeLaunchThread();
    if (threadKey != null) _openThreadFromNotification(threadKey);
  }

  /// Opens the thread a notification was posted for. A key whose contact or
  /// channel no longer exists is ignored rather than opening an empty screen.
  ///
  /// The raw key is untrusted: it comes from a notification extras bundle, or
  /// from an exported launcher intent on Android. Only a key that resolves to
  /// an existing channel, contact or CLI transcript navigates; anything else
  /// (`channel:` with no such slot, `contact:` with no such contact, `cli:`
  /// with no such contact, or any other string) is ignored, so the raw key
  /// never ends up as a screen title.
  bool _isKnownNotificationThread(String threadKey) {
    if (threadKey.startsWith('channel:')) {
      return _model.channelById(threadKey.substring('channel:'.length)) != null;
    }
    if (threadKey.startsWith('contact:')) {
      return _model.contactById(threadKey.substring('contact:'.length)) != null;
    }
    if (threadKey.startsWith('cli:')) {
      return _model.contactById(threadKey.substring('cli:'.length)) != null;
    }
    return false;
  }

  void _openThreadFromNotification(String threadKey) {
    if (threadKey.startsWith('alert:watch:')) {
      final radio = _model.device?.publicKeyHex.toLowerCase();
      final store = widget.store;
      if (store == null ||
          radio == null ||
          !NodeWatchlist.valid(radio) ||
          NodeWatchlist.notificationId(radio) != threadKey)
        return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _model.device?.publicKeyHex.toLowerCase() != radio)
          return;
        _navigatorKey.currentState?.push(
          MaterialPageRoute<void>(
            builder: (_) => WatchlistPage(
              model: _model,
              watchlist: store.watchlist,
              radio: radio,
            ),
          ),
        );
      });
      WidgetsBinding.instance.ensureVisualUpdate();
      return;
    }
    if (!_isKnownNotificationThread(threadKey)) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _navigatorKey.currentState?.push(
        MaterialPageRoute<void>(
          builder: (BuildContext context) => ThreadRoute(
            model: _model,
            threadKey: threadKey,
            controller: _controller,
          ),
        ),
      );
    });
  }

  Future<void> _reconnectInBackground() async {
    try {
      await _autoReconnect().timeout(_reconnectTimeout);
    } on Object {
      // Radio off, permissions missing or no answer in time: stay usable and
      // let the user connect manually.
    }
  }

  /// Tries the last radio this phone connected to. A failure is silent; the
  /// onboarding or Chats screen still offers the connect button.
  Future<void> _autoReconnect() async {
    final generation = _model.linkGeneration;
    final saved = await _controller.rememberedRadio();
    if (saved == null || !mounted) return;
    final radio = DiscoveredRadio(
      id: saved.id,
      name: saved.name,
      device: BluetoothDevice.fromId(saved.id),
    );
    final transport = await BleRadioScanner().connect(radio);
    // This may finish long after the timeout above. By then the app can be
    // gone, or the user can have connected another way: let go of the link.
    if (!mounted ||
        generation != _model.linkGeneration ||
        _model.connection != RadioConnection.disconnected) {
      await transport.close();
      return;
    }
    await _controller.attach(transport);
  }

  @override
  void dispose() {
    if (ChatNotifications.reply == _controller.quickReply)
      ChatNotifications.reply = null;
    if (ChatNotifications.commandReady == _takeCommand)
      ChatNotifications.commandReady = null;
    _staleTimer?.cancel();
    _controller.onRulesChanged = null;
    _digestTimer?.cancel();
    _lifecycle.dispose();
    _eventSubscription?.cancel();
    _notificationTapSubscription?.cancel();
    // The model is disposed right below, so the controller must not notify it
    // while the link closes.
    unawaited(_controller.disconnect(notifyModel: false));
    unawaited(widget.store?.close());
    if (_ownsModel) _model.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _model,
      builder: (BuildContext context, Widget? _) {
        final seed = _model.systemAccent ? _model.accentSeed : null;
        return MaterialApp(
          localizationsDelegates: meshbaseDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          themeAnimationDuration: motionDuration(
            context,
            kThemeAnimationDuration,
          ),
          title: strings.appName,
          navigatorKey: _navigatorKey,
          builder: usableScreen,
          navigatorObservers: <NavigatorObserver>[threadRouteObserver],
          scaffoldMessengerKey: _messengerKey,
          debugShowCheckedModeBanner: false,
          theme: seed == null
              ? MeshbaseTheme.light(accent: _model.accent, font: _model.appFont)
              : MeshbaseTheme.wallpaper(
                  Brightness.light,
                  seed,
                  font: _model.appFont,
                ),
          darkTheme: seed == null
              ? MeshbaseTheme.dark(accent: _model.accent, font: _model.appFont)
              : MeshbaseTheme.wallpaper(
                  Brightness.dark,
                  seed,
                  font: _model.appFont,
                ),
          themeMode: switch (_model.themeMode) {
            AppThemeMode.dark => ThemeMode.dark,
            AppThemeMode.light => ThemeMode.light,
            AppThemeMode.system => ThemeMode.system,
          },
          home: _booting
              ? const Scaffold(body: Center(child: CircularProgressIndicator()))
              : ListenableBuilder(
                  listenable: _model,
                  builder: (BuildContext context, Widget? _) {
                    // The flow is driven by persisted onboarding state
                    // (issue #138 / research #134), never by whether a radio
                    // is saved.
                    return PopScope<Object?>(
                      canPop: _model.connection != RadioConnection.connected,
                      onPopInvokedWithResult: (didPop, _) {
                        if (!didPop) unawaited(_confirmExit(context));
                      },
                      child: widget.store != null && !_model.onboarding.isDone
                          ? OnboardingFlow(controller: _controller)
                          : HomeShell(
                              model: _model,
                              controller: _controller,
                              mapTileProvider: widget.mapTileProvider,
                              deviceLocation: widget.deviceLocation,
                            ),
                    );
                  },
                ),
        );
      },
    );
  }
}
