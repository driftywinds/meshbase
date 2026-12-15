import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/app_model.dart';
import '../core/app_store.dart';
import '../core/radio/radio_controller.dart';
import '../core/strings.dart';
import 'shell/home_shell.dart';
import 'theme/meshbase_theme.dart';

/// The application shell. One dark theme only: see ADR-0002.
class MeshbaseApp extends StatefulWidget {
  const MeshbaseApp({this.model, this.store, super.key});

  /// Injected by tests; the app creates the demo model when omitted.
  final AppModel? model;

  /// The on-device SQLite store; null in tests, so no plugin is needed.
  final AppStore? store;

  @override
  State<MeshbaseApp> createState() => _MeshbaseAppState();
}

class _MeshbaseAppState extends State<MeshbaseApp> {
  late final AppModel _model = widget.model ?? AppModel.demo();
  late final bool _ownsModel = widget.model == null;
  late final RadioController _controller = RadioController(
    _model,
    store: widget.store,
  );

  @override
  void initState() {
    super.initState();
    if (widget.store != null) {
      unawaited(_restore());
    }
  }

  Future<void> _restore() async {
    try {
      await _controller.restore();
    } on Object {
      // A failed restore leaves the demo seed in place; the app stays usable.
    }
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
      home: HomeShell(model: _model, controller: _controller),
    );
  }
}
