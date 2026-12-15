import 'dart:async';

import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:material_ui/material_ui.dart';

import '../core/app_model.dart';
import '../core/app_store.dart';
import '../core/radio/ble_transport.dart';
import '../core/radio/radio_controller.dart';
import '../core/strings.dart';
import '../features/connect/connect_page.dart';
import 'shell/home_shell.dart';
import 'theme/meshbase_theme.dart';

/// The application shell. One dark theme only: see ADR-0002.
class MeshbaseApp extends StatefulWidget {
  const MeshbaseApp({this.model, this.store, super.key});

  /// Injected by tests; the app creates an empty model when omitted.
  final AppModel? model;

  /// The on-device SQLite store; null in tests, so no plugin is needed.
  final AppStore? store;

  @override
  State<MeshbaseApp> createState() => _MeshbaseAppState();
}

class _MeshbaseAppState extends State<MeshbaseApp> {
  late final AppModel _model = widget.model ?? AppModel();
  late final bool _ownsModel = widget.model == null;
  late final RadioController _controller = RadioController(
    _model,
    store: widget.store,
  );
  bool _booting = false;
  bool _skippedOnboarding = false;

  @override
  void initState() {
    super.initState();
    if (widget.store != null) {
      _booting = true;
      unawaited(_boot());
    }
  }

  Future<void> _boot() async {
    try {
      await _controller.restore();
      await _autoReconnect();
    } on Object {
      // Radio off, permissions missing or a bad store: the app stays usable
      // and the user can connect manually.
    }
    if (mounted) setState(() => _booting = false);
  }

  /// Tries the last radio this phone connected to. A failure is silent; the
  /// onboarding or Chats screen still offers the connect button.
  Future<void> _autoReconnect() async {
    final saved = await _controller.rememberedRadio();
    if (saved == null) return;
    final radio = DiscoveredRadio(
      id: saved.id,
      name: saved.name,
      device: BluetoothDevice.fromId(saved.id),
    );
    final transport = await BleRadioScanner().connect(radio);
    await _controller.attach(transport);
  }

  @override
  void dispose() {
    // The model is disposed right below, so the controller must not notify it
    // while the link closes.
    unawaited(_controller.disconnect(notifyModel: false));
    unawaited(widget.store?.close());
    if (_ownsModel) _model.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: Strings.appName,
      debugShowCheckedModeBanner: false,
      theme: MeshbaseTheme.dark(),
      darkTheme: MeshbaseTheme.dark(),
      themeMode: ThemeMode.dark,
      home: _booting
          ? const Scaffold(body: Center(child: CircularProgressIndicator()))
          : ListenableBuilder(
              listenable: _model,
              builder: (BuildContext context, Widget? _) {
                final firstRun =
                    widget.store != null &&
                    !_skippedOnboarding &&
                    _model.device == null &&
                    _model.contacts.isEmpty;
                if (firstRun) {
                  return ConnectPage(
                    controller: _controller,
                    onboarding: true,
                    onSkip: () => setState(() => _skippedOnboarding = true),
                  );
                }
                return HomeShell(model: _model, controller: _controller);
              },
            ),
    );
  }
}
