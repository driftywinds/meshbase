import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../app/theme/meshbase_theme.dart';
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

  @override
  void dispose() {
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
    await Future<void>.delayed(widget.scanDuration);
    if (!mounted) return;
    await _scanner.stop();
    if (!mounted) return;
    setState(() => _scanning = false);
  }

  Future<void> _connect(DiscoveredRadio radio) async {
    setState(() {
      _connectingId = radio.id;
      _error = null;
    });
    try {
      final transport = await _scanner.connect(radio);
      await widget.controller.attach(transport);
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text(Strings.connectRadio)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: <Widget>[
          Text(
            Strings.connectRadioBody,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: MeshbaseColors.textSecondary,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            Strings.pairingHint,
            style: theme.textTheme.bodySmall?.copyWith(
              color: MeshbaseColors.textSecondary,
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _scanning ? null : _scan,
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
            const SizedBox(height: 12),
            Text(
              _error!,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: MeshbaseColors.danger,
              ),
            ),
          ],
          if (_found.isEmpty && _hasScanned && !_scanning && _error == null)
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Text(
                Strings.noRadiosFound,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: MeshbaseColors.textSecondary,
                ),
              ),
            ),
          const SizedBox(height: 8),
          for (final radio in _found)
            ListTile(
              leading: const Icon(Icons.radio),
              title: Text(radio.name),
              subtitle: Text(radio.id),
              trailing: _connectingId == radio.id
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : null,
              onTap: _connectingId == null ? () => _connect(radio) : null,
            ),
          if (_connectingId != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                Strings.connectingTo(_connectingName()),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: MeshbaseColors.textSecondary,
                ),
              ),
            ),
          if (widget.onboarding && widget.onSkip != null)
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: TextButton(
                onPressed: widget.onSkip,
                child: const Text(Strings.skipOnboarding),
              ),
            ),
        ],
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
