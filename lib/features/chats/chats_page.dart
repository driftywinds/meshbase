import 'package:material_ui/material_ui.dart';

import '../../app/theme/meshbase_theme.dart';
import '../../app/widgets/main_tab_toolbar.dart';
import '../../app/widgets/mesh_widgets.dart';
import '../../core/app_model.dart';
import '../../core/chat_message.dart';
import '../../core/error_text.dart';
import '../../core/radio/radio_controller.dart';
import '../../core/strings.dart';
import '../connect/connect_page.dart';
import 'chat_thread_page.dart' show deliveryStatusText;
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
              MainTabToolbar(model: model, controller: controller),
            ],
          ),
          floatingActionButton: FloatingActionButton(
            // The thread route's composer FAB uses the default tag too; a
            // hero flight between them would animate two default-tagged heroes.
            heroTag: null,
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
                          ?.copyWith(color: context.palette.textSecondary),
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
    final previewStatus = message != null && message.isOutbound
        ? message.status
        : null;
    final ownPreview = message == null
        ? Strings.noMessagesYet
        : message.isOutbound
        ? '${Strings.you}: ${message.text}'
        : message.text;
    final preview = message == null
        ? Strings.noMessagesYet
        : isChannel && message.senderName != null && !message.isOutbound
        ? '${model.channelSenderLabel(message.senderName!)}: ${message.text}'
        : previewStatus == null || previewStatus == MessageStatus.acknowledged
        ? ownPreview
        : '$ownPreview · ${deliveryStatusText(previewStatus)}${previewStatus == MessageStatus.sent || previewStatus == MessageStatus.queued ? ' · Waiting for ACK' : ''}';

    final hasUnread = unread > 0;
    final failed =
        message != null &&
        message.isOutbound &&
        message.status == MessageStatus.failed;
    final linkedContact = contact;
    final canRetry = failed && linkedContact?.type == ContactType.chat;
    return ListTile(
      // One row announces the preview and the unread count together.
      onTap: () {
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
      leading: MeshAvatar(seed: title, icon: avatarIcon),
      title: Row(
        children: <Widget>[
          Flexible(
            child: Text(
              title,
              maxLines: 2,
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
            Icon(Icons.star, size: 14, color: context.palette.accent),
          ],
        ],
      ),
      subtitle: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              preview,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: hasUnread
                    ? context.palette.textPrimary
                    : context.palette.textSecondary,
              ),
            ),
          ),
          if (message != null) ...<Widget>[
            const SizedBox(width: MeshbaseSpace.sm),
            if (failed) ...<Widget>[
              Icon(
                Icons.error_outline,
                size: 14,
                color: context.palette.danger,
              ),
              const SizedBox(width: 3),
            ],
            Text(
              formatListTimestamp(message.time),
              style: theme.textTheme.bodySmall?.copyWith(
                color: hasUnread
                    ? context.palette.accent
                    : context.palette.textSecondary,
              ),
            ),
          ],
        ],
      ),
      trailing: canRetry && !hasUnread
          ? IconButton(
              tooltip: Strings.unreadPreviewRetry,
              icon: const Icon(Icons.refresh),
              onPressed: () => model.retryMessage(key, message.id),
            )
          : hasUnread
          ? _UnreadBadge(
              key: ValueKey<String>('unread-badge-$key'),
              count: unread,
            )
          : null,
    );
  }
}

/// The unread count is a compact, non-interactive Material 3-style pill.
/// It is handed to the [ListTile] as `trailing`, a loose-height slot; nothing
/// in here may expand to fill that slot. The row already announces this label
/// in its own semantics node, so the count text is excluded from semantics.
class _UnreadBadge extends StatelessWidget {
  const _UnreadBadge({super.key, required this.count});

  /// Largest count drawn in full; larger counts collapse to `99+`, matching
  /// the Chats destination badge in the navigation bar. This is a deliberate
  /// app display cap (like Flutter's Badge.count default of 999+) so the pill
  /// stays narrow; [Strings.unreadCountSemantics] still announces the true
  /// count.
  static const int _maxCount = 99;

  final int count;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final label = count > _maxCount ? '$_maxCount+' : '$count';
    return Material(
      // Transparency avoids an extra opaque surface, but inherits the
      // Material 3 default elevation tint; elevation 0 keeps the token colour.
      type: MaterialType.transparency,
      elevation: 0,
      child: Semantics(
        container: false,
        label: Strings.unreadCountSemantics(count),
        child: Container(
          key: const ValueKey<String>('unread-badge-pill'),
          height: 20,
          constraints: const BoxConstraints(minWidth: 20),
          padding: const EdgeInsets.symmetric(horizontal: 6),
          decoration: BoxDecoration(
            color: context.palette.accent,
            borderRadius: BorderRadius.circular(MeshbaseRadius.pill),
          ),
          child: ExcludeSemantics(
            child: Text(
              label,
              maxLines: 1,
              textAlign: TextAlign.center,
              textHeightBehavior: const TextHeightBehavior(
                applyHeightToFirstAscent: false,
                applyHeightToLastDescent: false,
              ),
              style: theme.textTheme.labelSmall?.copyWith(
                color: context.palette.onAccent,
                fontSize: 11,
                height: 1,
                letterSpacing: 0,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
