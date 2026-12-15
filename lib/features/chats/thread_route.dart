import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../app/theme/meshbase_theme.dart';
import '../../core/app_model.dart';
import '../../core/notifications.dart';
import '../../core/radio/radio_controller.dart';
import '../../core/strings.dart';
import '../contacts/contact_edit_page.dart';
import '../contacts/node_tools.dart';
import 'chat_thread_page.dart';

/// The pushed thread screen, kept in step with the live model while open, and
/// the owner of the thread overflow actions.
class ThreadRoute extends StatefulWidget {
  const ThreadRoute({
    required this.model,
    required this.threadKey,
    this.controller,
    super.key,
  });

  final AppModel model;
  final String threadKey;
  final RadioController? controller;

  @override
  State<ThreadRoute> createState() => _ThreadRouteState();
}

class _ThreadRouteState extends State<ThreadRoute> {
  @override
  void initState() {
    super.initState();
    widget.model.activeThread = widget.threadKey;
    widget.model.markRead(widget.threadKey);
    unawaited(ChatNotifications.cancel(widget.threadKey));
  }

  @override
  void dispose() {
    if (widget.model.activeThread == widget.threadKey) {
      widget.model.activeThread = null;
    }
    super.dispose();
  }

  bool get _connected =>
      widget.model.connection == RadioConnection.connected &&
      widget.controller != null;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.model,
      builder: (BuildContext context, Widget? _) {
        final key = widget.threadKey;
        final isChannel = widget.model.isChannelThread(key);
        final contact = isChannel
            ? null
            : widget.model.contactById(key.substring('contact:'.length));
        final cliOnly =
            contact?.type == ContactType.repeater ||
            contact?.type == ContactType.sensor;
        final roomLocked =
            contact != null &&
            contact.type == ContactType.roomServer &&
            !(widget.controller?.isLoggedIn(contact.publicKeyPrefix) ?? false);
        final canSend = !cliOnly && !roomLocked;
        return ChatThreadPage(
          title: widget.model.displayTitleFor(key),
          isChannel: isChannel,
          subtitle: contact?.pathLabel,
          messages: widget.model.messagesFor(key),
          connected: widget.model.connection == RadioConnection.connected,
          composerNotice: cliOnly
              ? Strings.cliOnlyThreadNotice
              : roomLocked
              ? Strings.roomPostNeedsLogin
              : null,
          onSend: canSend
              ? (String text) {
                  final radio = widget.controller;
                  if (radio != null &&
                      widget.model.connection != RadioConnection.connected) {
                    radio.enqueueMessage(key, text);
                  } else {
                    widget.model.sendThreadMessage(key, text);
                  }
                }
              : null,
          onRetry: !isChannel && canSend
              ? (ChatMessageView message) =>
                    widget.model.retryMessage(key, message.id)
              : null,
          onMenuSelected: (String item) =>
              _onMenu(context, item, isChannel, contact),
        );
      },
    );
  }

  Future<void> _onMenu(
    BuildContext context,
    String item,
    bool isChannel,
    ContactView? contact,
  ) async {
    final controller = widget.controller;
    if (item == Strings.clearAllMessages) {
      await _clearMessages(context);
      return;
    }
    if (item == Strings.signedMessages) {
      await _showInfoDialog(
        context,
        Strings.signedMessages,
        Strings.signedMessagesNote,
      );
      return;
    }
    if (item == Strings.pathHashSize) {
      if (!_connected) {
        _snack(context, Strings.noRadioForTools);
        return;
      }
      await showPathHashModeDialog(context, controller!);
      return;
    }
    if (item == Strings.regionScope || item == Strings.fixFloodMode) {
      if (!_connected) {
        _snack(context, Strings.noRadioForTools);
        return;
      }
      await showFloodScopeDialog(context, controller!);
      return;
    }
    if (item == Strings.shareMyContact) {
      if (!_connected) {
        _snack(context, Strings.noRadioForTools);
        return;
      }
      try {
        await controller!.sendSelfAdvert(flood: false);
        if (context.mounted) _snack(context, Strings.advertSent);
      } on Object catch (error) {
        if (context.mounted) _snack(context, '$error');
      }
      return;
    }
    if (isChannel) {
      if (item == Strings.channelInfo) {
        await _channelInfo(context);
      }
      return;
    }
    if (contact == null) return;
    switch (item) {
      case Strings.requestTelemetry:
        if (!_connected) {
          _snack(context, Strings.noRadioForTools);
          return;
        }
        await requestTelemetryAndShow(context, controller!, contact);
      case Strings.setPath:
        if (!_connected) {
          _snack(context, Strings.noRadioForTools);
          return;
        }
        final saved = await Navigator.of(context).push<bool>(
          MaterialPageRoute<bool>(
            builder: (BuildContext context) =>
                ContactEditPage(controller: controller!, contact: contact),
          ),
        );
        if (saved == true && context.mounted) {
          _snack(context, Strings.changeApplied);
        }
      case Strings.resetOutgoingPath:
        if (!_connected) {
          _snack(context, Strings.noRadioForTools);
          return;
        }
        try {
          await controller!.resetContactPath(
            bytesFromHex(contact.publicKeyHex),
          );
          if (context.mounted) _snack(context, Strings.commandSent);
        } on Object catch (error) {
          if (context.mounted) _snack(context, '$error');
        }
    }
  }

  Future<void> _clearMessages(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text(Strings.clearMessagesConfirmTitle),
        content: const Text(Strings.clearMessagesConfirmBody),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text(Strings.cancelAction),
          ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: MeshbaseColors.danger),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text(Strings.clearAllMessages),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    final controller = widget.controller;
    if (controller != null) {
      await controller.clearThread(widget.threadKey);
    } else {
      widget.model.clearThread(widget.threadKey);
    }
  }

  Future<void> _channelInfo(BuildContext context) async {
    final channel = widget.model.channelById(
      widget.threadKey.substring('channel:'.length),
    );
    if (channel == null) return;
    final controller = widget.controller;
    final connected = _connected;
    String? keyHex;
    if (connected) {
      try {
        final info = await controller!.channelInfo(int.parse(channel.id));
        keyHex = hexOf(info.secret);
      } on Object catch (error) {
        if (context.mounted) _snack(context, '$error');
      }
    }
    if (!context.mounted) return;
    final action = await showDialog<String>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: Text(channel.name),
        content: SingleChildScrollView(
          child: SelectableText(
            <String>[
              '${Strings.slotLabel}: ${channel.id}',
              '${Strings.channelHashLabel}: ${channel.hashLabel}',
              '${Strings.channelKeyLabel}: ${keyHex ?? '—'}',
              '${Strings.pathHashModeLabel}: '
                  '${(widget.model.device?.pathHashMode ?? 0) + 1} byte',
            ].join('\n'),
            style: const TextStyle(fontFamily: 'monospace'),
          ),
        ),
        actions: <Widget>[
          if (connected)
            TextButton(
              style: TextButton.styleFrom(
                foregroundColor: MeshbaseColors.danger,
              ),
              onPressed: () => Navigator.of(dialogContext).pop('remove'),
              child: const Text(Strings.removeChannelAction),
            ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text(Strings.cancelAction),
          ),
        ],
      ),
    );
    if (action == 'remove' && context.mounted) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (BuildContext dialogContext) => AlertDialog(
          title: const Text(Strings.removeChannelConfirmTitle),
          content: const Text(Strings.removeChannelConfirmBody),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text(Strings.cancelAction),
            ),
            TextButton(
              style: TextButton.styleFrom(
                foregroundColor: MeshbaseColors.danger,
              ),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text(Strings.removeChannelAction),
            ),
          ],
        ),
      );
      if (confirmed != true || !context.mounted) return;
      try {
        await controller!.saveChannel(
          index: int.parse(channel.id),
          name: '',
          secret: List<int>.filled(16, 0),
        );
        if (context.mounted) Navigator.of(context).pop();
      } on Object catch (error) {
        if (context.mounted) _snack(context, '$error');
      }
    }
  }

  Future<void> _showInfoDialog(
    BuildContext context,
    String title,
    String body,
  ) {
    return showDialog<void>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text(Strings.cancelAction),
          ),
        ],
      ),
    );
  }

  void _snack(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }
}
