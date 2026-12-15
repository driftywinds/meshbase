import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:meshcore_protocol/meshcore_protocol.dart' show maxTextLength;

import '../../app/theme/meshbase_theme.dart';
import '../../app/widgets/mesh_widgets.dart';
import '../../core/app_model.dart';
import '../../core/chat_message.dart';
import '../../core/radio/radio_controller.dart';
import '../../core/strings.dart';
import '../contacts/node_tools.dart';
import '../settings/input_dialog.dart';

/// The remote CLI transcript for a repeater, sensor or room server.
///
/// Commands are sent as `TXT_TYPE_CLI_COMMAND` (3) and replies arrive as
/// contact messages with `TXT_TYPE_CLI_DATA` (1); those frames live in their
/// own `cli:<contact id>` thread so they do not mix with plain chat.
class CliTranscriptPage extends StatefulWidget {
  const CliTranscriptPage({
    required this.model,
    required this.contactId,
    this.controller,
    super.key,
  });

  final AppModel model;
  final String contactId;
  final RadioController? controller;

  @override
  State<CliTranscriptPage> createState() => _CliTranscriptPageState();
}

class _CliTranscriptPageState extends State<CliTranscriptPage> {
  final TextEditingController _input = TextEditingController();

  String get _threadKey => widget.model.cliThreadKey(widget.contactId);

  @override
  void initState() {
    super.initState();
    widget.model.markRead(_threadKey);
    _input.addListener(_onChanged);
  }

  @override
  void dispose() {
    _input.removeListener(_onChanged);
    _input.dispose();
    super.dispose();
  }

  void _onChanged() => setState(() {});

  int get _byteCount => utf8.encode(_input.text).length;
  bool get _tooLong => _byteCount > maxTextLength;

  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty || _tooLong) return;
    _input.clear();
    widget.model.sendThreadMessage(_threadKey, text);
  }

  Future<void> _login() async {
    final controller = widget.controller;
    final contact = widget.model.contactById(widget.contactId);
    if (controller == null || contact == null) return;
    final password = await promptText(
      context,
      title: Strings.loginAction,
      hint: Strings.passwordHint,
    );
    if (password == null || !mounted) return;
    final prefix = contact.publicKeyPrefix;
    try {
      final event = await sendAndWait<RadioEvent>(
        controller,
        () => controller.login(
          pubkey: bytesFromHex(contact.publicKeyHex),
          password: password,
        ),
        (RadioEvent event) =>
            (event is LoginSucceeded &&
                hexOf(event.info.pubkeyPrefix) == prefix) ||
            (event is LoginFailed && hexOf(event.info.pubkeyPrefix) == prefix),
      );
      if (!mounted) return;
      _snack(
        event is LoginSucceeded ? Strings.loginSuccess : Strings.loginFailed,
      );
    } on Object catch (error) {
      if (mounted) _snack('$error');
    }
  }

  Future<void> _logout() async {
    final controller = widget.controller;
    final contact = widget.model.contactById(widget.contactId);
    if (controller == null || contact == null) return;
    try {
      await controller.logout(bytesFromHex(contact.publicKeyHex));
      if (mounted) _snack(Strings.loggedOut);
    } on Object catch (error) {
      if (mounted) _snack('$error');
    }
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.model,
      builder: (BuildContext context, Widget? _) {
        final contact = widget.model.contactById(widget.contactId);
        final theme = Theme.of(context);
        final connected = widget.model.connection == RadioConnection.connected;
        final loggedIn =
            widget.controller?.isLoggedIn(contact?.publicKeyPrefix ?? '') ??
            false;
        final canSend = connected && loggedIn;
        final messages = widget.model.messagesFor(_threadKey);
        final notice = !connected
            ? Strings.radioDisconnectedBar
            : !loggedIn
            ? Strings.cliNeedsLogin
            : null;

        return Scaffold(
          appBar: AppBar(
            title: Text(
              contact == null
                  ? Strings.cliConsoleTitle
                  : '${contact.name} · ${Strings.cliPageTitle}',
            ),
            actions: <Widget>[
              if (widget.controller != null && connected && contact != null)
                IconButton(
                  tooltip: loggedIn
                      ? Strings.logoutAction
                      : Strings.loginAction,
                  icon: Icon(loggedIn ? Icons.logout : Icons.login),
                  onPressed: loggedIn ? _logout : _login,
                ),
            ],
          ),
          body: Column(
            children: <Widget>[
              Expanded(
                child: messages.isEmpty
                    ? const EmptyState(
                        icon: Icons.terminal,
                        title: Strings.cliEmpty,
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.all(MeshbaseSpace.lg),
                        itemCount: messages.length,
                        itemBuilder: (BuildContext context, int index) {
                          final message = messages[messages.length - 1 - index];
                          final out = message.isOutbound;
                          return Container(
                            width: double.infinity,
                            margin: const EdgeInsets.only(
                              bottom: MeshbaseSpace.md,
                            ),
                            padding: const EdgeInsets.all(MeshbaseSpace.md),
                            decoration: BoxDecoration(
                              color: out
                                  ? MeshbaseColors.accentContainer
                                  : MeshbaseColors.surface,
                              borderRadius: BorderRadius.circular(
                                MeshbaseRadius.md,
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                SelectableText(
                                  out ? '> ${message.text}' : message.text,
                                  style: TextStyle(
                                    fontFamily: 'monospace',
                                    fontSize: 14,
                                    color: out
                                        ? MeshbaseColors.onAccentContainer
                                        : MeshbaseColors.textPrimary,
                                  ),
                                ),
                                const SizedBox(height: MeshbaseSpace.xs),
                                Text(
                                  formatMessageTime(message.time),
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: MeshbaseColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
              if (notice != null)
                StatusBanner(
                  text: notice,
                  icon: connected ? Icons.lock_outline : Icons.link_off,
                )
              else
                SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Padding(
                          padding: const EdgeInsets.only(left: 4, bottom: 2),
                          child: Text(
                            _tooLong
                                ? Strings.messageTooLong
                                : Strings.bytesLeft(maxTextLength - _byteCount),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: _tooLong
                                  ? MeshbaseColors.danger
                                  : MeshbaseColors.textSecondary,
                            ),
                          ),
                        ),
                        Row(
                          children: <Widget>[
                            Expanded(
                              child: TextField(
                                controller: _input,
                                enabled: canSend,
                                decoration: const InputDecoration(
                                  hintText: Strings.cliPlaceholder,
                                  isDense: true,
                                ),
                                onSubmitted: (_) => _send(),
                              ),
                            ),
                            const SizedBox(width: 8),
                            FilledButton(
                              onPressed: canSend && !_tooLong ? _send : null,
                              child: const Text(Strings.sendAction),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
