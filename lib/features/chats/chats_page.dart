import 'package:material_ui/material_ui.dart';

import '../../app/theme/meshbase_theme.dart';
import '../../core/app_model.dart';
import '../../core/chat_message.dart';
import '../../core/radio/radio_controller.dart';
import '../../core/strings.dart';
import '../connect/connect_page.dart';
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
              _RadioButton(model: model, controller: controller),
            ],
          ),
          floatingActionButton: FloatingActionButton(
            tooltip: Strings.newChatTooltip,
            onPressed: () => _pickContact(context),
            child: const Icon(Icons.add),
          ),
          body: entries.isEmpty
              ? const _EmptyChats()
              : ListView(
                  padding: const EdgeInsets.only(bottom: 88),
                  children: <Widget>[
                    if (model.connection != RadioConnection.connected)
                      const _NoticeBar(text: Strings.radioDisconnectedBar),
                    if (channelEntries.isNotEmpty) ...<Widget>[
                      const _SectionHeader(title: Strings.channelsSection),
                      for (final entry in channelEntries)
                        _ThreadRow(
                          model: model,
                          entry: entry,
                          controller: controller,
                        ),
                    ],
                    if (directEntries.isNotEmpty) ...<Widget>[
                      const _SectionHeader(
                        title: Strings.directMessagesSection,
                      ),
                      for (final entry in directEntries)
                        _ThreadRow(
                          model: model,
                          entry: entry,
                          controller: controller,
                        ),
                    ],
                    if (entries.isNotEmpty && entries.length <= 1)
                      const Padding(
                        padding: EdgeInsets.all(16),
                        child: Text(
                          Strings.noChatContacts,
                          style: TextStyle(color: MeshbaseColors.textSecondary),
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
      backgroundColor: MeshbaseColors.surface,
      builder: (BuildContext sheetContext) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  Strings.newChatTitle,
                  style: TextStyle(fontSize: 16),
                ),
              ),
              if (contacts.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Text(Strings.noChatContacts),
                ),
              for (final contact in contacts)
                ListTile(
                  leading: CircleAvatar(
                    backgroundColor: MeshbaseColors.surfaceRaised,
                    child: Text(_initial(contact.name)),
                  ),
                  title: Text(contact.name),
                  subtitle: Text(contact.pathLabel),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _openThread(context, contact.key);
                  },
                ),
            ],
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final key = entry.key;
    final message = entry.value;
    final isChannel = model.isChannelThread(key);
    final title = model.displayTitleFor(key);
    final unread = model.unreadFor(key);
    final preview = message == null
        ? Strings.noMessagesYet
        : isChannel && message.senderName != null && !message.isOutbound
        ? '${message.senderName}: ${message.text}'
        : message.isOutbound
        ? '${Strings.you}: ${message.text}'
        : message.text;

    return ListTile(
      leading: CircleAvatar(
        backgroundColor: MeshbaseColors.surfaceRaised,
        foregroundColor: MeshbaseColors.textPrimary,
        child: Icon(
          isChannel ? Icons.forum_outlined : Icons.person_outline,
          size: 20,
        ),
      ),
      title: Text(title),
      subtitle: Text(
        preview,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.bodySmall?.copyWith(
          color: MeshbaseColors.textSecondary,
        ),
      ),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: <Widget>[
          if (message != null)
            Text(
              formatMessageTime(message.time),
              style: theme.textTheme.bodySmall?.copyWith(
                color: MeshbaseColors.textSecondary,
              ),
            ),
          if (unread > 0) ...<Widget>[
            const SizedBox(height: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(
                color: MeshbaseColors.accent,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '$unread',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: MeshbaseColors.ground,
                ),
              ),
            ),
          ],
        ],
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
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Text(
        title,
        style: Theme.of(context).textTheme.labelSmall
            ?.copyWith(color: MeshbaseColors.textSecondary, letterSpacing: 0.8),
      ),
    );
  }
}

class _NoticeBar extends StatelessWidget {
  const _NoticeBar({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      color: MeshbaseColors.surface,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Text(
        text,
        style: Theme.of(context).textTheme.bodySmall
            ?.copyWith(color: MeshbaseColors.textSecondary),
      ),
    );
  }
}

class _EmptyChats extends StatelessWidget {
  const _EmptyChats();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            const Icon(
              Icons.forum_outlined,
              size: 40,
              color: MeshbaseColors.textSecondary,
            ),
            const SizedBox(height: 16),
            Text(Strings.chatsEmptyTitle, style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            Text(
              Strings.chatsEmptyBody,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: MeshbaseColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String _initial(String name) {
  final trimmed = name.trim();
  return trimmed.isEmpty ? '?' : trimmed[0].toUpperCase();
}
