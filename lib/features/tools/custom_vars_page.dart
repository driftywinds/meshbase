import 'package:material_ui/material_ui.dart';

import '../../app/theme/meshbase_theme.dart';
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
        _error = '$error';
        _loading = false;
      });
    }
  }

  Future<void> _edit(String name, String value) async {
    final text = await promptText(
      context,
      title: name,
      initial: value,
      helper: Strings.customVarsTitle,
    );
    if (text == null) return;
    try {
      await widget.controller.setCustomVar('$name:$text');
      await _load();
    } on Object catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('$error')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(Strings.customVarsTitle),
        actions: <Widget>[
          IconButton(
            tooltip: Strings.refreshAction,
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text('${Strings.loadFailed}: $_error'),
              ),
            )
          : _vars.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  Strings.customVarsEmpty,
                  style: TextStyle(color: MeshbaseColors.textSecondary),
                ),
              ),
            )
          : ListView(
              padding: const EdgeInsets.only(bottom: 24),
              children: <Widget>[
                for (final entry in _vars.entries)
                  ListTile(
                    title: Text(entry.key),
                    trailing: Text(
                      entry.value,
                      style: const TextStyle(
                        color: MeshbaseColors.textSecondary,
                      ),
                    ),
                    onTap: () => _edit(entry.key, entry.value),
                  ),
              ],
            ),
    );
  }
}
