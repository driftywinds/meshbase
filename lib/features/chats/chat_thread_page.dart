import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshcore_protocol/meshcore_protocol.dart';

import '../../app/theme/meshbase_theme.dart';
import '../../app/widgets/adaptive_title.dart';
import '../../app/widgets/manual_help.dart';
import '../../app/widgets/mesh_widgets.dart';
import '../../app/widgets/meshbase_popup_menu_button.dart';
import '../../core/app_model.dart' show ChatChannelView, ContactView;
import '../../core/chat_items.dart';
import '../../core/chat_library.dart';
import '../../core/chat_message.dart';
import '../../core/chat_text_size.dart';
import '../../core/contact_qr.dart';
import '../../core/delivery_status_display.dart';
import '../../core/location/device_location.dart';
import '../../core/mention_autocomplete.dart';
import '../../core/multipart.dart';
import '../../core/numbered_parts.dart';
import '../../core/reactions.dart';
import '../../core/strings.dart';
import '../map/location_picker_page.dart';
import '../settings/quick_replies_page.dart';
import 'composer_drafts.dart';
import 'message_shortcuts.dart';
import 'saved_messages.dart';
import 'share_contact_picker.dart';

export '../../core/chat_message.dart' show ChatMessageView, MessageStatus;

/// Messages from the same sender within this gap read as one group.
const Duration _groupGap = Duration(minutes: 5);

/// Menu identity stays stable even when translated labels coincide.
enum ThreadMenuAction {
  channelSettings(Icons.tune),
  channelInfo(Icons.info_outline),
  pathHashSize(Icons.alt_route),
  regionScope(Icons.public),
  shareMyContact(Icons.share_outlined),
  signedMessages(Icons.draw_outlined),
  requestTelemetry(Icons.sensors),
  setPath(Icons.route_outlined),
  resetOutgoingPath(Icons.link_off),
  fixFloodMode(Icons.hub_outlined),
  muteConversation(Icons.notifications_off_outlined),
  unmuteConversation(Icons.notifications_active_outlined),
  searchThread(Icons.search),
  manual(Icons.help_outline),
  clearAllMessages(Icons.delete_sweep_outlined);

  const ThreadMenuAction(this.icon);

  final IconData icon;

  String get label => switch (this) {
    ThreadMenuAction.channelSettings => strings.channelSettings,
    ThreadMenuAction.channelInfo => strings.channelInfo,
    ThreadMenuAction.pathHashSize => strings.pathHashSize,
    ThreadMenuAction.regionScope => strings.regionScope,
    ThreadMenuAction.shareMyContact => strings.shareMyContact,
    ThreadMenuAction.signedMessages => strings.signedMessages,
    ThreadMenuAction.requestTelemetry => strings.requestTelemetry,
    ThreadMenuAction.setPath => strings.setPath,
    ThreadMenuAction.resetOutgoingPath => strings.resetOutgoingPath,
    ThreadMenuAction.fixFloodMode => strings.fixFloodMode,
    ThreadMenuAction.muteConversation => strings.muteConversation,
    ThreadMenuAction.unmuteConversation => strings.unmuteConversation,
    ThreadMenuAction.searchThread => strings.searchThread,
    ThreadMenuAction.manual => strings.userManual,
    ThreadMenuAction.clearAllMessages => strings.clearAllMessages,
  };
}

/// A pushed conversation route: no bottom navigation, back arrow, title and
/// optional subtitle, overflow in the app bar. Layout and behaviour are
/// described in `docs/chat-thread.md`.
class ChatThreadPage extends StatefulWidget {
  final List<ChatChannelView> channels;
  final ValueChanged<String>? openChannel;
  final List<ContactView> shareContacts;
  final Object? contactDestination;
  final ValueChanged<LatLng>? previewLocation;
  const ChatThreadPage({
    required this.title,
    required this.isChannel,
    this.isCli = false,
    this.subtitle,
    this.messages = const <ChatMessageView>[],
    this.unreadAtOpen = 0,
    this.unreadFirstMessageId,
    this.connected = true,
    this.reconnectSeconds,
    this.onConnectNow,
    this.queuedCount = 0,
    this.onSend,
    this.onAccept,
    this.onCancelReaction,
    this.onOutbox,
    this.onRetry,
    this.onContactCardTap,
    this.channels = const [],
    this.openChannel,
    this.shareContacts = const [],
    this.contactDestination,
    this.previewLocation,
    this.onMenuSelected,
    this.onTitleTap,
    this.composerNotice,
    this.onLoadOlder,
    this.maxTextBytes,
    this.muted = false,
    this.senderLabelFor,
    this.contactExists,
    this.chatTextSize = ChatTextSize.defaultSize,
    this.deliveryStatusDisplay = DeliveryStatusDisplay.compact,
    this.mentionContacts = const <String>[],
    this.localNodeName = '',
    this.reactionsEnabled = true,
    required this.threadKey,
    this.library,
    super.key,
  });

  /// Stable route identity (`contact:<id>`, `channel:<id>` or `cli:<id>`).
  /// Unsent drafts are keyed by it, never by the editable display title, so a
  /// rename, advert change or duplicate title cannot move or disclose a draft.
  final bool reactionsEnabled;
  final String threadKey;
  final ChatLibrary? library;

  final String title;
  final bool isChannel;

  /// True for a CLI transcript thread (`cli:<contact id>`), which has no
  /// recipient ACK. Only a direct chat message can be acknowledged.
  final bool isCli;
  final String? subtitle;
  final List<ChatMessageView> messages;

  /// Inbound messages that were unread when the thread opened. Captured before
  /// ThreadRoute marks the thread read; zero shows no unread divider.
  final int unreadAtOpen;

  /// Client id of the earliest unread inbound message by the store's row-id
  /// read mark. The boundary is not derived from sender timestamps, so a slow
  /// peer clock cannot move the divider onto an already-read bubble. Messages
  /// arriving while the thread stays open are not unread and never move it.
  final String? unreadFirstMessageId;

  /// False shows the non-blocking "messages will queue" bar and keeps the
  /// composer enabled.
  final bool connected;

  /// Countdown until the next automatic reconnect; null when none is scheduled.
  final int? reconnectSeconds;

  /// Reconnects immediately when a retry is scheduled, otherwise starts the
  /// radio picker. Null hides the banner action (standalone/preview).
  final VoidCallback? onConnectNow;
  final int queuedCount;

  final ValueChanged<String>? onSend;
  final Future<bool> Function(List<String>)? onAccept;
  final Future<void> Function(String)? onCancelReaction;
  final ValueChanged<String>? onOutbox;
  final ValueChanged<ChatMessageView>? onRetry;
  final ValueChanged<ContactQrData>? onContactCardTap;
  final ValueChanged<ThreadMenuAction>? onMenuSelected;

  /// Tapping the app bar avatar or title opens channel or contact details.
  final VoidCallback? onTitleTap;
  final Future<int> Function()? onLoadOlder;

  /// Message body budget. Channel threads subtract the node name and the
  /// `: ` separator the firmware prepends on air.
  final int? maxTextBytes;
  final bool muted;

  /// App-only size preset for message body text inside bubbles. Timestamps,
  /// sender headers, the composer and app bars ignore it.
  final ChatTextSize chatTextSize;

  /// Compact keeps the existing icon-only delivery state. Descriptive adds
  /// explicit state labels beside the state icon.
  final DeliveryStatusDisplay deliveryStatusDisplay;

  /// Maps a channel sender's claimed node name to a display label. The
  /// controller passes the model's local-alias lookup; standalone widgets
  /// default to the claimed name. This never affects the claimed-sender shield.
  final String Function(String claimedName)? senderLabelFor;

  /// Whether a radio contact backs this contact thread. Null when the widget
  /// has no model to look one up; it must not be inferred from the title.
  final bool? contactExists;

  /// Local contact names offered by the channel composer's `@` autocomplete,
  /// in contact-list order. These are the names a group message would claim
  /// on air, not the app-only display aliases. Recent inbound channel senders
  /// come from the loaded messages; the local node is excluded by name.
  final List<String> mentionContacts;

  /// The local radio node name, kept out of its own mention suggestions.
  final String localNodeName;

  /// When set, shown in place of the composer (CLI-only or logged-out nodes).
  final String? composerNotice;

  @override
  State<ChatThreadPage> createState() => _ChatThreadPageState();
}

class _ChatThreadPageState extends State<ChatThreadPage> {
  ReactionThread _project() => ReactionThread(
    widget.messages,
    channel: widget.isChannel,
    localName: widget.localNodeName,
    peer: widget.title,
    enabled: widget.reactionsEnabled && !widget.isCli,
  );
  late ReactionThread _thread = _project();
  List<ChatMessageView> get _messages => _thread.messages;
  final ScrollController _scroll = ScrollController();
  final Map<Key, GlobalKey> _messageKeys = <Key, GlobalKey>{};
  final GlobalKey _unreadDividerKey = GlobalKey();
  final Set<String> _collapsed = {};
  final Set<String> _selected = {};

  void _toggleSelection(String id) {
    setState(() {
      if (!_selected.remove(id)) _selected.add(id);
    });
  }

  Future<void> _useSelection({required bool save}) async {
    final key = widget.threadKey;
    final selected = Set.of(_selected);
    final text = _messages
        .where((m) => selected.contains(m.id))
        .map((m) => m.text)
        .join('\n');
    if (text.isEmpty) return;
    if (save) {
      try {
        await widget.library!.saveNote(text);
      } on Object {
        if (mounted)
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(strings.chatOrganizeError)));
        return;
      }
      if (mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(strings.messagesSaved)));
    } else {
      await _copy(text);
    }
    if (mounted && key == widget.threadKey)
      setState(() => _selected.removeAll(selected));
  }

  final _composerKey = GlobalKey<_ComposerState>();
  void _reply(ChatMessageView message) {
    final composer = _composerKey.currentState;
    if (composer == null || widget.isCli || message.txtType != 0) return;
    composer.quote(message.text);
    unawaited(_tryHaptic());
  }

  bool _showJump = false;
  bool _showUnreadJump = false;
  bool _loadingOlder = false;
  bool _noMoreOlder = false;
  bool _olderFailed = false;
  String? _revealedTimestampId;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scroll
      ..removeListener(_onScroll)
      ..dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant ChatThreadPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.threadKey != oldWidget.threadKey) _selected.clear();
    if (_selected.isNotEmpty)
      _selected.retainAll(widget.messages.map((m) => m.id).toSet());
    if (oldWidget.threadKey != widget.threadKey) {
      _showJump = false;
      _revealedTimestampId = null;
    }
    _thread = _project();
  }

  /// The jump button appears once the reader has scrolled well above the
  /// newest message. The list is reversed, so offset 0 is the newest.
  void _onScroll() {
    if (!_scroll.hasClients) return;
    final show = _scroll.offset > 480;
    final unread = _scroll.offset > 24;
    if (show != _showJump || unread != _showUnreadJump) {
      setState(() {
        _showJump = show;
        _showUnreadJump = unread;
      });
    }
  }

  void _scrollToLatest() {
    if (!_scroll.hasClients || _scroll.offset <= 0) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _scroll.jumpTo(0);
      return;
    }
    unawaited(
      _scroll.animateTo(
        0,
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
      ),
    );
  }

  /// Moves to the persisted first-unread boundary, or to the top of the loaded
  /// page when that boundary is still in an older history page.
  void _scrollToUnread() {
    if (!_scroll.hasClients) return;
    final unread = _unreadMarker();
    final id = unread.firstUnreadId;
    final key = id == null ? null : ValueKey<String>('message:$id');
    if (!_messages.any((ChatMessageView message) => message.id == id)) {
      // The stored boundary belongs to an older page; the page's explicit
      // 'Unread messages above' marker is the visible destination today.
      if (_scroll.position.pixels > 0.5) _scrollToLatest();
      return;
    }
    // A lazily built reversed list estimates the extent while loading older
    // rows. For an anchor not currently built, a sequence of bounded moves
    // reveals older rows until the unread bubble and its divider come
    // into view. This is an app navigation policy, not a protocol timeout.
    if (_messageKeys[key]?.currentContext == null) {
      unawaited(_scrollToUnreadStep(key));
      return;
    }
    unawaited(_scrollToUnreadStep(key));
  }

  Future<void> _moveTo(ScrollPosition position, double target) async {
    if (MediaQuery.disableAnimationsOf(context)) {
      position.jumpTo(target);
      await WidgetsBinding.instance.endOfFrame;
      return;
    }
    await position.animateTo(
      target,
      duration: const Duration(milliseconds: 120),
      curve: Curves.easeOut,
    );
  }

  Future<void> _scrollToUnreadStep(Key? anchorKey) async {
    if (!mounted || !_scroll.hasClients) return;
    final anchorContext = anchorKey == null
        ? null
        : _messageKeys[anchorKey]?.currentContext;
    final anchor = anchorContext?.findRenderObject();
    final position = _scroll.position;
    if (anchor is RenderBox && anchor.hasSize) {
      final viewport =
          Scrollable.of(anchorContext!).context.findRenderObject()!
              as RenderBox;
      final topEdge =
          (anchor.localToGlobal(Offset.zero) -
                  viewport.localToGlobal(Offset.zero))
              .dy;
      final bottomEdge = topEdge + anchor.size.height;
      final top = viewport.size.height * 0.15;
      final bottom = viewport.size.height - 52;
      double delta = 0;
      if (topEdge < top) delta = topEdge - top;
      if (bottomEdge > bottom) delta = math.min(delta, bottomEdge - bottom);
      final divider = _unreadDividerKey.currentContext?.findRenderObject();
      if (divider is RenderBox && divider.hasSize) {
        final dividerTop =
            (divider.localToGlobal(Offset.zero) -
                    viewport.localToGlobal(Offset.zero))
                .dy;
        if (dividerTop < top) delta = math.max(delta, top - dividerTop);
      }
      if (delta.abs() < 0.5) return;
      final target = (position.pixels + delta).clamp(
        position.minScrollExtent,
        position.maxScrollExtent,
      );
      if ((target - position.pixels).abs() < 0.5) return;
      await _moveTo(position, target);
      if (mounted && _scroll.hasClients) {
        unawaited(_scrollToUnreadStep(anchorKey));
      }
      return;
    }
    const step = 240.0;
    final target = math.min(position.pixels + step, position.maxScrollExtent);
    if (target <= position.pixels) return;
    await _moveTo(position, target);
    if (mounted && _scroll.hasClients)
      unawaited(_scrollToUnreadStep(anchorKey));
  }

  /// Show the timestamp of one tapped bubble and hide any other. A failed
  /// bubble's tap stays a retry; long press opens the details card instead.
  void _revealTimestamp(ChatMessageView message) {
    if (_revealedTimestampId == message.id) return;
    setState(() => _revealedTimestampId = message.id);
  }

  /// Hands [text] to the parent. Returns false when no send handler is wired
  /// (composer locked), so the composer keeps the draft instead of clearing it.
  FutureOr<bool> _send(List<String> parts) {
    final accept = widget.onAccept;
    if (accept != null)
      return accept(parts).then((saved) {
        if (saved && mounted) _scrollToLatest();
        return saved;
      });
    final handler = widget.onSend;
    if (handler == null) return false;
    // The model owns the message and the parent rebuilds this page with it.
    // A local echo here used to create a second, clashing id.
    for (final part in parts) {
      handler.call(part);
    }
    _scrollToLatest();
    return true;
  }

  /// Who has spoken in this channel, from the local history only. The host
  /// protocol carries no participant list; the names are the claimed ones in
  /// the messages this device has seen.
  Future<void> _showParticipants(BuildContext context) async {
    final names =
        <String>{
          for (final message in _messages)
            if (!message.isOutbound &&
                message.senderName != null &&
                message.senderName!.isNotEmpty)
              _senderLabel(message.senderName!),
        }.toList()..sort(
          (String a, String b) => a.toLowerCase().compareTo(b.toLowerCase()),
        );
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (BuildContext sheetContext) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.6,
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              MeshbaseSpace.gutter,
              0,
              MeshbaseSpace.gutter,
              MeshbaseSpace.lg,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  '#${widget.title}',
                  style: Theme.of(sheetContext).textTheme.titleLarge,
                ),
                const SizedBox(height: MeshbaseSpace.xs),
                Text(
                  strings.participantCount(names.length),
                  style: Theme.of(sheetContext).textTheme.bodySmall
                      ?.copyWith(color: context.palette.textSecondary),
                ),
                const SizedBox(height: MeshbaseSpace.sm),
                if (names.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: MeshbaseSpace.xl,
                    ),
                    child: Center(
                      child: Text(
                        strings.noParticipantsFound,
                        style: Theme.of(sheetContext).textTheme.bodyMedium
                            ?.copyWith(color: context.palette.textSecondary),
                      ),
                    ),
                  )
                else
                  Flexible(
                    child: ListView(
                      shrinkWrap: true,
                      children: <Widget>[
                        for (final name in names)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: MeshAvatar(seed: name, size: 36),
                            title: Text(name),
                          ),
                      ],
                    ),
                  ),
                const SizedBox(height: MeshbaseSpace.sm),
                Text(
                  strings.participantsClaimedNote,
                  style: Theme.of(sheetContext).textTheme.bodySmall
                      ?.copyWith(color: context.palette.textSecondary),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<ThreadMenuAction> get _menuItems {
    final mute = widget.muted
        ? ThreadMenuAction.unmuteConversation
        : ThreadMenuAction.muteConversation;
    return widget.isChannel
        ? <ThreadMenuAction>[
            if (widget.library != null) ThreadMenuAction.channelSettings,
            ThreadMenuAction.channelInfo,
            ThreadMenuAction.pathHashSize,
            ThreadMenuAction.regionScope,
            ThreadMenuAction.shareMyContact,
            ThreadMenuAction.signedMessages,
            mute,
            if (widget.library != null) ThreadMenuAction.searchThread,
            ThreadMenuAction.manual,
            ThreadMenuAction.clearAllMessages,
          ]
        : <ThreadMenuAction>[
            mute,
            ThreadMenuAction.requestTelemetry,
            ThreadMenuAction.setPath,
            ThreadMenuAction.resetOutgoingPath,
            ThreadMenuAction.pathHashSize,
            ThreadMenuAction.fixFloodMode,
            ThreadMenuAction.manual,
          ];
  }

  /// Whether [later] belongs to the same visual group as [earlier]: same
  /// sender, same day and close in time. Channel senders are compared by their
  /// claimed name, which is all a channel message carries.
  bool _continues(ChatMessageView earlier, ChatMessageView later) {
    if (earlier.isOutbound != later.isOutbound) return false;
    if (!later.isOutbound &&
        widget.isChannel &&
        earlier.senderName != later.senderName) {
      return false;
    }
    if (!isSameDay(earlier.time, later.time)) return false;
    return later.time.difference(earlier.time).abs() < _groupGap;
  }

  String _senderLabel(String claimedName) =>
      widget.senderLabelFor?.call(claimedName) ?? claimedName;

  /// Claimed channel senders from local history, newest first. This is a
  /// mention suggestion source, not an identity list: the host protocol
  /// carries no participant list and channel names are unverified.
  List<String> _recentInboundSenders() {
    return <String>[
      for (final message in _messages.reversed)
        if (!message.isOutbound &&
            message.senderName != null &&
            message.senderName!.trim().isNotEmpty)
          message.senderName!,
    ];
  }

  /// Haptics are a nicety: a device or a test host without them is fine.
  Future<void> _tryHaptic() async {
    try {
      await HapticFeedback.selectionClick();
    } on Object {
      return;
    }
  }

  Future<void> _copy(String text) async {
    try {
      await Clipboard.setData(ClipboardData(text: text));
    } on Object {
      return;
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(strings.copiedToClipboard)));
  }

  bool _reacting = false;
  Future<void> _undoReaction(ChatMessageView target, String emoji) async {
    if (_reacting || !mounted || !_canReact(target)) return;
    final key = widget.threadKey;
    final original = _thread.mine[(target.id, emoji)];
    if (original == null) return;
    final command = Reaction.undo(original);
    if (_thread.pendingUndo.contains(command) ||
        original.status == MessageStatus.sending)
      return;
    _reacting = true;
    try {
      if (original.status == MessageStatus.queued) {
        await widget.onCancelReaction?.call(original.id);
        return;
      }
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(strings.chatThreadRemoveYourReaction),
          scrollable: true,
          content: Text(strings.chatThreadThisSendsAnotherShortRadioMessage),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(strings.cancelAction),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(strings.chatThreadRemoveReaction),
            ),
          ],
        ),
      );
      if (ok != true ||
          !mounted ||
          widget.threadKey != key ||
          !_canReact(target) ||
          _thread.pendingUndo.contains(command))
        return;
      final current = _thread.mine[(target.id, emoji)];
      if (current == null ||
          current.id != original.id ||
          Reaction.undo(current) != command)
        return;
      if (widget.onAccept != null) {
        await widget.onAccept!([command]);
      } else {
        widget.onSend?.call(command);
      }
    } on Object {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(strings.chatThreadCouldNotRemoveReaction)),
        );
    } finally {
      _reacting = false;
    }
  }

  Widget _reactionChoice(
    BuildContext sheetContext,
    ChatMessageView message,
    String emoji,
  ) {
    final own = _thread.mine[(message.id, emoji)];
    final queued = own?.status == MessageStatus.queued;
    final pending =
        own != null && _thread.pendingUndo.contains(Reaction.undo(own));
    final busy =
        own?.status == MessageStatus.sending ||
        pending ||
        queued && widget.onCancelReaction == null;
    return IconButton(
      style: IconButton.styleFrom(
        minimumSize: const Size.square(kMinInteractiveDimension),
        padding: EdgeInsets.zero,
        visualDensity: VisualDensity.standard,
        backgroundColor: own == null ? null : context.palette.accentContainer,
      ),
      tooltip: pending
          ? strings.chatThreadRemovalQueued
          : queued
          ? strings.chatThreadCancelQueued(emoji)
          : own == null
          ? strings.chatThreadReactWith(emoji)
          : strings.chatThreadRemove(emoji),
      onPressed: busy
          ? null
          : () {
              Navigator.pop(sheetContext);
              unawaited(
                own == null
                    ? _react(message, emoji)
                    : _undoReaction(message, emoji),
              );
            },
      icon: Text(
        emoji,
        style: const TextStyle(fontFamily: 'JoyPixels', fontSize: 22),
      ),
    );
  }

  Future<void> _react(ChatMessageView target, String emoji) async {
    if (_reacting) return;
    final key = widget.threadKey;
    final raw = Reaction.encode(target, emoji, channel: widget.isChannel);
    if (utf8.encode(raw).length > (widget.maxTextBytes ?? maxDirectTextBytes))
      return;
    _reacting = true;
    try {
      if (widget.library?.reactionsAccepted != true) {
        final confirm = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(strings.chatThreadSendAReaction),
            content: SingleChildScrollView(
              child: Text(strings.chatThreadEachReactionSendsAShortRadio),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(strings.cancelAction),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(strings.chatThreadSendReaction),
              ),
            ],
          ),
        );
        if (confirm != true || !mounted || widget.threadKey != key) return;
        await widget.library?.acceptReactions();
      }
      if (!mounted ||
          widget.threadKey != key ||
          !_messages.any((m) => m.id == target.id) ||
          _alreadySent(target, emoji))
        return;
      if (widget.onAccept != null) {
        await widget.onAccept!([raw]);
      } else {
        widget.onSend?.call(raw);
      }
    } on Object {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(strings.chatThreadCouldNotQueueReaction)),
        );
    } finally {
      _reacting = false;
    }
  }

  bool _alreadySent(ChatMessageView target, String emoji) =>
      _thread.mine.containsKey((target.id, emoji));

  bool _canReact(ChatMessageView m) =>
      widget.reactionsEnabled &&
      !widget.isCli &&
      !m.isOutbound &&
      m.txtType == 0 &&
      (widget.onAccept != null || widget.onSend != null) &&
      (!widget.isChannel ||
          (m.senderName?.isNotEmpty == true &&
              !m.senderName!.contains(RegExp(r'[\]\n\r]')))) &&
      !Reaction.isUndo(m) &&
      Reaction.parse(m, channel: widget.isChannel) == null;

  Future<void> _showMessageActions(ChatMessageView message) async {
    unawaited(_tryHaptic());
    final failed = message.status?.retryable == true && message.attempt < 255;
    final direct = !widget.isChannel && !widget.isCli;
    final hasContact = direct && widget.contactExists == true;
    final hasUnresolvedContact = direct && widget.contactExists == false;
    final status = message.status;
    final statusValue = status == null
        ? strings.notReported
        : deliveryStatusText(status);
    final String? statusProvenance;
    if (widget.isChannel) {
      statusProvenance = status == null
          ? strings.messageInfoChannelNoAck
          : strings.messageInfoChannelStatusProvenance;
    } else if (widget.isCli) {
      statusProvenance = status == null
          ? strings.messageInfoCliNoAck
          : strings.messageInfoCliStatusProvenance;
    } else {
      statusProvenance = status == null
          ? null
          : switch (status) {
              MessageStatus.queued => strings.messageInfoStatusQueuedProvenance,
              MessageStatus.sent => strings.messageInfoStatusSentProvenance,
              MessageStatus.acknowledged =>
                strings.messageInfoStatusAcknowledgedProvenance,
              MessageStatus.failed => strings.messageInfoStatusFailedProvenance,
              _ => deliveryStatusSemantics(status),
            };
    }
    final timeValue =
        '${formatDayLabel(message.time)} · ${formatMessageTime(message.time)}';
    final hops = message.pathHopCount;
    final hashSize = message.pathHashSize;
    final isDirectRoute = message.pathLength == 0xFF;
    final pathValue = isDirectRoute
        ? strings.messageInfoPathDirect
        : hops != null && hashSize != null && message.pathLength != null
        ? strings.messageInfoPathValue(hops, hashSize, message.pathLength!)
        : null;
    final showAckTrip =
        direct &&
        status == MessageStatus.acknowledged &&
        message.ackTripTimeMs != null;
    final claimedSender = message.senderName;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (BuildContext sheetContext) {
        final theme = Theme.of(sheetContext);
        final details = <Widget>[
          _MessageInfoRow(
            label: strings.messageInfoTimeLabel,
            value: timeValue,
          ),
          if (message.receivedAt case final received? when !message.isOutbound)
            _MessageInfoRow(
              label: strings.telemetryReceipts,
              value:
                  '${formatDayLabel(received.toLocal())} · ${formatMessageTime(received.toLocal())}:${received.second.toString().padLeft(2, '0')}',
              provenance: strings.chatThreadTheSenderSClockCanDifferFrom,
            ),
          if (message.txtType == 0 && !widget.isCli)
            _MessageInfoRow(
              label: strings.chatThreadMessageText,
              value: strings.chatThreadBytes(utf8.encode(message.text).length),
              provenance: strings.chatThreadUTF8TextOnlyExcludingRadioHeaders,
            ),
          _MessageInfoRow(
            label: strings.messageInfoStatusLabel,
            value: statusValue,
            provenance: statusProvenance,
          ),
          if (!widget.isChannel && message.isOutbound && message.txtType == 0)
            _MessageInfoRow(
              label: strings.messageInfoAttemptLabel,
              // The firmware attempt byte is zero-based: ChatMessageView.attempt
              // defaults to 0 (lib/core/chat_message.dart:42) and the protocol
              // sends attempt 0 for the first try
              // (packages/meshcore_protocol/lib/src/commands.dart:208).
              // AppModel.retryMessage increments it on every retry, so the
              // number of tries is the stored retry count plus one.
              value:
                  message.attempt == 0 && message.status == MessageStatus.queued
                  ? strings.messageInfoNotSentYet
                  : strings.messageInfoAttemptValue(message.attempt + 1),
            ),
          if (widget.isChannel)
            if (message.isOutbound)
              _MessageInfoRow(
                label: strings.messageInfoSenderLabel,
                value: strings.messageInfoYou,
                provenance: strings.messageInfoChannelOutboundProvenance,
              )
            else
              _MessageInfoRow(
                label: strings.messageInfoClaimedSenderLabel,
                value: claimedSender ?? strings.notReported,
                provenance: claimedSender == null
                    ? strings.messageInfoClaimedSenderUnavailable
                    : strings.messageInfoClaimedSenderProvenance,
              )
          else ...<Widget>[
            if (hasContact)
              _MessageInfoRow(
                label: message.isOutbound
                    ? strings.messageInfoToLabel
                    : strings.messageInfoFromLabel,
                value: widget.title,
                provenance: strings.messageInfoDirectProvenance,
              ),
            if (hasUnresolvedContact)
              message.isOutbound
                  ? _MessageInfoRow(
                      label: strings.messageInfoToLabel,
                      value: strings.messageInfoUnknownRecipient,
                      provenance:
                          strings.messageInfoUnresolvedRecipientProvenance,
                    )
                  : _MessageInfoRow(
                      label: strings.messageInfoFromLabel,
                      value: message.frameSenderPrefix == null
                          ? strings.messageInfoUnknownSender
                          : message.frameSenderPrefix!,
                      provenance: message.frameSenderPrefix == null
                          ? strings.messageInfoFrameSenderMissing
                          : strings.messageInfoFrameSenderProvenance,
                    ),
            if (message.senderPrefix != null && !hasUnresolvedContact)
              _MessageInfoRow(
                label: strings.messageInfoSenderPrefixLabel,
                value: message.senderPrefix!,
                provenance: strings.messageInfoSenderPrefixProvenance,
              ),
          ],
          // SNR and incoming route metadata exist only on received messages.
          if (!message.isOutbound) ...<Widget>[
            _MessageInfoRow(
              label: strings.messageInfoSnrLabel,
              value: message.snr == null
                  ? strings.notReported
                  : strings.messageInfoSnrValue(message.snr!),
              provenance: message.snr == null
                  ? strings.messageInfoSnrUnavailable
                  : strings.messageInfoSnrProvenance,
            ),
            _MessageInfoRow(
              label: strings.messageInfoPathLabel,
              value: pathValue ?? strings.notReported,
              provenance: isDirectRoute
                  ? strings.messageInfoPathDirectProvenance
                  : pathValue != null
                  ? strings.messageInfoPathProvenance
                  : strings.messageInfoPathUnavailable,
            ),
          ],
          _MessageInfoRow(
            label: strings.messageInfoAckTripLabel,
            value: showAckTrip
                ? strings.messageInfoAckTripValue(message.ackTripTimeMs!)
                : strings.notReported,
            provenance: showAckTrip
                ? strings.messageInfoAckTripProvenance
                : strings.messageInfoAckTripUnavailable,
          ),
        ];
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.72,
            ),
            // Preview and details scroll together; action tiles stay pinned
            // so large text and short windows cannot clip Copy/Retry.
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(24, 0, 24, 4),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        if (_canReact(message))
                          Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: LayoutBuilder(
                              builder: (context, box) {
                                // Keep six equal tap targets, wrapping in balanced rows on phones.
                                const side = kMinInteractiveDimension;
                                final columns = box.maxWidth >= 6 * side
                                    ? 6
                                    : box.maxWidth >= 3 * side
                                    ? 3
                                    : box.maxWidth >= 2 * side
                                    ? 2
                                    : 1;
                                return Center(
                                  child: SizedBox(
                                    width: side * columns,
                                    child: Wrap(
                                      alignment: WrapAlignment.center,
                                      runSpacing: 4,
                                      children: [
                                        for (final emoji in Reaction.choices)
                                          _reactionChoice(
                                            sheetContext,
                                            message,
                                            emoji,
                                          ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        Text(
                          message.text,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium,
                        ),
                        if (!widget.isCli && message.txtType == 0)
                          for (final item in chatItems(message.text))
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: Icon(switch (item.kind) {
                                ChatItemKind.link => Icons.link,
                                ChatItemKind.coordinates =>
                                  Icons.location_on_outlined,
                                ChatItemKind.phone => Icons.phone_outlined,
                              }),
                              title: Text(
                                item.text,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              trailing: Icon(
                                Icons.copy_outlined,
                                semanticLabel: strings.copyAction,
                              ),
                              onTap: () {
                                Navigator.pop(sheetContext);
                                unawaited(_copy(item.text));
                              },
                            ),
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: details,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const Divider(height: 1),
                Row(
                  children: [
                    Expanded(
                      child: ListTile(
                        leading: const Icon(Icons.copy_outlined),
                        title: Text(strings.copyAction),
                        onTap: () {
                          Navigator.of(sheetContext).pop();
                          unawaited(_copy(message.text));
                        },
                      ),
                    ),
                    if (!widget.isCli &&
                        message.txtType == 0 &&
                        _composerKey.currentState != null)
                      IconButton(
                        tooltip: strings.quoteReply,
                        icon: const Icon(Icons.reply),
                        onPressed: () {
                          Navigator.pop(sheetContext);
                          _reply(message);
                        },
                      ),
                    if (widget.library != null && !widget.isCli)
                      IconButton(
                        tooltip: strings.selectMessages,
                        icon: const Icon(Icons.checklist),
                        onPressed: () {
                          Navigator.pop(sheetContext);
                          _toggleSelection(message.id);
                        },
                      ),
                    if (widget.library case final library?)
                      IconButton(
                        icon: const Icon(Icons.star_outline),
                        selectedIcon: const Icon(Icons.star),
                        isSelected: library.starred(
                          widget.threadKey,
                          message.id,
                        ),
                        tooltip: library.starred(widget.threadKey, message.id)
                            ? strings.unstar
                            : strings.starMessage,
                        onPressed: () async {
                          Navigator.pop(sheetContext);
                          try {
                            await library.toggleStar(
                              widget.threadKey,
                              message.id,
                            );
                          } on Object {
                            if (mounted)
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(strings.chatOrganizeError),
                                ),
                              );
                          }
                        },
                      ),
                    const SizedBox(width: MeshbaseSpace.sm),
                  ],
                ),
                if (widget.onOutbox != null &&
                    message.isOutbound &&
                    !widget.isCli &&
                    (status == MessageStatus.queued ||
                        status == MessageStatus.sending ||
                        status == MessageStatus.sent && direct ||
                        failed))
                  ListTile(
                    leading: const Icon(Icons.outbox_outlined),
                    title: Text(strings.chatThreadViewInOutbox),
                    onTap: () {
                      Navigator.pop(sheetContext);
                      widget.onOutbox!(message.id);
                    },
                  ),
                if (failed && widget.onRetry != null)
                  ListTile(
                    leading: const Icon(Icons.refresh),
                    title: Text(strings.retrySendAction),
                    onTap: () {
                      Navigator.of(sheetContext).pop();
                      widget.onRetry!(message);
                    },
                  ),
                const SizedBox(height: 8),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.messages;
    final theme = Theme.of(context);
    // Keep the compact toolbar for ordinary text. At large scales reserve
    // room for both lines independently, including the path or warning.
    final media = MediaQuery.of(context);
    final titleStyle = theme.textTheme.titleMedium!;
    final subtitleStyle = theme.textTheme.bodySmall!;
    double lineHeight(TextStyle style) =>
        (media.textScaler.scale(style.fontSize ?? 16) * (style.height ?? 1.3))
            .ceilToDouble() +
        2;
    final subtitleHeight = widget.subtitle == null
        ? 0.0
        : lineHeight(subtitleStyle);
    final titleHeight = math.max(52.0 - subtitleHeight, lineHeight(titleStyle));
    final titleRow = Row(
      children: <Widget>[
        MeshAvatar(
          seed: widget.title,
          toneIndex: widget.library?.tone(widget.threadKey),
          icon: widget.isChannel ? Icons.tag : null,
          size: 38,
        ),
        const SizedBox(width: MeshbaseSpace.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              AdaptiveTitle(
                widget.title,
                availableHeight: titleHeight,
                style: titleStyle,
              ),
              if (widget.subtitle != null)
                AdaptiveTitle(
                  widget.subtitle!,
                  availableHeight: subtitleHeight,
                  style: subtitleStyle,
                ),
            ],
          ),
        ),
      ],
    );
    final title = widget.onTitleTap == null
        ? titleRow
        : Semantics(
            button: true,
            child: InkWell(
              onTap: widget.onTitleTap,
              borderRadius: BorderRadius.circular(MeshbaseRadius.md),
              child: titleRow,
            ),
          );

    return Scaffold(
      appBar: _selected.isNotEmpty
          ? AppBar(
              leading: IconButton(
                tooltip: strings.closeAction,
                icon: const Icon(Icons.close),
                onPressed: () => setState(_selected.clear),
              ),
              title: AdaptiveTitle(strings.selectedCount(_selected.length)),
              actions: [
                IconButton(
                  tooltip: strings.copyAction,
                  icon: const Icon(Icons.copy_outlined),
                  onPressed: () => _useSelection(save: false),
                ),
                IconButton(
                  tooltip: strings.saveNote,
                  icon: const Icon(Icons.bookmark_add_outlined),
                  onPressed: () => _useSelection(save: true),
                ),
              ],
            )
          : AppBar(
              titleSpacing: 0,
              toolbarHeight: titleHeight + subtitleHeight + 4,
              title: MediaQuery(data: media, child: title),
              actions: <Widget>[
                if (widget.isChannel)
                  IconButton(
                    icon: const Icon(Icons.group_outlined),
                    tooltip: strings.participantsTooltip,
                    onPressed: () => _showParticipants(context),
                  ),
                MeshbasePopupMenuButton<ThreadMenuAction>(
                  tooltip: strings.moreTooltip,
                  onSelected: (item) {
                    if (item == ThreadMenuAction.manual) {
                      openManual(
                        context,
                        widget.isChannel
                            ? ManualTopic.channels
                            : widget.isCli
                            ? ManualTopic.console
                            : ManualTopic.compose,
                      );
                      return;
                    }
                    widget.onMenuSelected?.call(item);
                  },
                  itemBuilder: (BuildContext context) =>
                      <PopupMenuEntry<ThreadMenuAction>>[
                        for (final item in _menuItems) ...[
                          if (item == ThreadMenuAction.clearAllMessages)
                            const PopupMenuDivider(),
                          PopupMenuItem<ThreadMenuAction>(
                            value: item,
                            child: _MenuRow(action: item),
                          ),
                        ],
                      ],
                ),
              ],
            ),
      body: Column(
        children: <Widget>[
          if (!widget.connected)
            StatusBanner(
              text: widget.reconnectSeconds != null
                  ? strings.reconnectingIn(widget.reconnectSeconds!)
                  : widget.queuedCount > 0
                  ? strings.queuedMessagesWaiting(widget.queuedCount)
                  : strings.radioDisconnectedBar,
              icon: Icons.sensors_off_outlined,
              tone: BannerTone.warning,
              action: widget.onConnectNow == null
                  ? null
                  : TextButton(
                      onPressed: widget.onConnectNow,
                      child: Text(
                        widget.reconnectSeconds != null
                            ? strings.reconnectNowAction
                            : strings.connectNowAction,
                      ),
                    ),
            ),
          Expanded(child: LayoutBuilder(builder: _conversation)),
        ],
      ),
    );
  }

  // Measure space after the keyboard, app bar and any disconnect banner.
  Widget _conversation(BuildContext context, BoxConstraints bounds) {
    return Column(
      children: [
        Expanded(
          child: Stack(
            children: <Widget>[
              Positioned.fill(
                child: _messages.isEmpty
                    ? EmptyState(
                        icon: Icons.chat_bubble_outline,
                        title: strings.threadEmpty(widget.title),
                        body: widget.composerNotice == null
                            ? strings.threadEmptyHint
                            : null,
                      )
                    : _buildList(),
              ),
              Positioned(
                right: MeshbaseSpace.lg,
                bottom: MeshbaseSpace.md,
                child: _JumpToLatest(
                  visible: _showJump,
                  onPressed: _scrollToLatest,
                ),
              ),
              if (widget.unreadAtOpen > 0)
                Positioned(
                  right: MeshbaseSpace.lg,
                  bottom: 76,
                  child: _JumpToLatest(
                    visible: _showUnreadJump,
                    label: strings.jumpToUnreadTooltip,
                    onPressed: _scrollToUnread,
                  ),
                ),
            ],
          ),
        ),
        if (widget.composerNotice != null)
          SafeArea(
            top: false,
            child: StatusBanner(
              text: widget.composerNotice!,
              icon: Icons.lock_outline,
            ),
          )
        else
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: bounds.maxHeight * 0.9),
            child: KeyedSubtree(
              key: ValueKey<String>(widget.threadKey),
              child: _Composer(
                key: _composerKey,
                title: widget.title,
                isChannel: widget.isChannel,
                isCli: widget.isCli,
                draftKey: widget.threadKey,
                availableHeight: bounds.maxHeight,
                shareContacts: widget.shareContacts,
                contactDestination: widget.contactDestination,
                library: widget.library ?? ComposerDrafts.session,
                onSend: _send,
                maxBytes: widget.maxTextBytes ?? maxDirectTextBytes,
                mentionsEnabled: widget.isChannel,
                recentInboundSenders: widget.isChannel
                    ? _recentInboundSenders()
                    : const <String>[],
                mentionContacts: widget.mentionContacts,
                localNodeName: widget.localNodeName,
              ),
            ),
          ),
      ],
    );
  }

  /// The persisted unread boundary is a message client id chosen by the
  /// store's row-id read mark, never by timestamp display order. If that
  /// message is not in the loaded page, the marker waits at the top edge and
  /// moves to the real message once an older page brings it in.
  ({String? firstUnreadId, bool abovePage}) _unreadMarker() {
    final firstId =
        _thread.anchors[widget.unreadFirstMessageId] ??
        widget.unreadFirstMessageId;
    if (widget.unreadAtOpen <= 0 || firstId == null) {
      return (firstUnreadId: null, abovePage: false);
    }
    final loaded = _messages.any(
      (ChatMessageView message) => message.id == firstId,
    );
    return (firstUnreadId: loaded ? firstId : null, abovePage: !loaded);
  }

  Widget _buildList() {
    final count = _messages.length;
    final hidden = <int>{};
    final now = DateTime.now();
    if (_collapsed.isNotEmpty && _selected.isEmpty) {
      for (var i = 0; i < count; i++) {
        final last = _messages[i];
        if (!_collapsed.contains(last.id)) continue;
        final text = joinedChatParts(
          _messages,
          i,
          channel: widget.isChannel,
          groupGap: _groupGap,
        );
        if (text == null) continue;
        final size = int.parse(last.text.substring(1, last.text.indexOf('/')));
        for (var j = i + 1 - size; j < i; j++) {
          hidden.add(j);
        }
      }
    }
    final unread = _unreadMarker();
    final showOlder = widget.onLoadOlder != null && !_noMoreOlder && count > 0;
    return ListView.builder(
      controller: _scroll,
      reverse: true,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.only(top: MeshbaseSpace.sm, bottom: 12),
      itemCount: count + 1,
      itemBuilder: (BuildContext context, int index) {
        if (index == count) {
          if (!showOlder) return const _EndOfHistory();
          if (_olderFailed) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(strings.olderMessagesFailed),
                  TextButton(
                    onPressed: _loadOlder,
                    child: Text(strings.retryOlderAction),
                  ),
                ],
              ),
            );
          }
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(MeshbaseSpace.sm),
              child: TextButton(
                onPressed: _loadingOlder ? null : _loadOlder,
                child: _loadingOlder
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(strings.loadOlderMessages),
              ),
            ),
          );
        }
        // The list is reversed: index 0 is the newest message.
        final i = count - 1 - index;
        final message = _messages[i];
        final combined = widget.isCli
            ? null
            : joinedChatParts(
                _messages,
                i,
                channel: widget.isChannel,
                groupGap: _groupGap,
              );
        final older = i > 0 ? _messages[i - 1] : null;
        final newer = i < count - 1 ? _messages[i + 1] : null;
        final firstInGroup = older == null || !_continues(older, message);
        final lastInGroup = newer == null || !_continues(message, newer);
        final key = ValueKey<String>('message:${message.id}');
        return Column(
          key: _messageKeys.putIfAbsent(key, GlobalKey.new),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            if (unread.abovePage && i == 0)
              KeyedSubtree(
                key: _unreadDividerKey,
                child: _UnreadDivider(label: strings.unreadAbovePage),
              ),
            if (older == null || !isSameDay(older.time, message.time))
              _DaySeparator(label: formatDayLabel(message.time, now: now))
            else if (message.time.difference(older.time) >= _groupGap)
              _TimeDivider(time: message.time),
            if (message.id == unread.firstUnreadId)
              KeyedSubtree(
                key: _unreadDividerKey,
                child: _UnreadDivider(
                  label: strings.unreadMessages(widget.unreadAtOpen),
                ),
              ),
            if (_selected.isEmpty &&
                combined != null &&
                _collapsed.contains(message.id))
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(MeshbaseSpace.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (widget.isChannel)
                        Text(
                          '${message.senderName} · ${strings.channelWarningShort}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      SelectableText(combined),
                      TextButton.icon(
                        icon: const Icon(Icons.unfold_more),
                        label: Text(strings.expandParts),
                        onPressed: () =>
                            setState(() => _collapsed.remove(message.id)),
                      ),
                    ],
                  ),
                ),
              )
            else if (hidden.contains(i))
              const SizedBox.shrink()
            else if (_selected.isNotEmpty)
              CheckboxListTile(
                value: _selected.contains(message.id),
                title: Text(message.text),
                subtitle: Text(
                  '${message.isOutbound ? strings.you : message.senderName ?? widget.title} · ${formatMessageTime(message.time)}',
                ),
                onChanged: (_) => _toggleSelection(message.id),
              )
            else
              _SwipeReply(
                onReply: widget.isCli || message.txtType != 0
                    ? null
                    : () => _reply(message),
                child: _MessageRow(
                  reactors: _thread.byId[message.id],
                  onUndo: _canReact(message)
                      ? (emoji) => unawaited(_undoReaction(message, emoji))
                      : null,
                  removing: {
                    for (final emoji
                        in _thread.byId[message.id]?.keys ?? const <String>[])
                      if (_thread.mine[(message.id, emoji)] case final own?
                          when _thread.pendingUndo.contains(Reaction.undo(own)))
                        emoji,
                  },
                  message: message,
                  isChannel: widget.isChannel,
                  isCli: widget.isCli,
                  firstInGroup: firstInGroup,
                  lastInGroup: lastInGroup,
                  senderLabel: message.senderName == null
                      ? null
                      : _senderLabel(message.senderName!),
                  compact: widget.library?.compact(widget.threadKey) == true,
                  chatTextSize: widget.chatTextSize,
                  deliveryStatusDisplay: widget.deliveryStatusDisplay,
                  card: message.txtType == 0
                      ? parseContactQr(message.text.trim()).data
                      : null,
                  onContactTap: widget.onContactCardTap == null
                      ? null
                      : (data) => widget.onContactCardTap!(data),
                  onRetry: widget.onRetry == null
                      ? null
                      : () => widget.onRetry!(message),
                  showTime: _revealedTimestampId == message.id,
                  onRevealTimestamp: () => _revealTimestamp(message),
                  onLongPress: () => unawaited(_showMessageActions(message)),
                ),
              ),
            if (!widget.isCli &&
                message.txtType == 0 &&
                _selected.isEmpty &&
                !hidden.contains(i))
              MessageShortcuts(
                text: combined != null && _collapsed.contains(message.id)
                    ? combined
                    : message.text,
                channels: widget.channels,
                current: widget.threadKey,
                open: widget.openChannel,
                preview: widget.previewLocation,
                outbound: message.isOutbound,
              ),
            if (combined != null &&
                _selected.isEmpty &&
                !_collapsed.contains(message.id))
              Wrap(
                children: [
                  TextButton.icon(
                    icon: const Icon(Icons.subject),
                    label: Text(strings.readParts),
                    onPressed: () => _readParts(combined),
                  ),
                  IconButton(
                    tooltip: strings.collapseParts,
                    icon: const Icon(Icons.unfold_less),
                    onPressed: () => setState(() => _collapsed.add(message.id)),
                  ),
                ],
              ),
          ],
        );
      },
    );
  }

  Future<void> _readParts(String text) => showDialog<void>(
    context: context,
    builder: (dialog) => AlertDialog(
      title: Text(strings.readParts),
      scrollable: true,
      content: SizedBox(
        width: 360,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              strings.partsHint,
              style: Theme.of(dialog).textTheme.bodySmall,
            ),
            if (widget.isChannel)
              Text(
                strings.channelWarning,
                style: Theme.of(dialog).textTheme.bodySmall,
              ),
            const SizedBox(height: MeshbaseSpace.lg),
            SelectableText(text),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialog),
          child: Text(strings.closeAction),
        ),
        TextButton.icon(
          icon: const Icon(Icons.copy_outlined),
          onPressed: () {
            Navigator.pop(dialog);
            unawaited(_copy(text));
          },
          label: Text(strings.copyAction),
        ),
      ],
    ),
  );

  Future<void> _loadOlder() async {
    final load = widget.onLoadOlder;
    if (load == null || _loadingOlder) return;
    setState(() => _loadingOlder = true);
    int added;
    try {
      added = await load();
    } on Object {
      if (!mounted) return;
      setState(() {
        _loadingOlder = false;
        _olderFailed = true;
      });
      return;
    }
    if (!mounted) return;
    setState(() {
      _loadingOlder = false;
      _olderFailed = false;
      _noMoreOlder = added == 0;
    });
  }
}

/// One overflow row: an icon and the label, the destructive one in danger.
class _MenuRow extends StatelessWidget {
  const _MenuRow({required this.action});

  final ThreadMenuAction action;

  @override
  Widget build(BuildContext context) {
    final destructive = action == ThreadMenuAction.clearAllMessages;
    final color = destructive
        ? context.palette.danger
        : context.palette.textPrimary;
    return Row(
      children: <Widget>[
        Icon(
          action.icon,
          size: 20,
          color: destructive ? color : context.palette.textSecondary,
        ),
        const SizedBox(width: MeshbaseSpace.md),
        Expanded(
          child: Text(
            action.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: color),
          ),
        ),
      ],
    );
  }
}

/// The composer owns its text field, so typing rebuilds only this widget and
/// never the message list.
class _Composer extends StatefulWidget {
  const _Composer({
    super.key,
    required this.title,
    required this.isChannel,
    required this.isCli,
    required this.draftKey,
    required this.availableHeight,
    required this.shareContacts,
    required this.contactDestination,
    required this.library,
    required this.onSend,
    required this.maxBytes,
    required this.mentionsEnabled,
    required this.recentInboundSenders,
    required this.mentionContacts,
    required this.localNodeName,
  });

  /// Name of the conversation this composer sends to; used for the field's
  /// stable semantic label.
  final String title;
  final bool isChannel;

  /// CLI transcript commands use their own firmware text budget, not the
  /// direct-message BLE header allowance.
  final bool isCli;

  final ChatLibrary library;

  /// Draft key: the route's stable thread key, never its title.
  final String draftKey;
  final double availableHeight;
  final List<ContactView> shareContacts;
  final Object? contactDestination;

  /// Returns true when the parent accepted the message.
  final FutureOr<bool> Function(List<String>) onSend;
  final int maxBytes;

  /// Only channel composers offer the local `@[Name] ` convention; direct and
  /// CLI threads keep the plain composer.
  final bool mentionsEnabled;

  /// Claimed channel senders from this device's history, newest first.
  final List<String> recentInboundSenders;

  /// Local contact claimed names, in contact-list order.
  final List<String> mentionContacts;
  final String localNodeName;

  @override
  State<_Composer> createState() => _ComposerState();
}

class _ComposerState extends State<_Composer> {
  /// Show the byte counter once this few bytes remain (or the text is too long).
  static const int _counterThreshold = 60;

  final TextEditingController _controller = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  Future<void> _insert() async {
    final key = widget.draftKey;
    String? chosen;
    while (true) {
      chosen = await showModalBottomSheet<String>(
        context: context,
        builder: (sheet) => SafeArea(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  leading: const Icon(Icons.bookmarks_outlined),
                  title: Text(strings.savedMessages),
                  onTap: () => Navigator.pop(sheet, 'saved'),
                ),
                ListTile(
                  leading: const Icon(Icons.location_on_outlined),
                  title: Text(strings.insertLocation),
                  onTap: () => Navigator.pop(sheet, 'location'),
                ),
                if (widget.shareContacts.isNotEmpty)
                  ListTile(
                    leading: const Icon(Icons.contact_page_outlined),
                    title: Text(strings.shareContactAction),
                    onTap: () => Navigator.pop(sheet, 'contact'),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    MeshbaseSpace.gutter,
                    MeshbaseSpace.md,
                    MeshbaseSpace.sm,
                    MeshbaseSpace.xs,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          strings.templateTitle,
                          style: Theme.of(sheet).textTheme.titleSmall,
                        ),
                      ),
                      TextButton(
                        style: TextButton.styleFrom(
                          minimumSize: const Size.square(
                            MeshbaseTarget.minSize,
                          ),
                        ),
                        onPressed: () => Navigator.pop(sheet, 'edit'),
                        child: Text(strings.editAction),
                      ),
                    ],
                  ),
                ),
                for (final text in widget.library.templates)
                  ListTile(
                    leading: const Icon(Icons.short_text),
                    title: Text(text),
                    onTap: () => Navigator.pop(sheet, 'text:$text'),
                  ),
              ],
            ),
          ),
        ),
      );
      if (!mounted || widget.draftKey != key) return;
      if (chosen != 'edit') break;
      await Navigator.push<void>(
        context,
        MaterialPageRoute<void>(
          builder: (_) => QuickRepliesPage(library: widget.library),
        ),
      );
      if (!mounted || widget.draftKey != key) return;
    }
    if (chosen == null) return;
    if (chosen == 'contact') {
      final recipient = widget.contactDestination;
      final destination = widget.title;
      final uri = await Navigator.push<String>(
        context,
        MaterialPageRoute(
          builder: (_) => ShareContactPicker(
            contacts: widget.shareContacts,
            destination: destination,
            budget: widget.maxBytes,
          ),
        ),
      );
      if (uri != null &&
          mounted &&
          widget.draftKey == key &&
          widget.contactDestination == recipient &&
          widget.title == destination &&
          widget.shareContacts.any(
            (c) => contactLink(c, widget.maxBytes) == uri,
          )) {
        await widget.onSend([uri]);
      }
      return;
    }
    final text = chosen == 'saved'
        ? await Navigator.push(
            context,
            MaterialPageRoute<String>(
              builder: (_) =>
                  SavedMessages(library: widget.library, insert: true),
            ),
          )
        : chosen == 'location'
        ? await _location()
        : chosen.substring('text:'.length);
    if (!mounted || widget.draftKey != key || text == null) return;
    final value = _controller.value;
    final range = value.selection.isValid
        ? value.selection
        : TextSelection.collapsed(offset: value.text.length);
    _controller.value = value
        .replaced(range, text)
        .copyWith(
          selection: TextSelection.collapsed(offset: range.start + text.length),
        );
    _focusNode.requestFocus();
  }

  Future<String?> _location() async {
    final point = await Navigator.push(
      context,
      MaterialPageRoute<LatLng>(
        builder: (_) => const LocationPickerPage(
          service: GeolocatorDeviceLocationService(),
        ),
      ),
    );
    if (!mounted || point == null) return null;
    return previewCoordinates(context, point);
  }

  void quote(String text) {
    final quote = text.trim().split('\n').map((line) => '> $line').join('\n');
    final value = '$quote\n${_controller.text}';
    _controller.value = TextEditingValue(
      text: value,
      selection: TextSelection.collapsed(offset: value.length),
    );
    _focusNode.requestFocus();
  }

  /// Null follows the automatic warning until the user chooses otherwise.
  bool? _showBudgetHelp;
  bool _mentionTooLong = false;

  @override
  void initState() {
    super.initState();
    final draft = widget.library.draft(widget.draftKey);
    if (draft != null) {
      _controller.text = draft;
      _controller.selection = TextSelection.collapsed(offset: draft.length);
    }
    _controller.addListener(_onTextChanged);
    _focusNode.addListener(_onFocusChanged);
  }

  @override
  void didUpdateWidget(covariant _Composer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.draftKey != widget.draftKey) {
      _showBudgetHelp = null;
      // A different thread must never inherit or overwrite this controller.
      _controller.value = TextEditingValue(
        text: widget.library.draft(widget.draftKey) ?? '',
        selection: const TextSelection.collapsed(offset: 0),
      );
    }
  }

  @override
  void dispose() {
    _controller
      ..removeListener(_onTextChanged)
      ..dispose();
    _focusNode
      ..removeListener(_onFocusChanged)
      ..dispose();
    super.dispose();
  }

  void _onFocusChanged() {
    if (mounted) setState(() {});
  }

  /// Per-thread budget explanation: direct threads use the 157-byte BLE-safe
  /// text limit; channels lose the bytes of `node name: ` on air; CLI commands
  /// use the firmware's own text budget before the command type is added.
  String _budgetExplanation() {
    if (widget.isChannel) {
      final prefixBytes = math.max(0, maxTextLength - widget.maxBytes);
      return strings.channelBudgetExplanation(widget.maxBytes, prefixBytes);
    }
    if (widget.isCli) {
      return strings.cliBudgetExplanation(widget.maxBytes);
    }
    return strings.directBudgetExplanation(widget.maxBytes);
  }

  void _onTextChanged() {
    _mentionTooLong = false;
    widget.library.writeDraft(widget.draftKey, _controller.text);
    setState(() {});
  }

  /// The active `@` token at the caret, or null when the caret is not inside
  /// one (or mentions are off for this thread).
  MentionQuery? _activeMention() {
    if (!widget.mentionsEnabled) return null;
    final selection = _controller.selection;
    if (!selection.isValid) return null;
    return findMentionQuery(
      _controller.text,
      selectionStart: selection.start,
      selectionEnd: selection.end,
    );
  }

  List<String> _mentionSuggestions() {
    final mention = _activeMention();
    if (mention == null) return const <String>[];
    return mentionSuggestions(
      query: mention.query,
      recentInboundSenders: widget.recentInboundSenders,
      contactNames: widget.mentionContacts,
      localNodeName: widget.localNodeName,
    );
  }

  /// Accepts one suggestion. The token replaces only the active `@query` and
  /// keeps whatever followed the caret; an over-budget token is refused whole.
  void _acceptMention(String name) {
    final mention = _activeMention();
    if (mention == null) return;
    final insertion = applyMention(
      text: _controller.text,
      query: mention,
      name: name,
      maxBytes: widget.maxBytes,
    );
    if (insertion == null) {
      setState(() => _mentionTooLong = true);
      return;
    }
    _controller.value = TextEditingValue(
      text: insertion.text,
      selection: TextSelection.collapsed(offset: insertion.cursor),
    );
  }

  int get _byteCount => utf8.encode(_controller.text.trim()).length;

  List<String> get _parts {
    final text = _controller.text.trim();
    if (widget.isCli && _byteCount > widget.maxBytes) return const [];
    return splitChatText(text, widget.maxBytes);
  }

  final _saving = <String>{};
  bool get _pending => _saving.contains(_controller.text);

  Future<void> _submit() async {
    if (_pending) return;
    final parts = _parts;
    if (parts.isEmpty) return;
    final original = _controller.text;
    final key = widget.draftKey;
    final library = widget.library;
    final result = widget.onSend(parts);
    if (result is Future<bool>) {
      setState(() => _saving.add(original));
      final saved = await result;
      if (mounted) setState(() => _saving.remove(original));
      if (!saved || library.draft(key) != original) return;
      library.writeDraft(key, '');
      if (!mounted || widget.draftKey != key || _controller.text != original)
        return;
    } else if (!result)
      return;
    library.writeDraft(key, '');
    _controller.clear();
    if (parts.length > 1 && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(strings.multipartAccepted(parts.length))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.messages;
    final theme = Theme.of(context);
    final suggestions = _mentionSuggestions();
    final parts = _parts;
    final multipart = parts.length > 1;
    final text = _controller.text.trim();
    final overhead = multipart
        ? parts.fold<int>(
                0,
                (total, part) => total + utf8.encode(part).length,
              ) -
              _byteCount
        : 0;
    final savings = widget.isCli
        ? 0
        : _byteCount -
              utf8.encode(text.replaceAll(RegExp(r'[ \t]{2,}'), ' ')).length;
    final details = [
      if (multipart) strings.partOverhead(_byteCount, overhead),
      if (savings > 0) strings.extraWhitespace(savings),
      _budgetExplanation(),
    ].join(' ');
    final tooLong = parts.isEmpty && _byteCount > widget.maxBytes;
    final remaining = widget.maxBytes - _byteCount;
    final nearLimit = remaining > 0 && remaining <= _counterThreshold;
    final counterColor = tooLong
        ? context.palette.danger
        : remaining <= 40
        ? context.palette.warning
        : context.palette.textSecondary;
    final counterText = _mentionTooLong
        ? strings.messageTooLongFor(widget.maxBytes)
        : multipart
        ? strings.multipartHint(parts.length)
        : tooLong
        ? strings.bytesOverShorten(-remaining)
        : nearLimit
        ? widget.isCli
              ? strings.bytesLeftShorten(remaining)
              : strings.partBytesLeft(remaining)
        : strings.chatByteCounter(_byteCount, widget.maxBytes);
    final showHelp = _showBudgetHelp ?? (nearLimit || tooLong);
    final palette = context.palette;

    return ColoredBox(
      color: palette.ground,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            MeshbaseSpace.sm,
            MeshbaseSpace.sm,
            MeshbaseSpace.sm,
            MeshbaseSpace.xs,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (suggestions.isNotEmpty)
                Flexible(
                  child: _MentionSuggestions(
                    names: suggestions,
                    onSelected: _acceptMention,
                  ),
                ),
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: widget.availableHeight * 0.55,
                ),
                child: Material(
                  key: const ValueKey('composer-pill'),
                  color: palette.surfaceRaised,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(28),
                    side: tooLong
                        ? BorderSide(color: palette.danger)
                        : BorderSide.none,
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Padding(
                    padding: const EdgeInsets.all(MeshbaseSpace.xs),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        if (!widget.isCli)
                          IconButton(
                            tooltip: strings.insertReply,
                            style: IconButton.styleFrom(
                              fixedSize: const Size.square(
                                MeshbaseTarget.minSize,
                              ),
                            ),
                            onPressed: _insert,
                            color: palette.textPrimary,
                            icon: const Icon(Icons.add_circle_outline),
                          ),
                        Expanded(
                          child: Semantics(
                            label: strings.messageFieldSemantics(widget.title),
                            textField: true,
                            child: TextField(
                              controller: _controller,
                              focusNode: _focusNode,
                              minLines: 1,
                              maxLines: 5,
                              keyboardType: TextInputType.multiline,
                              autofocus:
                                  !widget.isCli && widget.library.focusComposer,
                              textCapitalization:
                                  widget.isCli || widget.library.capitalize
                                  ? TextCapitalization.sentences
                                  : TextCapitalization.none,
                              decoration: InputDecoration(
                                hintText: strings.messageShortPlaceholder,
                                isDense: true,
                                filled: false,
                                contentPadding: EdgeInsetsDirectional.fromSTEB(
                                  widget.isCli ? 16 : 8,
                                  13,
                                  8,
                                  13,
                                ),
                                border: InputBorder.none,
                                enabledBorder: InputBorder.none,
                                focusedBorder: InputBorder.none,
                              ),
                            ),
                          ),
                        ),
                        _SendButton(
                          enabled: !_pending && parts.isNotEmpty,
                          onPressed: _submit,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              // Use the full width for taps without reserving a second button row.
              Flexible(
                child: Semantics(
                  container: true,
                  button: true,
                  liveRegion:
                      multipart || nearLimit || tooLong || _mentionTooLong,
                  label:
                      '${_mentionTooLong || multipart ? counterText : strings.messageByteCounterSemantics(_byteCount, widget.maxBytes)}. $details',
                  child: InkWell(
                    key: const ValueKey<String>('composer-byte-counter'),
                    onTap: () => setState(() => _showBudgetHelp = !showHelp),
                    child: SingleChildScrollView(
                      primary: false,
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 24),
                        padding: const EdgeInsets.symmetric(
                          horizontal: MeshbaseSpace.sm,
                          vertical: 2,
                        ),
                        alignment: AlignmentDirectional.centerEnd,
                        child: ExcludeSemantics(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                counterText,
                                textAlign: TextAlign.end,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: counterColor,
                                ),
                              ),
                              if (showHelp)
                                Padding(
                                  padding: const EdgeInsets.only(top: 2),
                                  child: Text(
                                    details,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: palette.textSecondary,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The local `@` suggestion panel, shown above the channel composer while a
/// mention token is active. It is a typing aid only: nothing here marks a
/// message as a mention on air, and the claimed name is not identity.
class _MentionSuggestions extends StatelessWidget {
  const _MentionSuggestions({required this.names, required this.onSelected});

  final List<String> names;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = context.palette;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: palette.surfaceRaised,
        borderRadius: BorderRadius.circular(MeshbaseRadius.lg),
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 224),
          child: ListView.builder(
            shrinkWrap: true,
            padding: EdgeInsets.zero,
            itemCount: names.length,
            itemBuilder: (BuildContext context, int index) {
              final name = names[index];
              return InkWell(
                key: ValueKey<String>('mention-suggestion-$index'),
                onTap: () => onSelected(name),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    minWidth: MeshbaseTarget.minSize,
                    minHeight: MeshbaseTarget.minSize,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: Row(
                      children: <Widget>[
                        Icon(
                          Icons.alternate_email,
                          size: 18,
                          color: palette.textSecondary,
                        ),
                        const SizedBox(width: MeshbaseSpace.sm),
                        Expanded(
                          child: Text(
                            name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyMedium,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _SendButton extends StatelessWidget {
  const _SendButton({required this.enabled, required this.onPressed});

  final bool enabled;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final strings = context.messages;
    return IconButton(
      tooltip: strings.sendTooltip,
      onPressed: enabled ? onPressed : null,
      style: IconButton.styleFrom(
        fixedSize: const Size.square(MeshbaseTarget.minSize),
        foregroundColor: context.palette.accent,
        disabledForegroundColor: context.palette.textSecondary,
      ),
      icon: const Icon(Icons.send, size: 24),
    );
  }
}

/// The round "back to the newest message" button.
class _JumpToLatest extends StatelessWidget {
  const _JumpToLatest({
    required this.visible,
    required this.onPressed,
    this.label,
  });

  final bool visible;
  final VoidCallback onPressed;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final strings = context.messages;
    return ExcludeSemantics(
      excluding: !visible,
      child: IgnorePointer(
        ignoring: !visible,
        child: AnimatedOpacity(
          opacity: visible ? 1 : 0,
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 160),
          child: Material(
            color: context.palette.surfaceHigh,
            elevation: 3,
            shape: const CircleBorder(),
            child: IconButton(
              tooltip: label ?? strings.jumpToLatestTooltip,
              onPressed: onPressed,
              icon: const Icon(Icons.keyboard_arrow_down),
            ),
          ),
        ),
      ),
    );
  }
}

/// The bottom of loaded scrollback, shown after older pages are exhausted,
/// or when the thread loaded no older-page provider.
class _EndOfHistory extends StatelessWidget {
  const _EndOfHistory();

  @override
  Widget build(BuildContext context) {
    final strings = context.messages;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(MeshbaseSpace.md),
        child: Text(
          strings.endOfHistory,
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ),
    );
  }
}

/// The calendar-day pill shown above the first message of each day.
class _DaySeparator extends StatelessWidget {
  const _DaySeparator({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: MeshbaseSpace.md),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        decoration: BoxDecoration(
          color: context.palette.surface,
          borderRadius: BorderRadius.circular(MeshbaseRadius.pill),
        ),
        child: Text(
          label,
          style: Theme.of(context).textTheme.labelMedium
              ?.copyWith(color: context.palette.textSecondary),
        ),
      ),
    );
  }
}

/// A quiet time stamp where the conversation paused for five minutes or more.
class _TimeDivider extends StatelessWidget {
  const _TimeDivider({required this.time});

  final DateTime time;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: MeshbaseSpace.sm),
        child: Text(
          formatMessageTime(time),
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ),
    );
  }
}

/// The unread boundary: an accent divider with a labelled pill above the first
/// unread inbound message (or at the top of the loaded page when it starts
/// above the page). The label is also the screen-reader announcement.
class _UnreadDivider extends StatelessWidget {
  const _UnreadDivider({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = context.palette;
    return Semantics(
      container: true,
      label: label,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          vertical: MeshbaseSpace.sm,
          horizontal: MeshbaseSpace.lg,
        ),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Divider(color: palette.accent, thickness: 1, height: 1),
            ),
            const SizedBox(width: MeshbaseSpace.sm),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              decoration: BoxDecoration(
                color: palette.accentContainer,
                borderRadius: BorderRadius.circular(MeshbaseRadius.pill),
              ),
              child: ExcludeSemantics(
                child: Text(
                  label,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: palette.onAccentContainer,
                  ),
                ),
              ),
            ),
            const SizedBox(width: MeshbaseSpace.sm),
            Expanded(
              child: Divider(color: palette.accent, thickness: 1, height: 1),
            ),
          ],
        ),
      ),
    );
  }
}

/// The red shield-with-cross beside a channel sender's claimed name. Tooltip
/// and screen-reader label carry the caveat; the inline header stays readable.
class _ClaimedSenderShield extends StatelessWidget {
  const _ClaimedSenderShield();

  @override
  Widget build(BuildContext context) {
    final strings = context.messages;
    return Semantics(
      container: true,
      label: strings.channelClaimedSenderSemantics,
      child: Tooltip(
        message: strings.channelClaimedSenderTooltip,
        child: ExcludeSemantics(
          child: Icon(
            Icons.gpp_bad_outlined,
            size: 15,
            color: context.palette.danger,
          ),
        ),
      ),
    );
  }
}

class _ReactionBadge extends StatelessWidget {
  const _ReactionBadge({
    required this.emoji,
    required this.count,
    required this.onPressed,
  });
  final String emoji;
  final int count;
  final VoidCallback onPressed;
  @override
  Widget build(BuildContext context) {
    final strings = context.messages;
    final shape = StadiumBorder(
      side: BorderSide(
        color: Theme.of(context).scaffoldBackgroundColor,
        width: 2,
      ),
    );
    final icon = Text(
      emoji,
      textScaler: TextScaler.noScaling,
      style: const TextStyle(fontFamily: 'JoyPixels', fontSize: 16, height: 1),
    );
    return Semantics(
      button: true,
      label: strings.chatThreadShowWhoReacted(emoji, count),
      child: Material(
        color: context.palette.surfaceRaised,
        shape: shape,
        child: InkWell(
          customBorder: shape,
          onTap: onPressed,
          child: ExcludeSemantics(
            child: count == 1
                ? SizedBox.square(dimension: 32, child: Center(child: icon))
                : ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 32),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          icon,
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              '$count',
                              style: Theme.of(context).textTheme.labelSmall
                                  ?.copyWith(
                                    color: context.palette.textPrimary,
                                  ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

/// One message: optional avatar and sender header, the bubble, and for a failed
/// send the line that says how to retry.
class _MessageRow extends StatelessWidget {
  final ValueChanged<String>? onUndo;
  final Set<String> removing;
  final Reactors? reactors;
  const _MessageRow({
    this.reactors,
    required this.onUndo,
    required this.removing,
    required this.compact,
    required this.message,
    required this.isChannel,
    this.isCli = false,
    required this.firstInGroup,
    required this.lastInGroup,
    required this.chatTextSize,
    required this.deliveryStatusDisplay,
    required this.onLongPress,
    required this.showTime,
    required this.onRevealTimestamp,
    this.senderLabel,
    this.card,
    this.onContactTap,
    this.onRetry,
  });

  final ChatMessageView message;
  final bool isChannel;
  final bool isCli;
  final bool firstInGroup;
  final bool lastInGroup;
  final ChatTextSize chatTextSize;
  final DeliveryStatusDisplay deliveryStatusDisplay;
  final VoidCallback onLongPress;
  final bool showTime;
  final VoidCallback onRevealTimestamp;
  final String? senderLabel;
  final ContactQrData? card;
  final ValueChanged<ContactQrData>? onContactTap;
  final VoidCallback? onRetry;

  final bool compact;
  static const double _avatarSize = 30;

  @override
  Widget build(BuildContext context) {
    final strings = context.messages;
    final theme = Theme.of(context);
    final out = message.isOutbound;
    final failed = message.status?.retryable == true && message.attempt < 255;
    // Channel messages carry a claimed name and nothing else, so the avatar is
    // a cue for telling names apart, not a statement of identity.
    final showAvatar = isChannel && !out;
    final claimedName = message.senderName;
    final displayName = senderLabel ?? claimedName ?? '';

    final Widget? header = firstInGroup && !out
        ? isChannel
              ? (claimedName == null
                    ? null
                    : Padding(
                        padding: const EdgeInsets.only(left: 12, bottom: 3),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Flexible(
                              child: Text(
                                displayName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.labelLarge?.copyWith(
                                  color: context.palette
                                      .toneFor(displayName)
                                      .foreground,
                                ),
                              ),
                            ),
                            const SizedBox(width: 5),
                            const _ClaimedSenderShield(),
                          ],
                        ),
                      ))
              : (message.senderPrefix == null
                    ? null
                    : Padding(
                        padding: const EdgeInsets.only(left: 12, bottom: 3),
                        child: Text(
                          '${strings.signedSenderLabel}: '
                          '${message.senderPrefix}',
                          style: theme.textTheme.bodySmall,
                        ),
                      ))
        : null;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        12,
        compact ? (firstInGroup ? 3 : 1) : (firstInGroup ? 6 : 2),
        12,
        0,
      ),
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          final reserved = showAvatar ? _avatarSize + MeshbaseSpace.sm : 0.0;
          final maxBubble = math.min(
            (constraints.maxWidth - reserved) * 0.84,
            560.0,
          );
          final queued = out && message.status == MessageStatus.queued;
          final waitingText = Text(
            deliveryStatusText(MessageStatus.queued),
            style: theme.textTheme.bodySmall?.copyWith(
              color: context.palette.warning,
            ),
          );
          final waiting = Semantics(
            container: true,
            label: deliveryStatusSemantics(MessageStatus.queued),
            child: ExcludeSemantics(child: waitingText),
          );
          final column = Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: out
                ? CrossAxisAlignment.end
                : CrossAxisAlignment.start,
            children: <Widget>[
              ?header,
              GestureDetector(
                key: ValueKey<String>('message-body-${message.id}'),
                behavior: HitTestBehavior.opaque,
                onTap: failed ? onRetry : onRevealTimestamp,
                onLongPress: onLongPress,
                // Paint and hit-test the natural bubble: the padded text sets
                // its height, not the 48dp action minimum. A forced minimum
                // here left blank space inside short in/out bubbles. Failed
                // sends get their own 48dp Retry control below.
                child: _Bubble(
                  compact: compact,
                  message: message,
                  isChannel: isChannel,
                  isCli: isCli,
                  firstInGroup: firstInGroup,
                  lastInGroup: lastInGroup,
                  chatTextSize: chatTextSize,
                  deliveryStatusDisplay: deliveryStatusDisplay,
                  showTime: showTime,
                  card: card,
                  onContactTap: out || card == null || onContactTap == null
                      ? null
                      : () {
                          // The inner card gesture would otherwise consume
                          // the tap before the bubble's reveal handler.
                          if (!failed) onRevealTimestamp();
                          onContactTap!(card!);
                        },
                ),
              ),
              if (reactors != null)
                Transform.translate(
                  offset: const Offset(0, -4),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Wrap(
                      alignment: out ? WrapAlignment.end : WrapAlignment.start,
                      children: [
                        for (final entry in reactors!.entries)
                          _ReactionBadge(
                            emoji: entry.key,
                            count: entry.value.length,
                            onPressed: () => showDialog<void>(
                              context: context,
                              builder: (ctx) => AlertDialog(
                                title: Text(
                                  strings.chatThreadReactions(entry.key),
                                ),
                                content: SingleChildScrollView(
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      if (isChannel)
                                        Padding(
                                          padding: const EdgeInsets.only(
                                            bottom: 12,
                                          ),
                                          child: Text(
                                            strings.channelWarningShort,
                                          ),
                                        ),
                                      for (final actor in entry.value)
                                        Padding(
                                          padding: const EdgeInsets.symmetric(
                                            vertical: 4,
                                          ),
                                          child: Text(
                                            actor == null
                                                ? strings.you
                                                : isChannel
                                                ? strings.chatThreadClaimedName(
                                                    actor,
                                                  )
                                                : actor,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                actions: [
                                  if (entry.value.contains(null) &&
                                      onUndo != null)
                                    TextButton(
                                      onPressed: removing.contains(entry.key)
                                          ? null
                                          : () {
                                              Navigator.pop(ctx);
                                              onUndo!(entry.key);
                                            },
                                      child: Text(
                                        removing.contains(entry.key)
                                            ? strings.chatThreadRemovalQueued
                                            : strings
                                                  .chatThreadRemoveMyReaction,
                                      ),
                                    ),
                                  TextButton(
                                    onPressed: () => Navigator.pop(ctx),
                                    child: Text(strings.closeAction),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              if (failed && onRetry != null)
                Material(
                  type: MaterialType.transparency,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Padding(
                        padding: const EdgeInsets.only(top: 3, right: 4),
                        child: Text(
                          deliveryStatusText(message.status!),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: context.palette.onDangerContainer,
                          ),
                        ),
                      ),
                      ConstrainedBox(
                        constraints: const BoxConstraints(
                          minWidth: MeshbaseTarget.minSize,
                          minHeight: MeshbaseTarget.minSize,
                        ),
                        child: TextButton.icon(
                          key: const ValueKey<String>('failed-message-retry'),
                          onPressed: onRetry,
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            alignment: AlignmentDirectional.centerStart,
                            foregroundColor: context.palette.danger,
                          ),
                          icon: const Icon(Icons.refresh, size: 18),
                          label: Text(strings.retryInlineAction),
                        ),
                      ),
                      Tooltip(
                        message: message.status == MessageStatus.failed
                            ? strings.retryTooltip
                            : deliveryStatusSemantics(message.status!),
                        triggerMode: TooltipTriggerMode.manual,
                        child: Semantics(
                          tooltip: message.status == MessageStatus.failed
                              ? strings.retryTooltip
                              : deliveryStatusSemantics(message.status!),
                          child: const SizedBox.shrink(),
                        ),
                      ),
                    ],
                  ),
                ),
              if (queued)
                Padding(
                  padding: const EdgeInsets.only(top: 3, right: 4),
                  child: waiting,
                ),
            ],
          );
          return Row(
            mainAxisAlignment: out
                ? MainAxisAlignment.end
                : MainAxisAlignment.start,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: <Widget>[
              if (showAvatar) ...<Widget>[
                SizedBox(
                  width: _avatarSize,
                  child: lastInGroup
                      ? MeshAvatar(seed: displayName, size: _avatarSize)
                      : null,
                ),
                const SizedBox(width: MeshbaseSpace.sm),
              ],
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: maxBubble),
                child: column,
              ),
            ],
          );
        },
      ),
    );
  }
}

/// One label/value row in the compact long-press message info card. Provenance
/// text explains where a radio-reported field came from, or why it is absent.
class _MessageInfoRow extends StatelessWidget {
  const _MessageInfoRow({
    required this.label,
    required this.value,
    this.provenance,
  });

  final String label;
  final String value;
  final String? provenance;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: MeshbaseSpace.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SizedBox(
            width: 132,
            child: Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: context.palette.textSecondary,
              ),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(value, style: theme.textTheme.bodyMedium),
                if (provenance != null) ...<Widget>[
                  const SizedBox(height: 2),
                  Text(
                    provenance!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: context.palette.textSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  final bool compact;
  const _Bubble({
    required this.compact,
    required this.message,
    required this.isChannel,
    this.isCli = false,
    required this.firstInGroup,
    required this.lastInGroup,
    required this.chatTextSize,
    required this.deliveryStatusDisplay,
    required this.showTime,
    this.card,
    this.onContactTap,
  });

  final ChatMessageView message;
  final bool isChannel;

  /// A CLI transcript bubble is an administrative reply, not a direct chat;
  /// its status therefore never shows the direct-message ACK mark.
  final bool isCli;
  final bool firstInGroup;
  final bool lastInGroup;
  final ChatTextSize chatTextSize;
  final DeliveryStatusDisplay deliveryStatusDisplay;
  final bool showTime;
  final ContactQrData? card;
  final VoidCallback? onContactTap;

  static const Radius _big = Radius.circular(20);
  static const Radius _joined = Radius.circular(6);
  static const Radius _tail = Radius.circular(4);

  @override
  Widget build(BuildContext context) {
    final strings = context.messages;
    final theme = Theme.of(context);
    final out = message.isOutbound;
    // Group (channel) and CLI frames have no per-recipient delivery state
    // the bubble can honestly show: the radio never reports an ACK for them.
    // The bubble mapping ignores the ACK status for those threads, so an
    // `acknowledged` value (a synthetic fixture, or a mailbox status mirrored
    // onto a non-direct thread) never renders the double-check ACK mark.
    final rawStatus = message.status;
    final status =
        rawStatus == MessageStatus.acknowledged && (isChannel || isCli)
        ? MessageStatus.sent
        : rawStatus;
    final failed = status == MessageStatus.failed;

    final Color background = failed
        ? context.palette.dangerContainer
        : out
        ? context.palette.ownBubble
        : context.palette.incomingBubble;
    final Color textColor = failed
        ? context.palette.onDangerContainer
        : out
        ? context.palette.onOwnBubble
        : context.palette.textPrimary;
    final Color metaColor = failed
        ? context.palette.onDangerContainer
        : out
        ? context.palette.onOwnBubbleMuted
        : context.palette.textSecondary;

    // The side that faces the avatar or the screen edge is squared off where
    // bubbles join, and gets the tail on the last bubble of a group.
    final Radius near = firstInGroup ? _big : _joined;
    final Radius far = lastInGroup ? _tail : _joined;
    final radius = out
        ? BorderRadius.only(
            topLeft: _big,
            bottomLeft: _big,
            topRight: near,
            bottomRight: far,
          )
        : BorderRadius.only(
            topRight: _big,
            bottomRight: _big,
            topLeft: near,
            bottomLeft: far,
          );

    final textStyle = chatBubbleTextStyle(
      theme,
      chatTextSize,
      color: textColor,
    );
    final metaStyle = theme.textTheme.bodySmall!.copyWith(
      color: metaColor,
      fontSize: 11.5,
      height: 1.2,
    );
    final timeText = formatMessageTime(message.time);
    // Channel messages have no per-recipient ACK, but the local send state
    // (queued, sent, failed) is still real and must be visible.
    final descriptive =
        deliveryStatusDisplay == DeliveryStatusDisplay.descriptive;
    final Widget? statusMark = status == null
        ? null
        : Semantics(
            container: true,
            label: deliveryStatusSemantics(status),
            child: ExcludeSemantics(child: _statusMark(context, status)),
          );

    final Widget? meta = statusMark == null && !showTime
        ? null
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (statusMark != null)
                Padding(
                  padding: const EdgeInsets.only(right: 3),
                  child: statusMark,
                ),
              if (showTime) Text(timeText, style: metaStyle),
            ],
          );
    final statusExtra = _statusMetaWidth(
      context,
      status: status,
      descriptive: descriptive,
      metaStyle: metaStyle,
    );

    final contactCard = card;
    if (contactCard != null) {
      final cardBody = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(Icons.cell_tower, size: 20, color: textColor),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  contactCard.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: textColor,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            strings.contactCardSubtitle(
              contactCard.type,
              contactCard.publicKeyHex,
            ),
            style: metaStyle,
          ),
          const SizedBox(height: 8),
          Text(
            out ? strings.contactCardOwnBody : strings.contactCardReceivedBody,
            // Card instructions are UI chrome, not message body text.
            style: theme.textTheme.bodyMedium!.copyWith(color: textColor),
          ),
          if (meta != null) ...<Widget>[
            const SizedBox(height: 4),
            Align(alignment: Alignment.centerRight, child: meta),
          ],
        ],
      );
      final cardContent = Padding(
        padding: compact
            ? const EdgeInsets.fromLTRB(12, 6, 10, 4)
            : const EdgeInsets.fromLTRB(13, 10, 11, 6),
        child: cardBody,
      );
      return DecoratedBox(
        decoration: BoxDecoration(
          color: background,
          borderRadius: radius,
          border: failed
              ? Border.all(color: context.palette.danger.withValues(alpha: 0.6))
              : null,
        ),
        child: onContactTap == null
            ? cardContent
            : GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onContactTap,
                child: cardContent,
              ),
      );
    }

    return DecoratedBox(
      decoration: BoxDecoration(
        color: background,
        borderRadius: radius,
        border: failed
            ? Border.all(color: context.palette.danger.withValues(alpha: 0.6))
            : null,
      ),
      child: Padding(
        padding: compact
            ? const EdgeInsets.fromLTRB(12, 5, 10, 4)
            : const EdgeInsets.fromLTRB(13, 8, 11, 6),
        child: _BubbleContent(
          text: isCli
              ? message.text
              : Reaction.preview(message, channel: isChannel),
          textStyle: textStyle,
          timeText: timeText,
          metaStyle: metaStyle,
          // Width of the status glyph and its gap, when there is one.
          metaExtra: statusExtra,
          showTime: showTime,
          meta: meta,
        ),
      ),
    );
  }

  Widget _statusMark(BuildContext context, MessageStatus status) {
    final theme = Theme.of(context);
    final out = message.isOutbound;
    final failed = status == MessageStatus.failed;
    final statusIconColor = _statusIconColor(
      status,
      outbound: out,
      metaColor: failed
          ? context.palette.onDangerContainer
          : out
          ? context.palette.onOwnBubbleMuted
          : context.palette.textSecondary,
      palette: context.palette,
    );
    final style = theme.textTheme.bodySmall!.copyWith(
      color: statusIconColor,
      fontSize: 11.5,
      height: 1.2,
    );
    final descriptive =
        deliveryStatusDisplay == DeliveryStatusDisplay.descriptive;
    return descriptive
        ? Tooltip(
            message: deliveryStatusText(status),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(
                  _descriptiveStatusIcon(status),
                  size: _descriptiveStatusIconSize,
                  color: statusIconColor,
                ),
                const SizedBox(width: 3),
                Text(deliveryStatusText(status), style: style),
              ],
            ),
          )
        : failed
        ? Icon(Icons.close, size: 14, color: context.palette.danger)
        : Tooltip(
            message: deliveryStatusText(status),
            child: Icon(
              _statusIcon(status),
              size: 14,
              color: status == MessageStatus.acknowledged
                  ? context.palette.onOwnBubble
                  : context.palette.onOwnBubbleMuted,
            ),
          );
  }
}

/// Lays out the message text with its time and delivery state: on the last
/// line when there is room, below the text otherwise. The text is measured
/// with a [TextPainter] using the same style the [Text] will draw with.
class _BubbleContent extends StatelessWidget {
  const _BubbleContent({
    required this.text,
    required this.textStyle,
    required this.timeText,
    required this.metaStyle,
    required this.metaExtra,
    required this.showTime,
    required this.meta,
  });

  final String text;
  final TextStyle textStyle;
  final String timeText;
  final TextStyle metaStyle;
  final double metaExtra;
  final bool showTime;
  final Widget? meta;

  static const double _gap = 8;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final label = Text(
          text,
          style: textStyle,
          textWidthBasis: TextWidthBasis.longestLine,
        );
        final meta = this.meta;
        if (meta == null) return label;

        final maxWidth = constraints.maxWidth;
        final base = DefaultTextStyle.of(context).style;
        final direction = Directionality.of(context);
        final scaler = MediaQuery.textScalerOf(context);

        final body = TextPainter(
          text: TextSpan(text: text, style: base.merge(textStyle)),
          textDirection: direction,
          textScaler: scaler,
        )..layout(maxWidth: maxWidth);
        final lines = body.computeLineMetrics();
        body.dispose();
        var timeWidth = 0.0;
        if (showTime) {
          final timePainter = TextPainter(
            text: TextSpan(text: timeText, style: base.merge(metaStyle)),
            textDirection: direction,
            textScaler: scaler,
          )..layout();
          timeWidth = timePainter.width;
          timePainter.dispose();
        }
        final metaWidth = timeWidth + metaExtra + 2;

        var longest = 0.0;
        for (final line in lines) {
          longest = math.max(longest, line.width);
        }
        final lastWidth = lines.isEmpty ? 0.0 : lines.last.width;

        if (lines.length <= 1 && longest + _gap + metaWidth <= maxWidth) {
          return Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: <Widget>[
              label,
              const SizedBox(width: _gap),
              meta,
            ],
          );
        }
        if (lines.length > 1 && lastWidth + _gap + metaWidth <= maxWidth) {
          return SizedBox(
            width: math.max(longest, lastWidth + _gap + metaWidth),
            child: Stack(
              children: <Widget>[
                label,
                Positioned(right: 0, bottom: 0, child: meta),
              ],
            ),
          );
        }
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            label,
            const SizedBox(height: 2),
            SizedBox(
              width: math.max(longest, metaWidth),
              child: Align(alignment: Alignment.centerRight, child: meta),
            ),
          ],
        );
      },
    );
  }
}

/// The visible (and tooltip) wording of the radio-reported send state.
String deliveryStatusText(MessageStatus status) {
  return switch (status) {
    MessageStatus.queued => strings.statusQueued,
    MessageStatus.sent => strings.statusSent,
    MessageStatus.acknowledged => strings.statusAcknowledged,
    MessageStatus.failed => strings.statusFailed,
    MessageStatus.sending => strings.chatThreadSending,
    MessageStatus.unconfirmed => strings.chatThreadUnconfirmed,
    MessageStatus.localFailure => strings.chatThreadFailedLocally,
    MessageStatus.rejected => strings.chatThreadRejected,
    MessageStatus.cancelled => strings.chatThreadCancelled,
    MessageStatus.expired => strings.chatThreadExpired,
  };
}

/// Width the delivery-state prefix adds to the metadata row. Compact keeps the
/// original fixed 17 px (icon plus right gap); Descriptive adds the measured
/// state label so [_BubbleContent] can still place the row inline.
double _statusMetaWidth(
  BuildContext context, {
  required MessageStatus? status,
  required bool descriptive,
  required TextStyle metaStyle,
}) {
  if (status == null) return 0;
  if (!descriptive) return 17;
  final painter = TextPainter(
    text: TextSpan(
      text: deliveryStatusText(status),
      style: DefaultTextStyle.of(context).style.merge(metaStyle),
    ),
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
  )..layout();
  final labelWidth = painter.width;
  painter.dispose();
  // Padding right 3 + descriptive icon + gap 3 + label width.
  return 6 + _descriptiveStatusIconSize + labelWidth;
}

IconData _statusIcon(MessageStatus status) {
  return switch (status) {
    MessageStatus.queued => Icons.schedule,
    MessageStatus.sent => Icons.check,
    MessageStatus.acknowledged => Icons.done_all,
    MessageStatus.failed => Icons.error_outline,
    MessageStatus.sending => Icons.sync,
    MessageStatus.unconfirmed => Icons.help_outline,
    MessageStatus.localFailure => Icons.phonelink_erase,
    MessageStatus.rejected => Icons.block,
    MessageStatus.cancelled => Icons.cancel_outlined,
    MessageStatus.expired => Icons.timer_off_outlined,
  };
}

const double _descriptiveStatusIconSize = 18;

IconData _descriptiveStatusIcon(MessageStatus status) {
  return switch (status) {
    MessageStatus.queued => Icons.hourglass_top,
    MessageStatus.sent => Icons.check,
    MessageStatus.acknowledged => Icons.done_all,
    MessageStatus.failed => Icons.error_outline,
    MessageStatus.sending => Icons.sync,
    MessageStatus.unconfirmed => Icons.help_outline,
    MessageStatus.localFailure => Icons.phonelink_erase,
    MessageStatus.rejected => Icons.block,
    MessageStatus.cancelled => Icons.cancel_outlined,
    MessageStatus.expired => Icons.timer_off_outlined,
  };
}

Color _statusIconColor(
  MessageStatus status, {
  required bool outbound,
  required Color metaColor,
  required MeshbasePalette palette,
}) {
  return switch (status) {
    MessageStatus.queued => palette.warning,
    MessageStatus.sent => metaColor,
    MessageStatus.acknowledged =>
      outbound ? palette.onOwnBubble : palette.accent,
    MessageStatus.failed => palette.danger,
    MessageStatus.sending => metaColor,
    MessageStatus.unconfirmed => metaColor,
    MessageStatus.localFailure => palette.danger,
    MessageStatus.rejected => palette.danger,
    MessageStatus.cancelled => metaColor,
    MessageStatus.expired => metaColor,
  };
}

/// Screen-reader wording, separate from the compact visible label.
String deliveryStatusSemantics(MessageStatus status) {
  return switch (status) {
    MessageStatus.queued => strings.statusQueuedSemantics,
    MessageStatus.sent => strings.statusSentSemantics,
    MessageStatus.acknowledged => strings.statusAcknowledgedSemantics,
    MessageStatus.failed => strings.statusFailedSemantics,
    MessageStatus.sending => strings.chatThreadSendingSubmittingToTheRadio,
    MessageStatus.unconfirmed =>
      strings.chatThreadUnconfirmedTheRadioMayHaveTransmitted,
    MessageStatus.localFailure =>
      strings.chatThreadFailedLocallySubmissionFailedOnThis,
    MessageStatus.rejected =>
      strings.chatThreadRejectedTheRadioRejectedThisRequest,
    MessageStatus.cancelled =>
      strings.chatThreadCancelledCancelledBeforeTransmission,
    MessageStatus.expired =>
      strings.chatThreadExpiredTheDeadlinePassedBeforeSubmission,
  };
}

class _SwipeReply extends StatefulWidget {
  const _SwipeReply({required this.child, required this.onReply});
  final Widget child;
  final VoidCallback? onReply;
  @override
  State<_SwipeReply> createState() => _SwipeReplyState();
}

class _SwipeReplyState extends State<_SwipeReply> {
  double _drag = 0;
  @override
  Widget build(BuildContext context) {
    if (widget.onReply == null) return widget.child;
    final direction = Directionality.of(context) == TextDirection.ltr ? 1 : -1;
    return GestureDetector(
      excludeFromSemantics: true,
      onHorizontalDragStart: (_) => _drag = 0,
      onHorizontalDragUpdate: (d) => setState(
        () => _drag = (_drag + direction * d.delta.dx).clamp(0.0, 72.0),
      ),
      onHorizontalDragCancel: () => setState(() => _drag = 0),
      onHorizontalDragEnd: (_) {
        if (_drag >= 48) widget.onReply!();
        setState(() => _drag = 0);
      },
      child: ClipRect(
        child: Stack(
          alignment: AlignmentDirectional.centerStart,
          children: [
            if (_drag > 0)
              PositionedDirectional(
                start: 12,
                child: Icon(
                  Icons.reply,
                  color: _drag >= 48
                      ? context.palette.accent
                      : context.palette.textSecondary,
                ),
              ),
            Transform.translate(
              offset: Offset(direction * _drag, 0),
              child: widget.child,
            ),
          ],
        ),
      ),
    );
  }
}

Future<String?> previewCoordinates(BuildContext context, LatLng point) {
  final text =
      '${point.latitude.toStringAsFixed(6)}, ${point.longitude.toStringAsFixed(6)}';
  return showDialog<String>(
    context: context,
    builder: (dialog) => AlertDialog(
      title: Text(strings.previewLocation),
      content: Text(text),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialog),
          child: Text(strings.closeAction),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialog, text),
          child: Text(strings.insertText),
        ),
      ],
    ),
  );
}
