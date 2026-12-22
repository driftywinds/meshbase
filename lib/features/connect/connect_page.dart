import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../app/theme/meshbase_theme.dart';
import '../../app/widgets/adaptive_title.dart';
import '../../app/widgets/manual_help.dart';
import '../../app/widgets/mesh_widgets.dart';
import '../../core/app_model.dart';
import '../../core/radio/ble_transport.dart';
import '../../core/radio/radio_controller.dart';
import '../../core/strings.dart';
import 'transport_dialog.dart';

/// Onboarding: request the Bluetooth permissions, scan for MeshCore companion
/// radios, connect to one and run the handshake. Pops `true` on success.
class ConnectPage extends StatefulWidget {
  const ConnectPage({
    required this.controller,
    this.scanner,
    this.scanDuration = const Duration(seconds: 10),
    this.onboarding = false,
    this.onSkip,
    super.key,
  });

  final RadioController controller;

  /// Injected by tests; the app uses [BleRadioScanner].
  final RadioScanner? scanner;
  final Duration scanDuration;

  /// Shown as the app's first screen: no pop on success, the caller rebuilds.
  final bool onboarding;

  /// Shown on the onboarding screen so a user without a radio can continue.
  final VoidCallback? onSkip;

  @override
  State<ConnectPage> createState() => _ConnectPageState();
}

class _ConnectPageState extends State<ConnectPage> {
  late final RadioScanner _scanner = widget.scanner ?? BleRadioScanner();
  StreamSubscription<List<DiscoveredRadio>>? _subscription;
  List<DiscoveredRadio> _found = const <DiscoveredRadio>[];
  bool _scanning = false;
  bool _hasScanned = false;
  String? _error;
  Object? _connectingId;
  bool _permissionDenied = false;
  Timer? _scanTimer;
  int _connectGeneration = 0;
  int _scanGeneration = 0;

  @override
  void initState() {
    super.initState();
    widget.controller.model.addListener(_onModelChanged);
  }

  bool get _connected =>
      widget.controller.model.connection == RadioConnection.connected;

  void _onModelChanged() {
    if (!mounted) return;
    if (_connected && _scanning) {
      unawaited(_stopScan());
    }
    setState(() {});
  }

  @override
  void dispose() {
    widget.controller.model.removeListener(_onModelChanged);
    _scanTimer?.cancel();
    _subscription?.cancel();
    unawaited(_scanner.stop());
    super.dispose();
  }

  Future<void> _scan() async {
    if (_connected) return;
    final scanGen = ++_scanGeneration;
    setState(() {
      _scanning = true;
      _hasScanned = true;
      _permissionDenied = false;
      _error = null;
      _found = const <DiscoveredRadio>[];
    });

    final granted = await _scanner.requestPermissions();
    if (!mounted || scanGen != _scanGeneration) return;
    if (_connected) {
      setState(() => _scanning = false);
      return;
    }
    if (!granted) {
      setState(() {
        _scanning = false;
        _permissionDenied = true;
        _error = strings.bluetoothPermissionDenied;
      });
      return;
    }

    final bluetoothOn = await _scanner.ensureBluetoothOn();
    if (!mounted || scanGen != _scanGeneration) return;
    if (_connected) {
      setState(() => _scanning = false);
      return;
    }
    if (!bluetoothOn) {
      setState(() {
        _scanning = false;
        _error = strings.bluetoothOff;
      });
      return;
    }

    await _subscription?.cancel();
    if (!mounted || scanGen != _scanGeneration) return;
    _subscription = _scanner.results.listen((List<DiscoveredRadio> radios) {
      if (!mounted) return;
      setState(() => _found = radios);
    });
    try {
      await _scanner.start();
    } on Object {
      if (scanGen != _scanGeneration) return;
      await _subscription?.cancel();
      _subscription = null;
      if (!mounted) return;
      setState(() {
        _scanning = false;
        _error = strings.scanFailed;
      });
      return;
    }
    if (!mounted) return;
    if (scanGen != _scanGeneration) {
      // Cancelled while start() was in flight: stop the scan this call began.
      await _scanner.stop();
      return;
    }
    if (_connected) {
      await _scanner.stop();
      if (mounted) setState(() => _scanning = false);
      return;
    }
    _scanTimer = Timer(widget.scanDuration, () => unawaited(_stopScan()));
  }

  Future<void> _stopScan() async {
    _scanGeneration++;
    _scanTimer?.cancel();
    _scanTimer = null;
    await _scanner.stop();
    if (!mounted) return;
    setState(() => _scanning = false);
  }

  Future<void> _manual(Type transport, Widget dialog) async {
    final model = widget.controller.model;
    if (model.connection != RadioConnection.disconnected ||
        _connectingId != null)
      return;
    final open = await showDialog<OpenLink>(
      context: context,
      builder: (_) => dialog,
    );
    if (!mounted ||
        open == null ||
        model.connection != RadioConnection.disconnected)
      return;
    final generation = ++_connectGeneration;
    final link = model.linkGeneration;
    setState(() {
      _connectingId = transport;
      _permissionDenied = false;
      _error = null;
    });
    try {
      final transport = await open();
      if (!mounted ||
          generation != _connectGeneration ||
          model.connection != RadioConnection.disconnected ||
          link != model.linkGeneration) {
        await transport.close();
        return;
      }
      await widget.controller.attach(transport);
      if (generation != _connectGeneration) {
        if (widget.controller.ownsTransport(transport))
          await widget.controller.disconnect();
        return;
      }
      if (mounted &&
          !widget.onboarding &&
          widget.controller.ownsTransport(transport))
        Navigator.of(context).pop(true);
    } on Object {
      if (mounted && generation == _connectGeneration)
        setState(() => _error = strings.transportFailed);
    } finally {
      if (mounted && generation == _connectGeneration)
        setState(() => _connectingId = null);
    }
  }

  Future<void> _connect(DiscoveredRadio radio) async {
    if (_connected) return;
    await _stopScan();
    if (!mounted || _connected) return;
    final generation = ++_connectGeneration;
    setState(() {
      _connectingId = radio.id;
      _permissionDenied = false;
      _error = null;
    });
    try {
      final transport = await _scanner.connect(radio);
      if (generation != _connectGeneration) {
        await transport.close();
        return;
      }
      if (_connected) {
        await transport.close();
        if (mounted) setState(() => _connectingId = null);
        return;
      }
      await widget.controller.attach(transport);
      if (generation != _connectGeneration) {
        // Cancel was tapped while attach() was in flight: the handshake has
        // finished, so the link this page no longer wants must be closed
        // rather than left connected behind the list.
        await widget.controller.disconnect();
        return;
      }
      await widget.controller.rememberRadio(id: radio.id, name: radio.name);
      if (!mounted) return;
      if (!widget.onboarding) {
        Navigator.of(context).pop(true);
      }
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _connectingId = null;
        _error = '${strings.connectFailed}: $error';
      });
    }
  }

  void _cancelConnect() {
    _connectGeneration++;
    setState(() {
      _connectingId = null;
      _permissionDenied = false;
      _error = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.messages;
    final theme = Theme.of(context);
    final connected = _connected;
    final showEmpty =
        _found.isEmpty && _hasScanned && !_scanning && _error == null;
    return Scaffold(
      appBar: AppBar(
        title: AdaptiveTitle(strings.connectRadio),
        actions: const [ManualHelpButton(ManualTopic.bluetooth)],
      ),
      body: SafeArea(
        child: Stack(
          children: <Widget>[
            IgnorePointer(
              ignoring: connected,
              child: Opacity(
                opacity: connected ? 0.45 : 1,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(
                    MeshbaseSpace.gutter,
                    MeshbaseSpace.sm,
                    MeshbaseSpace.gutter,
                    MeshbaseSpace.xl,
                  ),
                  children: <Widget>[
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: MeshbaseSpace.md,
                      ),
                      child: Column(
                        children: <Widget>[
                          Container(
                            width: 80,
                            height: 80,
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: context.palette.accentContainer,
                              shape: BoxShape.circle,
                            ),
                            child: MeshLogo(
                              size: 48,
                              color: context.palette.onAccentContainer,
                              excludeFromSemantics: true,
                            ),
                          ),
                          const SizedBox(height: MeshbaseSpace.lg),
                          Text(
                            strings.appName,
                            style: theme.textTheme.headlineSmall,
                          ),
                          const SizedBox(height: MeshbaseSpace.sm),
                          Text(
                            strings.connectRadioBody,
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: context.palette.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(MeshbaseRadius.lg),
                      child: StatusBanner(
                        text: strings.pairingHint,
                        icon: Icons.lock_outline,
                      ),
                    ),
                    const SizedBox(height: MeshbaseSpace.lg),
                    FilledButton.icon(
                      onPressed: connected || _scanning || _connectingId != null
                          ? null
                          : _scan,
                      icon: _scanning
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.bluetooth_searching),
                      label: Text(
                        _scanning
                            ? strings.scanningForRadios
                            : strings.scanForRadios,
                      ),
                    ),
                    if (!_scanning &&
                        _connectingId == null &&
                        widget.controller.model.connection ==
                            RadioConnection.disconnected) ...[
                      const SizedBox(height: MeshbaseSpace.md),
                      TextButton.icon(
                        onPressed: () => _manual(TcpDialog, const TcpDialog()),
                        icon: const Icon(Icons.wifi),
                        label: Text(strings.tcpExperimental),
                      ),
                      const SizedBox(height: MeshbaseSpace.md),
                      TextButton.icon(
                        onPressed: () => _manual(UsbDialog, const UsbDialog()),
                        icon: const Icon(Icons.usb),
                        label: Text(strings.usbExperimental),
                      ),
                    ],
                    if (_error != null) ...<Widget>[
                      const SizedBox(height: MeshbaseSpace.md),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(MeshbaseRadius.lg),
                        child: StatusBanner(
                          text: _error!,
                          icon: Icons.error_outline,
                          tone: BannerTone.danger,
                        ),
                      ),
                      if (_permissionDenied)
                        Padding(
                          padding: const EdgeInsets.only(top: MeshbaseSpace.sm),
                          child: TextButton.icon(
                            onPressed: () => openAppSettings(),
                            icon: const Icon(Icons.settings_outlined),
                            label: Text(strings.openSettingsAction),
                          ),
                        ),
                    ],
                    if (_scanning)
                      Padding(
                        padding: const EdgeInsets.only(top: MeshbaseSpace.md),
                        child: TextButton(
                          onPressed: () => unawaited(_stopScan()),
                          child: Text(strings.cancelAction),
                        ),
                      ),
                    if (_found.isNotEmpty) ...<Widget>[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(
                          MeshbaseSpace.xs,
                          MeshbaseSpace.xl,
                          MeshbaseSpace.xs,
                          MeshbaseSpace.sm,
                        ),
                        child: Text(
                          strings.radiosNearby,
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: context.palette.accent,
                            letterSpacing: 0.6,
                          ),
                        ),
                      ),
                      MeshCard(
                        margin: EdgeInsets.zero,
                        children: <Widget>[
                          for (final radio in _found)
                            ListTile(
                              leading: MeshAvatar(
                                seed: strings.appName,
                                icon: Icons.radio,
                              ),
                              title: Text(radio.name),
                              subtitle: Text(
                                radio.id,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontFamily: 'monospace',
                                ),
                              ),
                              trailing: _connectingId == radio.id
                                  ? const SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(Icons.chevron_right),
                              onTap: connected || _connectingId != null
                                  ? null
                                  : () => _connect(radio),
                            ),
                        ],
                      ),
                    ],
                    if (showEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: MeshbaseSpace.xl),
                        child: Column(
                          children: <Widget>[
                            Icon(
                              Icons.search_off,
                              size: 32,
                              color: context.palette.textSecondary,
                            ),
                            const SizedBox(height: MeshbaseSpace.sm),
                            Text(
                              strings.noRadiosFound,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: context.palette.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    if (_connectingId != null)
                      Padding(
                        padding: const EdgeInsets.only(top: MeshbaseSpace.md),
                        child: Column(
                          children: <Widget>[
                            Text(
                              strings.connectingTo(_connectingName()),
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodySmall,
                            ),
                            TextButton(
                              onPressed: _cancelConnect,
                              child: Text(strings.cancelAction),
                            ),
                          ],
                        ),
                      ),
                    if (widget.onboarding && widget.onSkip != null)
                      Padding(
                        padding: const EdgeInsets.only(top: MeshbaseSpace.lg),
                        child: TextButton(
                          onPressed: widget.onSkip,
                          child: Text(strings.skipOnboarding),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            if (connected)
              Positioned(
                left: MeshbaseSpace.gutter,
                right: MeshbaseSpace.gutter,
                top: MeshbaseSpace.sm,
                child: StatusBanner(
                  text: strings.scanWhileConnected,
                  icon: Icons.bluetooth_connected,
                ),
              ),
          ],
        ),
      ),
    );
  }

  String _connectingName() {
    for (final radio in _found) {
      if (radio.id == _connectingId) return radio.name;
    }
    if (_connectingId == UsbDialog) return strings.usbExperimental;
    return _connectingId == TcpDialog
        ? strings.tcpExperimental
        : strings.cardKindRadio;
  }
}
