import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:meshcore_protocol/meshcore_protocol.dart' show maxTextLength;

import '../../app/theme/meshbase_theme.dart';
import '../../app/widgets/adaptive_title.dart';
import '../../app/widgets/terminal_widgets.dart';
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
  void initState() {
    super.initState();
    _input.addListener(_onInputChanged);
  }

  @override
  void dispose() {
    _input.removeListener(_onInputChanged);
    _input.dispose();
    super.dispose();
  }

  void _onInputChanged() => setState(() {});

  /// CLI commands share the 160-byte message-text budget
  /// (`maxTextLength`, firmware `MAX_TEXT_LEN`). Over-budget commands are
  /// refused with the draft kept, never truncated.
  bool get _tooLong => utf8.encode(_input.text).length > maxTextLength;

  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty || _busy || _tooLong) return;
    final entry = _CliEntry(text);
    setState(() {
      _entries.add(entry);
      _busy = true;
    });
    _input.clear();
    try {
      entry.reply = await widget.controller.runCli(text);
    } on Object catch (error) {
      entry.reply = '${strings.cliErrorPrefix}$error';
    }
    if (!mounted) return;
    setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.messages;
    final answered = _entries.where((_CliEntry e) => e.reply != null).length;
    return Scaffold(
      backgroundColor: context.palette.terminal,
      appBar: AppBar(
        backgroundColor: context.palette.terminal,
        title: AdaptiveTitle(strings.cliConsoleTitle),
      ),
      body: Column(
        children: <Widget>[
          Expanded(
            child: _entries.isEmpty
                ? TerminalEmpty(text: strings.cliWelcome)
                : TerminalLog(
                    itemCount: _entries.length,
                    revision: _entries.length + answered,
                    itemBuilder: (BuildContext context, int index) {
                      final entry = _entries[index];
                      return TerminalEntry(
                        command: entry.command,
                        reply: entry.reply,
                        pending: entry.reply == null,
                      );
                    },
                  ),
          ),
          TerminalInput(
            controller: _input,
            hint: strings.cliHint,
            enabled: !_busy,
            canSend: !_busy,
            maxBytes: maxTextLength,
            onSubmit: _send,
          ),
        ],
      ),
    );
  }
}
