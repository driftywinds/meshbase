import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../app/theme/meshbase_theme.dart';
import '../../app/widgets/mesh_widgets.dart';
import '../../core/radio/ble_transport.dart';
import '../../core/radio/radio_controller.dart';
import '../../core/strings.dart';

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
  String? _connectingId;
  Timer? _scanTimer;
  int _connectGeneration = 0;

  @override
  void dispose() {
    _scanTimer?.cancel();
    _subscription?.cancel();
    unawaited(_scanner.stop());
    super.dispose();
  }

  Future<void> _scan() async {
    setState(() {
      _scanning = true;
      _hasScanned = true;
      _error = null;
      _found = const <DiscoveredRadio>[];
    });

    final granted = await _scanner.requestPermissions();
    if (!mounted) return;
    if (!granted) {
      setState(() {
        _scanning = false;
        _error = Strings.bluetoothPermissionDenied;
      });
      return;
    }

    await _subscription?.cancel();
    _subscription = _scanner.results.listen((List<DiscoveredRadio> radios) {
      if (!mounted) return;
      setState(() => _found = radios);
    });
    await _scanner.start();
    _scanTimer = Timer(widget.scanDuration, () => unawaited(_stopScan()));
  }

  Future<void> _stopScan() async {
    _scanTimer?.cancel();
    _scanTimer = null;
    await _scanner.stop();
    if (!mounted) return;
    setState(() => _scanning = false);
  }

  Future<void> _connect(DiscoveredRadio radio) async {
    await _stopScan();
    if (!mounted) return;
    final generation = ++_connectGeneration;
    setState(() {
      _connectingId = radio.id;
      _error = null;
    });
    try {
      final transport = await _scanner.connect(radio);
      if (generation != _connectGeneration) {
        await transport.close();
        return;
      }
      await widget.controller.attach(transport);
      if (generation != _connectGeneration) return;
      await widget.controller.rememberRadio(id: radio.id, name: radio.name);
      if (!mounted) return;
      if (!widget.onboarding) {
        Navigator.of(context).pop(true);
      }
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _connectingId = null;
        _error = '${Strings.connectFailed}: $error';
      });
    }
  }

  void _cancelConnect() {
    _connectGeneration++;
    setState(() {
      _connectingId = null;
      _error = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final showEmpty =
        _found.isEmpty && _hasScanned && !_scanning && _error == null;
    return Scaffold(
      appBar: AppBar(title: const Text(Strings.connectRadio)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            MeshbaseSpace.gutter,
            MeshbaseSpace.sm,
            MeshbaseSpace.gutter,
            MeshbaseSpace.xl,
          ),
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.symmetric(vertical: MeshbaseSpace.md),
              child: Column(
                children: <Widget>[
                  Container(
                    width: 80,
                    height: 80,
                    padding: const EdgeInsets.all(16),
                    decoration: const BoxDecoration(
                      color: MeshbaseColors.accentContainer,
                      shape: BoxShape.circle,
                    ),
                    child: const MeshLogo(
                      size: 48,
                      color: MeshbaseColors.onAccentContainer,
                      excludeFromSemantics: true,
                    ),
                  ),
                  const SizedBox(height: MeshbaseSpace.lg),
                  Text(Strings.appName, style: theme.textTheme.headlineSmall),
                  const SizedBox(height: MeshbaseSpace.sm),
                  Text(
                    Strings.connectRadioBody,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: MeshbaseColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            ClipRRect(
              borderRadius: BorderRadius.circular(MeshbaseRadius.lg),
              child: const StatusBanner(
                text: Strings.pairingHint,
                icon: Icons.lock_outline,
              ),
            ),
            const SizedBox(height: MeshbaseSpace.lg),
            FilledButton.icon(
              onPressed: _scanning || _connectingId != null ? null : _scan,
              icon: _scanning
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.bluetooth_searching),
              label: Text(
                _scanning ? Strings.scanningForRadios : Strings.scanForRadios,
              ),
            ),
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
              if (_error == Strings.bluetoothPermissionDenied)
                Padding(
                  padding: const EdgeInsets.only(top: MeshbaseSpace.sm),
                  child: TextButton.icon(
                    onPressed: () => openAppSettings(),
                    icon: const Icon(Icons.settings_outlined),
                    label: const Text(Strings.openSettingsAction),
                  ),
                ),
            ],
            if (_scanning)
              Padding(
                padding: const EdgeInsets.only(top: MeshbaseSpace.sm),
                child: TextButton(
                  onPressed: () => unawaited(_stopScan()),
                  child: const Text(Strings.cancelAction),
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
                  Strings.radiosNearby,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: MeshbaseColors.accent,
                    letterSpacing: 0.6,
                  ),
                ),
              ),
              MeshCard(
                margin: EdgeInsets.zero,
                children: <Widget>[
                  for (final radio in _found)
                    ListTile(
                      leading: const MeshAvatar(
                        seed: Strings.appName,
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
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.chevron_right),
                      onTap: _connectingId == null
                          ? () => _connect(radio)
                          : null,
                    ),
                ],
              ),
            ],
            if (showEmpty)
              const Padding(
                padding: EdgeInsets.only(top: MeshbaseSpace.xl),
                child: Column(
                  children: <Widget>[
                    Icon(
                      Icons.search_off,
                      size: 32,
                      color: MeshbaseColors.textSecondary,
                    ),
                    SizedBox(height: MeshbaseSpace.sm),
                    Text(
                      Strings.noRadiosFound,
                      textAlign: TextAlign.center,
                      style: TextStyle(color: MeshbaseColors.textSecondary),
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
                      Strings.connectingTo(_connectingName()),
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall,
                    ),
                    TextButton(
                      onPressed: _cancelConnect,
                      child: const Text(Strings.cancelAction),
                    ),
                  ],
                ),
              ),
            if (widget.onboarding && widget.onSkip != null)
              Padding(
                padding: const EdgeInsets.only(top: MeshbaseSpace.lg),
                child: TextButton(
                  onPressed: widget.onSkip,
                  child: const Text(Strings.skipOnboarding),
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
    return 'radio';
  }
}
