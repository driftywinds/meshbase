import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:meshcore_protocol/meshcore_protocol.dart';

import '../../app/theme/meshbase_theme.dart';
import '../../app/widgets/secret_widgets.dart';
import '../../core/app_model.dart';
import '../../core/channel_notifications.dart';
import '../../core/contact_qr.dart';
import '../../core/error_text.dart';
import '../../core/notifications.dart';
import '../../core/radio/radio_controller.dart';
import '../../core/secure_display.dart';
import '../../core/strings.dart';
import '../contacts/contact_detail_page.dart';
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
  int _unreadAtOpen = 0;
  String? _unreadFirstMessageId;

  @override
  void initState() {
    super.initState();
    // Capture the unread count and the row-id-based boundary before markRead
    // clears both the in-memory state and the persisted read mark. The
    // boundary is a message client id, not a timestamp-order anchor, so a
    // slow peer clock cannot move the divider onto a read bubble.
    _unreadAtOpen = widget.model.unreadFor(widget.threadKey);
    _unreadFirstMessageId = widget.model.unreadFirstMessageIdFor(
      widget.threadKey,
    );
    widget.model.activeThread = widget.threadKey;
    unawaited(ChatNotifications.cancel(widget.threadKey));
    // Clearing the unread badge notifies the list behind this route; defer it
    // to after the frame that mounts this route, so no builder is marked dirty
    // during a build.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      widget.model.markRead(widget.threadKey);
    });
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
        final isCli = key.startsWith('cli:');
        final contact = isChannel
            ? null
            : widget.model.contactById(
                key.substring(isCli ? 'cli:'.length : 'contact:'.length),
              );
        final cliOnlyContact =
            contact?.type == ContactType.repeater ||
            contact?.type == ContactType.sensor;
        final loggedIn =
            contact != null &&
            (widget.controller?.isLoggedIn(contact.publicKeyPrefix) ?? false);
        final cliLocked = isCli && !loggedIn;
        final cliUnsupported =
            isCli && !(widget.model.device?.supports(14) ?? true);
        final plainCliOnly = !isCli && cliOnlyContact;
        final roomLocked =
            !isCli &&
            contact != null &&
            contact.type == ContactType.roomServer &&
            !loggedIn;
        final canSend =
            !plainCliOnly && !roomLocked && !cliLocked && !cliUnsupported;
        final channelPrefix = widget.model.device?.nodeName.trim() ?? '';
        final channelBudget =
            maxTextLength - utf8.encode('$channelPrefix: ').length;
        final textBudget = isChannel
            ? (channelBudget > 0 ? channelBudget : 1)
            : isCli
            ? maxTextLength
            : maxDirectTextBytes;
        return ChatThreadPage(
          title: widget.model.displayTitleFor(key),
          isChannel: isChannel,
          isCli: isCli,
          subtitle: isChannel
              ? Strings.channelWarningShort
              : contact?.pathLabel,
          messages: widget.model.messagesFor(key),
          unreadAtOpen: _unreadAtOpen,
          unreadFirstMessageId: _unreadFirstMessageId,
          connected: widget.model.connection == RadioConnection.connected,
          queuedCount: widget.model.queuedCount,
          composerNotice: cliUnsupported
              ? Strings.firmwareUnsupported
              : cliLocked
              ? Strings.cliNeedsLogin
              : plainCliOnly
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
          onRetry: canSend
              ? (ChatMessageView message) =>
                    widget.model.retryMessage(key, message.id)
              : null,
          onContactCardTap: _addContactFromCard,
          onTitleTap: contact == null
              ? null
              : () => _openContact(context, contact),
          onMenuSelected: (String item) =>
              _onMenu(context, item, isChannel, contact),
          onLoadOlder: widget.controller?.store == null
              ? null
              : () => widget.controller!.loadOlderMessages(key),
          muted: widget.model.isMuted(key),
          senderLabelFor: widget.model.channelSenderLabel,
          maxTextBytes: textBudget,
          chatTextSize: widget.model.chatTextSize,
          deliveryStatusDisplay: widget.model.deliveryStatusDisplay,
          mentionContacts: <String>[
            for (final contact in widget.model.contacts)
              contact.claimedNodeName,
          ],
          localNodeName: channelPrefix,
        );
      },
    );
  }

  void _openContact(BuildContext context, ContactView contact) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (BuildContext context) => ContactDetailPage(
          model: widget.model,
          contactId: contact.id,
          controller: widget.controller,
        ),
      ),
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
    if (item == Strings.muteConversation ||
        item == Strings.unmuteConversation) {
      final mute = item == Strings.muteConversation;
      final radio = widget.controller;
      if (radio != null) {
        await radio.setThreadMuted(widget.threadKey, mute);
      } else {
        widget.model.setMuted(widget.threadKey, mute);
      }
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
      await _shareMyContact(context);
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
          if (context.mounted) _snack(context, describeError(error));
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
            style: TextButton.styleFrom(
              foregroundColor: context.palette.danger,
            ),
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

  /// Persists a channel's local notification mode through the same seam as
  /// the existing thread mute. No radio command is involved.
  Future<void> _setChannelNotificationMode(ChannelNotificationMode mode) async {
    final radio = widget.controller;
    if (radio != null) {
      await radio.setThreadNotificationMode(widget.threadKey, mode);
    } else {
      widget.model.setNotificationMode(widget.threadKey, mode);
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
        if (context.mounted) _snack(context, describeError(error));
      }
    }
    if (!context.mounted) return;
    if (keyHex != null &&
        !await SecureDisplay.authenticate(Strings.channelKeyLabel)) {
      if (context.mounted) _snack(context, Strings.screenLockFailed);
      return;
    }
    if (!context.mounted) return;
    if (keyHex != null) await SecureDisplay.protect();
    if (!context.mounted) {
      if (keyHex != null) await SecureDisplay.unprotect();
      return;
    }
    String? action;
    try {
      action = await showDialog<String>(
        context: context,
        builder: (BuildContext dialogContext) => AlertDialog(
          title: Text(channel.name),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                _InfoRow(label: Strings.slotLabel, value: channel.id),
                _InfoRow(
                  label: Strings.channelHashLabel,
                  value: channel.hashLabel,
                ),
                if (keyHex != null)
                  _SecretInfoRow(hex: keyHex)
                else
                  const _InfoRow(label: Strings.channelKeyLabel, value: '—'),
                _InfoRow(
                  label: Strings.pathHashModeLabel,
                  value: '${(widget.model.device?.pathHashMode ?? 0) + 1} byte',
                ),
                _InfoNote(
                  icon: Icons.warning_amber_outlined,
                  iconColor: context.palette.warning,
                  title: Strings.channelInfoWarningTitle,
                  body: Strings.channelWarning,
                ),
                _InfoNote(
                  icon: Icons.gpp_bad_outlined,
                  iconColor: context.palette.danger,
                  title: Strings.channelInfoClaimedNamesTitle,
                  body: Strings.channelInfoClaimedNamesBody,
                ),
                const _InfoNote(
                  icon: Icons.chat_bubble_outline,
                  title: Strings.channelInfoDirectNamesTitle,
                  body: Strings.channelInfoDirectNamesBody,
                ),
                const SizedBox(height: MeshbaseSpace.md),
                ListenableBuilder(
                  listenable: widget.model,
                  builder: (BuildContext context, Widget? _) {
                    final mode = widget.model.notificationModeFor(
                      widget.threadKey,
                    );
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          Strings.channelNotificationsTitle,
                          style: Theme.of(context).textTheme.labelMedium,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          Strings.channelNotificationsNote,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: context.palette.textSecondary),
                        ),
                        const SizedBox(height: MeshbaseSpace.sm),
                        Wrap(
                          spacing: MeshbaseSpace.sm,
                          runSpacing: MeshbaseSpace.xs,
                          children: <Widget>[
                            for (final entry
                                in <(ChannelNotificationMode, String)>[
                                  (
                                    ChannelNotificationMode.all,
                                    Strings.notificationModeAll,
                                  ),
                                  (
                                    ChannelNotificationMode.mentionsOnly,
                                    Strings.notificationModeMentions,
                                  ),
                                  (
                                    ChannelNotificationMode.muted,
                                    Strings.notificationModeMuted,
                                  ),
                                ])
                              ChoiceChip(
                                label: Text(entry.$2),
                                selected: mode == entry.$1,
                                onSelected: (bool selected) {
                                  if (!selected) return;
                                  unawaited(
                                    _setChannelNotificationMode(entry.$1),
                                  );
                                },
                              ),
                          ],
                        ),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
          actions: <Widget>[
            if (connected)
              TextButton(
                style: TextButton.styleFrom(
                  foregroundColor: context.palette.danger,
                ),
                onPressed: () => Navigator.of(dialogContext).pop('remove'),
                child: const Text(Strings.removeChannelAction),
              ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text(Strings.closeAction),
            ),
          ],
        ),
      );
    } finally {
      if (keyHex != null) await SecureDisplay.unprotect();
    }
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
                foregroundColor: context.palette.danger,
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
        if (context.mounted) _snack(context, describeError(error));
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
            child: const Text(Strings.closeAction),
          ),
        ],
      ),
    );
  }

  void _snack(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _shareMyContact(BuildContext context) async {
    if (!_connected) {
      _snack(context, Strings.noRadioForTools);
      return;
    }
    final device = widget.model.device;
    final name = device?.nodeName.trim() ?? '';
    if (device == null || name.isEmpty) {
      _snack(context, Strings.contactShareNoName);
      return;
    }
    final String uri;
    try {
      uri = buildContactQrUri(
        name: name,
        publicKeyHex: device.publicKeyHex,
        type: 1,
      );
    } on ArgumentError {
      _snack(context, Strings.contactShareTooLong);
      return;
    }
    // `sendGroupMessage` prepends "<node name>: " and truncates whatever does
    // not fit in MAX_TEXT_LEN (`BaseChatMesh.cpp:530-550`). Refuse rather
    // than send a link the firmware would cut in half.
    if (utf8.encode('$name: $uri').length > maxTextLength) {
      _snack(context, Strings.contactShareTooLong);
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text(Strings.shareContactDialogTitle),
        content: Text(Strings.shareContactDialogBody(name)),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text(Strings.cancelAction),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text(Strings.shareAction),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    widget.model.sendThreadMessage(widget.threadKey, uri);
  }

  Future<void> _addContactFromCard(ContactQrData data) async {
    if (!_connected) {
      _snack(context, Strings.noRadioForTools);
      return;
    }
    final key = data.publicKeyHex.toLowerCase();
    final prefix = key.substring(0, 12);
    ContactView? existing;
    ContactView? sameName;
    for (final contact in widget.model.contacts) {
      final sameKey = contact.publicKeyHex.toLowerCase() == key;
      if (sameKey) existing = contact;
      if (!sameKey && contact.name.toLowerCase() == data.name.toLowerCase()) {
        sameName = contact;
      }
    }
    final prefixOwner = widget.model.contactById(prefix);
    final prefixCollision =
        existing == null &&
        prefixOwner != null &&
        prefixOwner.publicKeyHex.toLowerCase() != key;
    if (prefixCollision) {
      _snack(context, Strings.contactCardPrefixCollision);
      return;
    }
    final first = key.substring(0, 8);
    final last = key.substring(key.length - 8);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text(Strings.addContactTitle),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(Strings.addContactFromCardBody(data.name)),
            const SizedBox(height: MeshbaseSpace.sm),
            SelectableText(
              Strings.contactCardVerifyKey(first, last),
              style: const TextStyle(fontFamily: 'monospace'),
            ),
            if (existing != null) ...<Widget>[
              const SizedBox(height: MeshbaseSpace.sm),
              Text(Strings.contactCardSameKeyUpdate(data.name)),
            ],
            if (sameName != null) ...<Widget>[
              const SizedBox(height: MeshbaseSpace.sm),
              Text(
                Strings.contactCardSameNameWarning(data.name),
                style: TextStyle(color: context.palette.warning),
              ),
            ],
          ],
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text(Strings.cancelAction),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text(Strings.addScannedContactAction),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final radio = widget.controller!;
    final type = switch (data.type) {
      1 => ContactType.chat,
      2 => ContactType.repeater,
      3 => ContactType.roomServer,
      4 => ContactType.sensor,
      _ => ContactType.unknown,
    };
    try {
      if (existing != null) {
        await radio.updateContact(
          radio.contactFrameFor(existing, name: data.name),
        );
      } else {
        await radio.updateContact(
          Contact(
            pubkey: Uint8List.fromList(bytesFromHex(data.publicKeyHex)),
            type: switch (type) {
              ContactType.chat => 1,
              ContactType.repeater => 2,
              ContactType.roomServer => 3,
              ContactType.sensor => 4,
              ContactType.unknown => 0,
            },
            flags: 0,
            outPathLen: 0xFF,
            outPath: Uint8List(64),
            name: data.name,
            lastAdvertTimestamp: 0,
            latE6: 0,
            lonE6: 0,
            lastmod: 0,
          ),
        );
      }
      if (mounted) {
        _snack(
          context,
          existing != null ? Strings.contactQrUpdated : Strings.contactQrAdded,
        );
      }
    } on Object catch (error) {
      if (mounted) _snack(context, describeError(error));
    }
  }
}

/// A label above its monospace, selectable value, for the info dialogs.
class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: MeshbaseSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(label, style: Theme.of(context).textTheme.labelMedium),
          const SizedBox(height: 2),
          SelectableText(
            value,
            style: TextStyle(
              fontFamily: 'monospace',
              fontSize: 14,
              color: context.palette.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

/// A titled explanation under the channel facts, with the icon that matches
/// the bubble marker where one exists.
class _InfoNote extends StatelessWidget {
  const _InfoNote({
    required this.icon,
    required this.title,
    required this.body,
    this.iconColor,
  });

  final IconData icon;
  final Color? iconColor;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: MeshbaseSpace.xs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(
              icon,
              size: 18,
              color: iconColor ?? context.palette.textSecondary,
            ),
          ),
          const SizedBox(width: MeshbaseSpace.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(title, style: theme.textTheme.labelMedium),
                const SizedBox(height: 2),
                Text(
                  body,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: context.palette.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SecretInfoRow extends StatelessWidget {
  const _SecretInfoRow({required this.hex});

  final String hex;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: MeshbaseSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            Strings.channelKeyLabel,
            style: Theme.of(context).textTheme.labelMedium,
          ),
          const SizedBox(height: 2),
          SensitiveHex(hex: hex),
        ],
      ),
    );
  }
}
