import 'package:material_ui/material_ui.dart';

import '../../app/theme/meshbase_theme.dart';
import '../../app/widgets/mesh_widgets.dart';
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
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text(Strings.cliConsoleTitle)),
      body: Column(
        children: <Widget>[
          Expanded(
            child: _entries.isEmpty
                ? const EmptyState(
                    icon: Icons.terminal,
                    title: Strings.cliWelcome,
                  )
                : SelectionArea(
                    child: ListView.builder(
                      padding: const EdgeInsets.all(MeshbaseSpace.lg),
                      itemCount: _entries.length,
                      itemBuilder: (BuildContext context, int index) {
                        final entry = _entries[index];
                        return Container(
                          width: double.infinity,
                          margin: const EdgeInsets.only(
                            bottom: MeshbaseSpace.md,
                          ),
                          padding: const EdgeInsets.all(MeshbaseSpace.md),
                          decoration: BoxDecoration(
                            color: MeshbaseColors.surface,
                            borderRadius: BorderRadius.circular(
                              MeshbaseRadius.md,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                '> ${entry.command}',
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  fontFamily: 'monospace',
                                  fontSize: 14,
                                  color: MeshbaseColors.accent,
                                ),
                              ),
                              const SizedBox(height: MeshbaseSpace.xs),
                              Text(
                                entry.reply ?? Strings.catchingUp,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  fontFamily: 'monospace',
                                  fontSize: 14,
                                  color: entry.reply == null
                                      ? MeshbaseColors.textSecondary
                                      : MeshbaseColors.textPrimary,
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
          ),
          Material(
            color: MeshbaseColors.surface,
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  MeshbaseSpace.md,
                  MeshbaseSpace.sm,
                  MeshbaseSpace.md,
                  MeshbaseSpace.sm,
                ),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: TextField(
                        controller: _input,
                        enabled: !_busy,
                        autocorrect: false,
                        enableSuggestions: false,
                        textInputAction: TextInputAction.send,
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 14,
                        ),
                        decoration: const InputDecoration(
                          hintText: Strings.cliHint,
                          isDense: true,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.all(
                              Radius.circular(MeshbaseRadius.pill),
                            ),
                            borderSide: BorderSide.none,
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.all(
                              Radius.circular(MeshbaseRadius.pill),
                            ),
                            borderSide: BorderSide.none,
                          ),
                        ),
                        onSubmitted: (_) => _send(),
                      ),
                    ),
                    const SizedBox(width: MeshbaseSpace.sm),
                    FilledButton(
                      onPressed: _busy ? null : _send,
                      child: const Text(Strings.sendAction),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
