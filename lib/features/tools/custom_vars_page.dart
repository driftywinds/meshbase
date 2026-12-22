import 'package:material_ui/material_ui.dart';

import '../../app/theme/meshbase_theme.dart';
import '../../app/widgets/adaptive_title.dart';
import '../../app/widgets/mesh_widgets.dart';
import '../../core/error_text.dart';
import '../../core/radio/radio_controller.dart';
import '../../core/strings.dart';
import '../settings/input_dialog.dart';

/// Reads the radio's custom variables and edits their values.
class CustomVarsPage extends StatefulWidget {
  const CustomVarsPage({required this.controller, super.key});

  final RadioController controller;

  @override
  State<CustomVarsPage> createState() => _CustomVarsPageState();
}

class _CustomVarsPageState extends State<CustomVarsPage> {
  bool _loading = true;
  String? _error;
  Map<String, String> _vars = const <String, String>{};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final vars = await widget.controller.getCustomVars();
      if (!mounted) return;
      setState(() {
        _vars = vars;
        _loading = false;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _error = describeError(error);
        _loading = false;
      });
    }
  }

  Future<void> _edit(String name, String value) async {
    final text = await promptText(
      context,
      title: name,
      initial: value,
      helper: strings.customVarsTitle,
    );
    if (text == null) return;
    try {
      await widget.controller.setCustomVar('$name:$text');
      await _load();
    } on Object catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(describeError(error))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.messages;
    return Scaffold(
      appBar: AppBar(
        title: AdaptiveTitle(strings.customVarsTitle),
        actions: <Widget>[
          IconButton(
            tooltip: strings.refreshAction,
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: _loading
          ? const LoadingView()
          : _error != null
          ? LoadFailure(error: _error!, onRetry: _load)
          : _vars.isEmpty
          ? EmptyState(
              icon: Icons.settings_input_component,
              title: strings.customVarsEmpty,
            )
          : ListView(
              padding: const EdgeInsets.only(
                top: MeshbaseSpace.md,
                bottom: MeshbaseSpace.xxl,
              ),
              children: <Widget>[
                MeshCard(
                  children: <Widget>[
                    for (final entry in _vars.entries)
                      ValueRow(
                        label: entry.key,
                        value: entry.value,
                        onTap: () => _edit(entry.key, entry.value),
                      ),
                  ],
                ),
              ],
            ),
    );
  }
}
