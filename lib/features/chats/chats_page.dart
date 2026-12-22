import 'package:material_ui/material_ui.dart';

import '../../app/theme/meshbase_theme.dart';
import '../../app/widgets/adaptive_title.dart';
import '../../app/widgets/main_tab_toolbar.dart';
import '../../app/widgets/manual_help.dart';
import '../../app/widgets/mesh_widgets.dart';
import '../../app/widgets/unread_count_badge.dart';
import '../../core/app_model.dart';
import '../../core/chat_library.dart';
import '../../core/chat_message.dart';
import '../../core/error_text.dart';
import '../../core/radio/radio_controller.dart';
import '../../core/reactions.dart';
import '../../core/strings.dart';
import '../connect/connect_page.dart';
import 'chat_thread_page.dart' show deliveryStatusText;
import 'message_search_page.dart';
import 'outbox_page.dart';
import 'retry_delivery.dart';
import 'thread_route.dart';

/// The chat list: channels first, then direct conversations, each row carrying
/// the last message, its time and an unread badge.
class ChatsPage extends StatefulWidget {
  const ChatsPage({
    required this.model,
    this.controller,
    this.library,
    super.key,
  });
  final ChatLibrary? library;

  final AppModel model;
  final RadioController? controller;
  static final _session = Expando<ChatLibrary>();

  @override
  State<ChatsPage> createState() => _ChatsPageState();
}

class _ChatsPageState extends State<ChatsPage> {
  AppModel get model => widget.model;
  RadioController? get controller => widget.controller;
  bool _unreadOnly = false;

  @override
  Widget build(BuildContext context) {
    final strings = context.messages;
    final metadata =
        widget.library ??
        controller?.store?.library ??
        (ChatsPage._session[model] ??= ChatLibrary());
    return ListenableBuilder(
      listenable: Listenable.merge([model, metadata]),
      builder: (BuildContext context, Widget? _) {
        final all = model.chatList;
        final unread = all
            .where(
              (entry) =>
                  model.unreadFor(entry.key) > 0 || metadata.marked(entry.key),
            )
            .toList();
        final visible = _unreadOnly ? unread : all;
        final archived = visible
            .where((e) => metadata.archived(e.key) == true)
            .toList();
        final active = visible.where((e) => metadata.archived(e.key) != true);
        final pins = active.where((e) => metadata.pinned(e.key) == true);
        final entries = active.where((e) => metadata.pinned(e.key) != true);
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

        Widget heading(String title, {required bool first}) => SectionHeader(
          title,
          topPadding: first && archived.isEmpty
              ? MeshbaseSpace.sm
              : MeshbaseSpace.md,
        );
        return Scaffold(
          appBar: AppBar(
            titleSpacing: 12,
            title: AdaptiveTitle(strings.tabChats),
            actions: [
              MainTabToolbar(
                manualTopic: ManualTopic.inbox,
                model: model,
                controller: controller,
                leading: [
                  if (controller != null) ...[
                    IconButton(
                      tooltip: strings.searchMessagesTitle,
                      icon: const Icon(Icons.search),
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          builder: (_) => MessageSearchPage(
                            model: model,
                            controller: controller!,
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: strings.chatsOutbox,
                      icon: Badge(
                        isLabelVisible: model.queuedCount > 0,
                        child: const Icon(Icons.outbox_outlined),
                      ),
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          builder: (_) => OutboxPage(radio: controller!),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
          floatingActionButton: FloatingActionButton(
            // The thread route's composer FAB uses the default tag too; a
            // hero flight between them would animate two default-tagged heroes.
            heroTag: null,
            tooltip: strings.newChatTooltip,
            onPressed: () => _pickContact(context),
            child: const Icon(Icons.add),
          ),
          body: all.isEmpty
              ? EmptyState(
                  icon: Icons.forum_outlined,
                  title: strings.chatsEmptyTitle,
                  body: strings.chatsEmptyBody,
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
                          label: Text(strings.connectRadio),
                        ),
                )
              : ListView(
                  padding: const EdgeInsets.only(bottom: 88),
                  children: <Widget>[
                    if (model.connection != RadioConnection.connected)
                      StatusBanner(
                        text: model.reconnectSeconds != null
                            ? strings.reconnectingIn(model.reconnectSeconds!)
                            : model.queuedCount > 0
                            ? strings.queuedMessagesWaiting(model.queuedCount)
                            : strings.radioDisconnectedBar,
                        icon: Icons.link_off,
                        action:
                            model.reconnectSeconds != null && controller != null
                            ? TextButton(
                                onPressed: () => controller!.reconnectNow(),
                                child: Text(strings.connectNowAction),
                              )
                            : null,
                      ),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: MeshbaseSpace.gutter,
                      ),
                      child: Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: FilterChip(
                          avatar: _unreadOnly
                              ? null
                              : const Icon(
                                  Icons.mark_chat_unread_outlined,
                                  size: 18,
                                ),
                          label: Text(
                            unread.isEmpty
                                ? strings.chatsUnreadNone
                                : strings.chatsUnread(unread.length),
                          ),
                          selected: _unreadOnly,
                          onSelected: (value) =>
                              setState(() => _unreadOnly = value),
                        ),
                      ),
                    ),
                    if (_unreadOnly && unread.isEmpty)
                      Padding(
                        padding: const EdgeInsets.all(MeshbaseSpace.xl),
                        child: Column(
                          children: [
                            Text(
                              strings.chatsAllCaughtUp,
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 12),
                            OutlinedButton(
                              onPressed: () =>
                                  setState(() => _unreadOnly = false),
                              child: Text(strings.chatsShowAllChats),
                            ),
                          ],
                        ),
                      ),
                    if (archived.isNotEmpty)
                      ExpansionTile(
                        key: ValueKey(_unreadOnly),
                        initiallyExpanded: _unreadOnly,
                        shape: const Border(),
                        leading: const Icon(Icons.archive_outlined),
                        title: Text(strings.archivedChats),
                        subtitle: Text(
                          strings.archivedCount(
                            archived.length,
                            archived.fold<int>(
                              0,
                              (total, e) => total + model.unreadFor(e.key),
                            ),
                          ),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        children: [
                          for (final entry in archived)
                            _ThreadRow(
                              model: model,
                              entry: entry,
                              controller: controller,
                              library: metadata,
                            ),
                        ],
                      ),
                    if (pins.isNotEmpty) ...[
                      heading(strings.pinnedChats, first: true),
                      for (final entry in pins)
                        _ThreadRow(
                          model: model,
                          entry: entry,
                          controller: controller,
                          library: metadata,
                        ),
                    ],
                    if (channelEntries.isNotEmpty) ...<Widget>[
                      heading(strings.channelsSection, first: pins.isEmpty),
                      for (final entry in channelEntries)
                        _ThreadRow(
                          model: model,
                          entry: entry,
                          library: metadata,
                          controller: controller,
                        ),
                    ],
                    if (directEntries.isNotEmpty) ...<Widget>[
                      heading(
                        strings.directMessagesSection,
                        first: pins.isEmpty && channelEntries.isEmpty,
                      ),
                      for (final entry in directEntries)
                        _ThreadRow(
                          model: model,
                          entry: entry,
                          library: metadata,
                          controller: controller,
                        ),
                    ],
                    if (!_unreadOnly &&
                        directEntries.isEmpty &&
                        model.contacts.every(
                          (contact) => contact.type != ContactType.chat,
                        ))
                      Padding(
                        padding: const EdgeInsets.all(MeshbaseSpace.xl),
                        child: Text(
                          strings.noChatContacts,
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: context.palette.textSecondary),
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
                    strings.newChatTitle,
                    style: Theme.of(sheetContext).textTheme.titleMedium,
                  ),
                ),
                if (contacts.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(MeshbaseSpace.xl),
                    child: Text(
                      strings.noChatContacts,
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
  const _ThreadRow({
    required this.model,
    required this.entry,
    this.controller,
    this.library,
  });
  final ChatLibrary? library;

  Future<void> _organize(
    BuildContext context,
    String title,
    ChatLibrary data,
    ContactView? contact,
  ) async {
    final key = entry.key;
    final action = await showModalBottomSheet<Future<void> Function()>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SectionHeader(title),
              if (contact != null)
                ListTile(
                  leading: Icon(
                    contact.favourite ? Icons.star : Icons.star_outline,
                  ),
                  title: Text(
                    contact.favourite
                        ? strings.removeFavouriteAction
                        : strings.addFavouriteAction,
                  ),
                  onTap: () => Navigator.pop(
                    sheet,
                    () => _toggleFavourite(context, contact),
                  ),
                ),
              ListTile(
                leading: const Icon(Icons.push_pin_outlined),
                title: Text(
                  data.pinned(key) ? strings.unpinChat : strings.pinChat,
                ),
                onTap: () => Navigator.pop(sheet, () => data.togglePin(key)),
              ),
              ListTile(
                leading: Icon(
                  data.archived(key)
                      ? Icons.unarchive_outlined
                      : Icons.archive_outlined,
                ),
                title: Text(
                  data.archived(key)
                      ? strings.unarchiveChat
                      : strings.archiveChat,
                ),
                onTap: () =>
                    Navigator.pop(sheet, () => data.toggleArchive(key)),
              ),
              if (data.marked(key) || model.unreadFor(key) == 0)
                ListTile(
                  leading: const Icon(Icons.mark_chat_unread_outlined),
                  title: Text(
                    data.marked(key)
                        ? strings.removeReminder
                        : strings.markUnread,
                  ),
                  onTap: () =>
                      Navigator.pop(sheet, () => data.toggleMarked(key)),
                ),
              SwitchListTile(
                secondary: const Icon(Icons.density_small),
                title: Text(strings.compactSpacing),
                value: data.compact(key),
                onChanged: (_) =>
                    Navigator.pop(sheet, () => data.toggleCompact(key)),
              ),
              SectionHeader(strings.chatColor),
              Wrap(
                alignment: WrapAlignment.center,
                children: [
                  IconButton(
                    tooltip: strings.autoColor,
                    icon: const Icon(Icons.autorenew),
                    onPressed: () =>
                        Navigator.pop(sheet, () => data.setTone(key, null)),
                  ),
                  for (final (i, tone) in context.palette.tones.indexed)
                    IconButton(
                      tooltip: strings.colorLabels[i],
                      isSelected: data.tone(key) == i,
                      icon: Icon(Icons.circle, color: tone.foreground),
                      selectedIcon: Icon(
                        Icons.check_circle,
                        color: tone.foreground,
                      ),
                      onPressed: () =>
                          Navigator.pop(sheet, () => data.setTone(key, i)),
                    ),
                ],
              ),
              const SizedBox(height: MeshbaseSpace.sm),
            ],
          ),
        ),
      ),
    );
    if (action == null) return;
    try {
      await action();
    } on Object {
      if (context.mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(strings.chatOrganizeError)));
    }
  }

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
          .showSnackBar(SnackBar(content: Text(strings.noRadioForTools)));
      return;
    }
    try {
      final favourite = await radio.toggleFavourite(contact);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            favourite ? strings.favouriteAdded : strings.favouriteRemoved,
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
    final strings = context.messages;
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
    final reaction = message == null || isCli
        ? null
        : Reaction.parse(message, channel: isChannel);
    final displayText = message == null || isCli
        ? message?.text ?? ''
        : Reaction.preview(message, channel: isChannel);
    final deliverySuffix =
        previewStatus == null || previewStatus == MessageStatus.acknowledged
        ? ''
        : ' · ${deliveryStatusText(previewStatus)}${!isChannel && (previewStatus == MessageStatus.sent || previewStatus == MessageStatus.queued) ? strings.chatsWaitingForACK : ''}';
    final String preview;
    if (message == null) {
      preview = strings.noMessagesYet;
    } else if (reaction != null) {
      final emoji = reaction.emoji;
      if (message.isOutbound) {
        preview = '${strings.reactionsYouReacted(emoji)}$deliverySuffix';
      } else if (isChannel) {
        final sender = message.senderName;
        preview = sender == null
            ? '${strings.reactionsReacted(emoji)}$deliverySuffix'
            : '${model.channelSenderLabel(sender)}: ${strings.reactionsReacted(emoji)}$deliverySuffix';
      } else if (contact != null) {
        preview =
            '${strings.reactionsContactReacted(contact.displayName, emoji)}$deliverySuffix';
      } else {
        // An unresolved contact has no name this app can trust; keep the
        // reaction fact without guessing who made it.
        preview = '${strings.reactionsReacted(emoji)}$deliverySuffix';
      }
    } else if (isChannel && message.senderName != null && !message.isOutbound) {
      preview =
          '${model.channelSenderLabel(message.senderName!)}: $displayText$deliverySuffix';
    } else {
      final ownPreview = message.isOutbound
          ? '${strings.you}: $displayText'
          : displayText;
      preview = '$ownPreview$deliverySuffix';
    }

    final marked = library?.marked(key) == true;
    final hasUnread = unread > 0 || marked;
    final failed =
        message != null &&
        message.isOutbound &&
        message.status?.retryable == true &&
        message.attempt < 255;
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
      onLongPress: library == null
          ? null
          : () => _organize(context, title, library!, contact),
      leading: library == null
          ? MeshAvatar(seed: title, icon: avatarIcon)
          : ExcludeSemantics(
              child: InkWell(
                key: ValueKey(strings.organizeChat(title)),
                customBorder: const CircleBorder(),
                onTap: () => _organize(context, title, library!, contact),
                child: SizedBox.square(
                  dimension: 48,
                  child: Center(
                    child: MeshAvatar(
                      seed: title,
                      icon: avatarIcon,
                      toneIndex: library?.tone(key),
                    ),
                  ),
                ),
              ),
            ),
      title: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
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
                  const SizedBox(width: MeshbaseSpace.xs),
                  Padding(
                    padding: const EdgeInsetsDirectional.only(top: 2),
                    child: Icon(
                      Icons.star,
                      size: 14,
                      color: context.palette.favourite,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (message != null) ...<Widget>[
            const SizedBox(width: MeshbaseSpace.sm),
            if (failed) ...<Widget>[
              Padding(
                padding: const EdgeInsetsDirectional.only(top: 2),
                child: Icon(
                  Icons.error_outline,
                  size: 14,
                  color: context.palette.danger,
                ),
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
      subtitle: Text(
        preview,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.bodySmall?.copyWith(
          color: hasUnread
              ? context.palette.textPrimary
              : context.palette.textSecondary,
        ),
      ),
      trailing: canRetry && !hasUnread
          ? IconButton(
              tooltip: strings.unreadPreviewRetry,
              icon: const Icon(Icons.refresh),
              onPressed: () => reviewRetry(context, model, key, message),
            )
          : marked && unread == 0
          ? Icon(
              Icons.circle,
              size: 12,
              color: context.palette.accent,
              semanticLabel: strings.markedUnread,
            )
          : hasUnread
          ? UnreadCountBadge(
              key: ValueKey<String>('unread-badge-$key'),
              count: unread,
            )
          : null,
    );
  }
}
