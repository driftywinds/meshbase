import 'package:material_ui/material_ui.dart';

import '../../app/theme/meshbase_theme.dart';
import '../../core/radio/radio_controller.dart';
import '../../core/strings.dart';

/// Runs CLI commands on the radio and shows each reply.
class CliConsolePage extends StatefulWidget {
  const CliConsolePage({required this.controller, super.key});

  final RadioController controller;

  @override
  State<CliConsolePage> createState() => _CliConsolePageState();
}

class _CliEntry {
  _CliEntry(this.command);

  final String command;
  String? reply;
}

class _CliConsolePageState extends State<CliConsolePage> {
  final TextEditingController _input = TextEditingController();
  final List<_CliEntry> _entries = <_CliEntry>[];
  bool _busy = false;

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty || _busy) return;
    final entry = _CliEntry(text);
    setState(() {
      _entries.add(entry);
      _busy = true;
    });
    _input.clear();
    try {
      entry.reply = await widget.controller.runCli(text);
    } on Object catch (error) {
      entry.reply = '${Strings.cliErrorPrefix}$error';
    }
    if (!mounted) return;
    setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text(Strings.cliConsoleTitle)),
      body: Column(
        children: <Widget>[
          Expanded(
            child: _entries.isEmpty
                ? const Center(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        Strings.cliWelcome,
                        style: TextStyle(color: MeshbaseColors.textSecondary),
                      ),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.all(12),
                    itemCount: _entries.length,
                    itemBuilder: (BuildContext context, int index) {
                      final entry = _entries[index];
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              '> ${entry.command}',
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                color: MeshbaseColors.accent,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              entry.reply ?? Strings.catchingUp,
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                color: MeshbaseColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: TextField(
                      controller: _input,
                      enabled: !_busy,
                      decoration: const InputDecoration(
                        hintText: Strings.cliHint,
                        border: OutlineInputBorder(),
                      ),
                      onSubmitted: (_) => _send(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: _busy ? null : _send,
                    child: const Text(Strings.sendAction),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
