import 'package:material_ui/material_ui.dart';

import '../../app/theme/meshbase_theme.dart';
import '../../app/widgets/mesh_widgets.dart';
import '../../app/widgets/radio_advert_menu.dart';
import '../../core/app_model.dart';
import '../../core/chat_message.dart';
import '../../core/error_text.dart';
import '../../core/radio/radio_controller.dart';
import '../../core/strings.dart';
import '../connect/connect_page.dart';
import 'message_search_page.dart';
import 'thread_route.dart';

/// The chat list: channels first, then direct conversations, each row carrying
/// the last message, its time and an unread badge.
class ChatsPage extends StatelessWidget {
  const ChatsPage({required this.model, this.controller, super.key});

  final AppModel model;
  final RadioController? controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: model,
      builder: (BuildContext context, Widget? _) {
        final entries = model.chatList;
        final channelEntries = entries
            .where(
              (MapEntry<String, ChatMessageView?> e) =>
                  model.isChannelThread(e.key),
            )
            .toList();
        final directEntries = entries
            .where(
              (MapEntry<String, ChatMessageView?> e) =>
                  !model.isChannelThread(e.key),
            )
            .toList();

        return Scaffold(
          appBar: AppBar(
            title: const Text(Strings.tabChats),
            actions: <Widget>[
              if (controller != null)
                IconButton(
                  tooltip: Strings.searchMessagesTitle,
                  icon: const Icon(Icons.search),
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (BuildContext context) => MessageSearchPage(
                        model: model,
                        controller: controller!,
                      ),
                    ),
                  ),
                ),
              _RadioButton(model: model, controller: controller),
              RadioAdvertMenu(model: model, controller: controller),
            ],
          ),
          floatingActionButton: FloatingActionButton(
            tooltip: Strings.newChatTooltip,
            onPressed: () => _pickContact(context),
            child: const Icon(Icons.add),
          ),
          body: entries.isEmpty
              ? EmptyState(
                  icon: Icons.forum_outlined,
                  title: Strings.chatsEmptyTitle,
                  body: Strings.chatsEmptyBody,
                  action: controller == null
                      ? null
                      : FilledButton.icon(
                          onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (BuildContext context) =>
                                  ConnectPage(controller: controller!),
                            ),
                          ),
                          icon: const Icon(Icons.bluetooth_searching),
                          label: const Text(Strings.connectRadio),
                        ),
                )
              : ListView(
                  padding: const EdgeInsets.only(bottom: 88),
                  children: <Widget>[
                    if (model.connection != RadioConnection.connected)
                      StatusBanner(
                        text: model.reconnectSeconds != null
                            ? Strings.reconnectingIn(model.reconnectSeconds!)
                            : model.queuedCount > 0
                            ? Strings.queuedMessagesWaiting(model.queuedCount)
                            : Strings.radioDisconnectedBar,
                        icon: Icons.link_off,
                        action:
                            model.reconnectSeconds != null && controller != null
                            ? TextButton(
                                onPressed: () => controller!.reconnectNow(),
                                child: const Text(Strings.connectNowAction),
                              )
                            : null,
                      ),
                    if (channelEntries.isNotEmpty) ...<Widget>[
                      const SectionHeader(Strings.channelsSection),
                      for (final entry in channelEntries)
                        _ThreadRow(
                          model: model,
                          entry: entry,
                          controller: controller,
                        ),
                    ],
                    if (directEntries.isNotEmpty) ...<Widget>[
                      const SectionHeader(Strings.directMessagesSection),
                      for (final entry in directEntries)
                        _ThreadRow(
                          model: model,
                          entry: entry,
                          controller: controller,
                        ),
                    ],
                    if (entries.isNotEmpty && entries.length <= 1)
                      Padding(
                        padding: const EdgeInsets.all(MeshbaseSpace.xl),
                        child: Text(
                          Strings.noChatContacts,
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                  ],
                ),
        );
      },
    );
  }

  Future<void> _pickContact(BuildContext context) async {
    final contacts = model.contacts
        .where((ContactView c) => c.type == ContactType.chat)
        .toList();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (BuildContext sheetContext) {
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.7,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    MeshbaseSpace.gutter,
                    MeshbaseSpace.xs,
                    MeshbaseSpace.gutter,
                    MeshbaseSpace.sm,
                  ),
                  child: Text(
                    Strings.newChatTitle,
                    style: Theme.of(sheetContext).textTheme.titleMedium,
                  ),
                ),
                if (contacts.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(MeshbaseSpace.xl),
                    child: Text(
                      Strings.noChatContacts,
                      style: Theme.of(sheetContext).textTheme.bodyMedium
                          ?.copyWith(color: MeshbaseColors.textSecondary),
                    ),
                  )
                else
                  Flexible(
                    child: ListView(
                      shrinkWrap: true,
                      children: <Widget>[
                        for (final contact in contacts)
                          ListTile(
                            leading: MeshAvatar(seed: contact.displayName),
                            title: Text(contact.displayName),
                            subtitle: Text(contact.pathLabel),
                            onTap: () {
                              Navigator.of(sheetContext).pop();
                              _openThread(context, contact.key);
                            },
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _openThread(BuildContext context, String threadKey) {
    model.markRead(threadKey);
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (BuildContext context) => ThreadRoute(
          model: model,
          threadKey: threadKey,
          controller: controller,
        ),
      ),
    );
  }
}

/// The radio state button in the Chats app bar. White and disabled-looking
/// when there is no radio; green when a real radio is connected. Tapping it
/// asks to disconnect when connected, or opens the scan screen otherwise.
class _RadioButton extends StatelessWidget {
  const _RadioButton({required this.model, required this.controller});

  final AppModel model;
  final RadioController? controller;

  bool get _radioConnected => model.connection == RadioConnection.connected;

  @override
  Widget build(BuildContext context) {
    final connected = _radioConnected;
    final canTap = connected || controller != null;
    return Padding(
      padding: const EdgeInsets.only(right: 10),
      child: IconButton(
        tooltip: connected
            ? Strings.connectedTooltip
            : Strings.notConnectedTooltip,
        onPressed: canTap ? () => _onPressed(context) : null,
        icon: Icon(
          connected ? Icons.bluetooth_connected : Icons.bluetooth_disabled,
          size: 20,
          color: connected ? MeshbaseColors.accent : MeshbaseColors.textPrimary,
        ),
      ),
    );
  }

  Future<void> _onPressed(BuildContext context) async {
    if (_radioConnected) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (BuildContext dialogContext) => AlertDialog(
          title: const Text(Strings.disconnectConfirmTitle),
          content: const Text(Strings.disconnectConfirmBody),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text(Strings.cancelAction),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text(Strings.disconnectAction),
            ),
          ],
        ),
      );
      if (confirmed == true) {
        await controller?.disconnect();
      }
      return;
    }
    final scannerController = controller;
    if (scannerController == null) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (BuildContext context) =>
            ConnectPage(controller: scannerController),
      ),
    );
  }
}

class _ThreadRow extends StatelessWidget {
  const _ThreadRow({required this.model, required this.entry, this.controller});

  final AppModel model;
  final MapEntry<String, ChatMessageView?> entry;
  final RadioController? controller;

  Future<void> _toggleFavourite(
    BuildContext context,
    ContactView contact,
  ) async {
    final radio = controller;
    if (radio == null || model.connection != RadioConnection.connected) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text(Strings.noRadioForTools)));
      return;
    }
    try {
      final favourite = await radio.toggleFavourite(contact);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            favourite ? Strings.favouriteAdded : Strings.favouriteRemoved,
          ),
        ),
      );
    } on Object catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(describeError(error))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final key = entry.key;
    final message = entry.value;
    final isChannel = model.isChannelThread(key);
    final isCli = key.startsWith('cli:');
    final contactId = isChannel
        ? null
        : key.substring(isCli ? 'cli:'.length : 'contact:'.length);
    final contact = contactId == null ? null : model.contactById(contactId);
    final IconData? avatarIcon = isChannel
        ? Icons.tag
        : isCli ||
              contact?.type == ContactType.repeater ||
              contact?.type == ContactType.sensor
        ? Icons.terminal
        : contact?.type == ContactType.roomServer
        ? Icons.forum_outlined
        : null;
    final title = model.displayTitleFor(key);
    final unread = model.unreadFor(key);
    final preview = message == null
        ? Strings.noMessagesYet
        : isChannel && message.senderName != null && !message.isOutbound
        ? '${message.senderName}: ${message.text}'
        : message.isOutbound
        ? '${Strings.you}: ${message.text}'
        : message.text;

    final hasUnread = unread > 0;
    return ListTile(
      leading: MeshAvatar(seed: title, icon: avatarIcon),
      title: Row(
        children: <Widget>[
          Flexible(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: hasUnread
                  ? theme.textTheme.titleSmall
                  : theme.textTheme.bodyLarge?.copyWith(
                      fontWeight: FontWeight.w500,
                    ),
            ),
          ),
          if (contact?.favourite ?? false) ...<Widget>[
            const SizedBox(width: 4),
            const Icon(Icons.star, size: 14, color: MeshbaseColors.accent),
          ],
        ],
      ),
      subtitle: Text(
        preview,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.bodySmall?.copyWith(
          color: hasUnread
              ? MeshbaseColors.textPrimary
              : MeshbaseColors.textSecondary,
        ),
      ),
      trailing: SizedBox(
        width: 84,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (message != null)
              FittedBox(
                alignment: Alignment.centerRight,
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    if (message.isOutbound &&
                        message.status == MessageStatus.failed) ...<Widget>[
                      const Icon(
                        Icons.error_outline,
                        size: 14,
                        color: MeshbaseColors.danger,
                      ),
                      const SizedBox(width: 3),
                    ],
                    Text(
                      formatListTimestamp(message.time),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: hasUnread
                            ? MeshbaseColors.accent
                            : MeshbaseColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            if (hasUnread) ...<Widget>[
              const SizedBox(height: 4),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Semantics(
                    label: '$unread unread',
                    child: Container(
                      constraints: const BoxConstraints(
                        minWidth: 18,
                        minHeight: 18,
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: MeshbaseColors.accent,
                        borderRadius: BorderRadius.circular(
                          MeshbaseRadius.pill,
                        ),
                      ),
                      child: Text(
                        '$unread',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: MeshbaseColors.ground,
                          letterSpacing: 0,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
      onTap: () {
        model.markRead(key);
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (BuildContext context) => ThreadRoute(
              model: model,
              threadKey: key,
              controller: controller,
            ),
          ),
        );
      },
      onLongPress: contact == null
          ? null
          : () => _toggleFavourite(context, contact),
    );
  }
}
