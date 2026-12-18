import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:meshcore_protocol/meshcore_protocol.dart' show maxTextLength;

import '../../app/theme/meshbase_theme.dart';
import '../../app/widgets/mesh_widgets.dart';
import '../../app/widgets/terminal_widgets.dart';
import '../../core/app_model.dart';
import '../../core/chat_message.dart';
import '../../core/error_text.dart';
import '../../core/radio/radio_controller.dart';
import '../../core/strings.dart';
import '../contacts/node_tools.dart';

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

  /// Show the byte counter once this few bytes remain.
  static const int _counterThreshold = 60;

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
    await loginToNode(context, controller, contact);
  }

  Future<void> _logout() async {
    final controller = widget.controller;
    final contact = widget.model.contactById(widget.contactId);
    if (controller == null || contact == null) return;
    try {
      await controller.logout(bytesFromHex(contact.publicKeyHex));
      if (mounted) _snack(Strings.loggedOut);
    } on Object catch (error) {
      if (mounted) _snack(describeError(error));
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

        final remaining = maxTextLength - _byteCount;
        final nearLimit = _tooLong || remaining <= _counterThreshold;
        return Scaffold(
          backgroundColor: context.palette.terminal,
          appBar: AppBar(
            backgroundColor: context.palette.terminal,
            title: Text(
              contact == null
                  ? Strings.cliConsoleTitle
                  : '${contact.displayName} · ${Strings.cliPageTitle}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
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
                    ? const TerminalEmpty(text: Strings.cliEmpty)
                    : TerminalLog(
                        itemCount: messages.length,
                        revision: messages.length,
                        itemBuilder: (BuildContext context, int index) {
                          final message = messages[index];
                          final out = message.isOutbound;
                          return TerminalEntry(
                            time: formatMessageTime(message.time),
                            command: message.text,
                            isReply: !out,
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
                TerminalInput(
                  controller: _input,
                  hint: Strings.cliPlaceholder,
                  canSend:
                      canSend && !_tooLong && _input.text.trim().isNotEmpty,
                  enabled: canSend,
                  onSubmit: _send,
                  footnote: nearLimit
                      ? (_tooLong
                            ? Strings.messageTooLong
                            : Strings.bytesLeft(remaining))
                      : null,
                  footnoteColor: _tooLong
                      ? context.palette.danger
                      : context.palette.textSecondary,
                ),
            ],
          ),
        );
      },
    );
  }
}
