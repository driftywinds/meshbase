import 'package:material_ui/material_ui.dart';

import '../../app/theme/meshbase_theme.dart';
import '../../core/app_model.dart';
import '../../core/chat_message.dart';
import '../../core/strings.dart';
import 'chat_thread_page.dart';

/// The chat list: channels first, then direct conversations, each row carrying
/// the last message, its time and an unread badge.
class ChatsPage extends StatelessWidget {
  const ChatsPage({required this.model, super.key});

  final AppModel model;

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
          appBar: AppBar(title: const Text(Strings.tabChats)),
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
                        _ThreadRow(model: model, entry: entry),
                    ],
                    if (directEntries.isNotEmpty) ...<Widget>[
                      const _SectionHeader(
                        title: Strings.directMessagesSection,
                      ),
                      for (final entry in directEntries)
                        _ThreadRow(model: model, entry: entry),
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
    final isChannel = model.isChannelThread(threadKey);
    final title = model.displayTitleFor(threadKey);
    final contact = isChannel
        ? null
        : model.contactById(threadKey.substring('contact:'.length));
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (BuildContext context) => ChatThreadPage(
          title: title,
          isChannel: isChannel,
          subtitle: contact?.pathLabel,
          messages: model.messagesFor(threadKey),
          connected: model.connection == RadioConnection.connected,
          onSend: (String text) => model.sendMessage(threadKey, text),
        ),
      ),
    );
  }
}

class _ThreadRow extends StatelessWidget {
  const _ThreadRow({required this.model, required this.entry});

  final AppModel model;
  final MapEntry<String, ChatMessageView?> entry;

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
        final isChannel = model.isChannelThread(key);
        final contact = isChannel
            ? null
            : model.contactById(key.substring('contact:'.length));
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (BuildContext context) => ChatThreadPage(
              title: title,
              isChannel: isChannel,
              subtitle: contact?.pathLabel,
              messages: model.messagesFor(key),
              connected: model.connection == RadioConnection.connected,
              onSend: (String text) => model.sendMessage(key, text),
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
