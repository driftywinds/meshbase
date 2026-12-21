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
import '../connect/connect_page.dart' show ConnectPage;
import '../contacts/contact_detail_page.dart';
import '../contacts/contact_edit_page.dart';
import '../contacts/node_tools.dart';
import 'channel_preferences.dart';
import 'channel_retention.dart';
import 'chat_thread_page.dart';
import 'message_search_page.dart';
import 'message_shortcuts.dart';
import 'outbox_page.dart';
import 'retry_delivery.dart';

/// Reports route changes to the open thread so it knows when it is covered.
///
/// Only opaque routes count as covering the thread: a dialog or bottom sheet
/// is a popup that leaves the conversation underneath, while a full page
/// (search, settings…) hides it. Registered on the app's navigator in
/// `MeshbaseApp`.
final ThreadRouteObserver threadRouteObserver = ThreadRouteObserver();

/// A [RouteAware] that hears whether the route pushed over it is opaque.
///
/// [RouteObserver] treats every push as covering; a transparent popup (dialog,
/// bottom sheet, tooltip-free overlay) does not hide the route underneath.
abstract mixin class ThreadCoverAware implements RouteAware {
  /// Called when another route is pushed over this one. [covered] is true
  /// only when that route is opaque and hides this route.
  void didPushOver({required bool covered}) {}
}

/// A [RouteObserver] for [ThreadCoverAware] subscribers that also tells them
/// whether the route pushed over theirs is opaque.
///
/// [ModalRoute.opaque] is false for popups (dialogs, sheets, menus), so a
/// thread with one of those on top stays the active, visible thread.
class ThreadRouteObserver extends NavigatorObserver {
  final Map<ModalRoute<void>, Set<ThreadCoverAware>> _listeners =
      <ModalRoute<void>, Set<ThreadCoverAware>>{};

  /// Subscribes [aware] to [route]; it immediately receives `didPush`.
  void subscribe(ThreadCoverAware aware, ModalRoute<void> route) {
    final subscribers = _listeners.putIfAbsent(
      route,
      () => <ThreadCoverAware>{},
    );
    if (subscribers.add(aware)) aware.didPush();
  }

  void unsubscribe(ThreadCoverAware aware) {
    for (final route in _listeners.keys.toList()) {
      final subscribers = _listeners[route];
      if (subscribers != null) {
        subscribers.remove(aware);
        if (subscribers.isEmpty) _listeners.remove(route);
      }
    }
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is! ModalRoute<void>) return;
    if (previousRoute is ModalRoute<void>) {
      // A popup (dialog, bottom sheet, menu) never counts as covering the
      // thread: [PopupRoute.opaque] is false for those, and a dialog's
      // barrier only dims it. Only an opaque page route hides the thread.
      final covered = route.opaque;
      for (final aware
          in _listeners[previousRoute]?.toList() ??
              const <ThreadCoverAware>[]) {
        aware.didPushOver(covered: covered);
      }
    }
    for (final aware
        in _listeners[route]?.toList() ?? const <ThreadCoverAware>[]) {
      aware.didPush();
    }
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is! ModalRoute<void> || previousRoute is! ModalRoute<void>) {
      return;
    }
    for (final aware
        in _listeners[previousRoute]?.toList() ?? const <ThreadCoverAware>[]) {
      aware.didPopNext();
    }
    for (final aware
        in _listeners[route]?.toList() ?? const <ThreadCoverAware>[]) {
      aware.didPop();
    }
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is! ModalRoute<void> || previousRoute is! ModalRoute<void>) {
      return;
    }
    for (final aware
        in _listeners[previousRoute]?.toList() ?? const <ThreadCoverAware>[]) {
      aware.didPopNext();
    }
    for (final aware
        in _listeners[route]?.toList() ?? const <ThreadCoverAware>[]) {
      aware.didPop();
    }
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    if (newRoute is ModalRoute<void> && oldRoute is ModalRoute<void>) {
      final moved = _listeners.remove(oldRoute);
      if (moved != null) _listeners[newRoute] = moved;
    }
  }
}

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

class _ThreadRouteState extends State<ThreadRoute> implements ThreadCoverAware {
  int _unreadAtOpen = 0;
  String? _unreadFirstMessageId;
  ModalRoute<void>? _route;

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
    unawaited(ChatNotifications.cancel(widget.threadKey));
    // Whether this thread is the visible one is decided by the navigator
    // (see [didPush] and [didPushOver]) rather than here, so a covered route
    // cannot claim to be on screen. Without the app's observer, e.g. a bare
    // MaterialApp in a test harness, the thread is active as soon as it is
    // mounted, as before.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final route = ModalRoute.of(context);
      if (route == null || !_routeUsesObserver(route)) _markActive();
    });
    // Clearing the unread badge notifies the list behind this route; defer it
    // to after the frame that mounts this route, so no builder is marked dirty
    // during a build.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      widget.model.markRead(widget.threadKey);
      unawaited(widget.controller?.store?.library.opened(widget.threadKey));
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route == _route) return;
    if (_route != null) threadRouteObserver.unsubscribe(this);
    _route = route;
    if (route != null && _routeUsesObserver(route)) {
      threadRouteObserver.subscribe(this, route);
    } else {
      _route = null;
    }
  }

  /// Whether the navigator hosting [route] carries the app-wide
  /// [threadRouteObserver]. A harness with its own [MaterialApp] does not,
  /// so the observer must not be told about routes of a different navigator.
  bool _routeUsesObserver(ModalRoute<void>? route) {
    final observers = route?.navigator?.widget.observers;
    return observers != null && observers.contains(threadRouteObserver);
  }

  void _markActive() {
    // A pop of an opaque page above this thread can fire didPopNext while a
    // non-opaque dialog or sheet still covers it. Only mark active when the
    // thread's route is actually the navigator's current, active route.
    final route = _route;
    if (route != null && (!route.isCurrent || !route.isActive)) return;
    if (widget.model.activeThread != widget.threadKey) {
      widget.model.activeThread = widget.threadKey;
    }
  }

  void _clearIfActive() {
    if (widget.model.activeThread == widget.threadKey) {
      widget.model.activeThread = null;
    }
  }

  /// This route is now on top of the navigator (first shown, or uncovered by a
  /// pop).
  @override
  void didPush() => _markActive();

  @override
  void didPopNext() => _markActive();

  /// Another route was pushed over this one. An opaque page (contact details,
  /// another chat, settings) hides the conversation, so messages arriving for
  /// it are unread and notify; dialogs and sheets keep it active, matching
  /// the previous behaviour of those overlays.
  @override
  void didPushOver({required bool covered}) {
    if (covered) _clearIfActive();
  }

  @override
  void didPushNext() => _clearIfActive();

  @override
  void didPop() => _clearIfActive();

  @override
  void dispose() {
    threadRouteObserver.unsubscribe(this);
    _clearIfActive();
    super.dispose();
  }

  bool get _connected =>
      widget.model.connection == RadioConnection.connected &&
      widget.controller != null;

  @override
  Widget build(BuildContext context) {
    final strings = context.messages;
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
        final canRetry = canSend && !isCli;
        final channelPrefix = widget.model.device?.nodeName.trim() ?? '';
        final channelBudget =
            maxTextLength - utf8.encode('$channelPrefix: ').length;
        final textBudget = isChannel
            ? (channelBudget > 0 ? channelBudget : 1)
            : isCli
            ? maxTextLength
            : maxDirectTextBytes;
        return ChatThreadPage(
          channels: widget.model.channels,
          contactDestination: (
            widget.model.device?.publicKeyHex,
            contact?.publicKeyHex,
            isChannel
                ? widget.model
                      .channelById(key.substring('channel:'.length))
                      ?.hash
                : null,
          ),
          shareContacts: [
            if (widget.model.device case final d?)
              ContactView(
                id: d.publicKeyHex,
                name: d.nodeName,
                type: ContactType.chat,
                publicKeyHex: d.publicKeyHex,
              ),
            ...widget.model.contacts,
          ],
          previewLocation: (point) => previewChatLocation(
            context,
            widget.model,
            widget.controller,
            point,
          ),
          openChannel: (destination) => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => ThreadRoute(
                model: widget.model,
                threadKey: destination,
                controller: widget.controller,
              ),
            ),
          ),
          library: widget.controller?.store?.library,
          threadKey: key,
          title: widget.model.displayTitleFor(key),
          isChannel: isChannel,
          isCli: isCli,
          contactExists: contact != null,
          subtitle: isChannel
              ? strings.channelWarningShort
              : contact?.pathLabel,
          messages: widget.model.messagesFor(key),
          unreadAtOpen: _unreadAtOpen,
          unreadFirstMessageId: _unreadFirstMessageId,
          connected: widget.model.connection == RadioConnection.connected,
          reconnectSeconds: widget.model.reconnectSeconds,
          onConnectNow: widget.controller == null
              ? null
              : widget.model.reconnectSeconds != null
              ? () => unawaited(widget.controller!.reconnectNow())
              : () => unawaited(
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (BuildContext context) =>
                          ConnectPage(controller: widget.controller!),
                    ),
                  ),
                ),
          queuedCount: widget.model.queuedCount,
          composerNotice: cliUnsupported
              ? strings.firmwareUnsupported
              : cliLocked
              ? strings.cliNeedsLogin
              : plainCliOnly
              ? strings.cliOnlyThreadNotice
              : roomLocked
              ? strings.roomPostNeedsLogin
              : null,
          onCancelReaction: widget.controller?.cancelPending,
          onAccept: canSend && widget.controller?.store != null
              ? (parts) async {
                  try {
                    if (parts.length == 1) {
                      await widget.controller!.enqueueMessage(
                        key,
                        parts.single,
                      );
                    } else {
                      await widget.controller!.enqueueMultipart(key, parts);
                    }
                    return true;
                  } on Object catch (error) {
                    if (context.mounted) _snack(context, describeError(error));
                    return false;
                  }
                }
              : null,
          onSend: canSend
              ? (text) => widget.model.sendThreadMessage(key, text)
              : null,
          onOutbox: widget.controller == null
              ? null
              : (id) => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        OutboxPage(radio: widget.controller!, focusId: id),
                  ),
                ),
          onRetry: canRetry
              ? (ChatMessageView message) =>
                    reviewRetry(context, widget.model, key, message)
              : null,
          onContactCardTap: _addContactFromCard,
          onTitleTap: isChannel
              ? () => _channelInfo(context)
              : contact == null
              ? null
              : () => _openContact(context, contact),
          onMenuSelected: (ThreadMenuAction item) =>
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
          reactionsEnabled: isChannel || contact?.type == ContactType.chat,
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
    ThreadMenuAction item,
    bool isChannel,
    ContactView? contact,
  ) async {
    final controller = widget.controller;
    if (item == ThreadMenuAction.searchThread && controller != null) {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => MessageSearchPage(
            model: widget.model,
            controller: controller,
            thread: widget.threadKey,
          ),
        ),
      );
      return;
    }
    if (item == ThreadMenuAction.clearAllMessages) {
      await _clearMessages(context);
      return;
    }
    if (item == ThreadMenuAction.muteConversation ||
        item == ThreadMenuAction.unmuteConversation) {
      final mute = item == ThreadMenuAction.muteConversation;
      final radio = widget.controller;
      if (radio != null) {
        await radio.setThreadMuted(widget.threadKey, mute);
      } else {
        widget.model.setMuted(widget.threadKey, mute);
      }
      return;
    }
    if (item == ThreadMenuAction.signedMessages) {
      await _showInfoDialog(
        context,
        strings.signedMessages,
        strings.signedMessagesNote,
      );
      return;
    }
    if (item == ThreadMenuAction.pathHashSize) {
      if (!_connected) {
        _snack(context, strings.noRadioForTools);
        return;
      }
      await showPathHashModeDialog(context, controller!);
      return;
    }
    if (item == ThreadMenuAction.regionScope ||
        item == ThreadMenuAction.fixFloodMode) {
      if (!_connected) {
        _snack(context, strings.noRadioForTools);
        return;
      }
      await showFloodScopeDialog(context, controller!);
      return;
    }
    if (item == ThreadMenuAction.shareMyContact) {
      await _shareMyContact(context);
      return;
    }
    if (isChannel) {
      if (item == ThreadMenuAction.channelSettings) {
        final channel = widget.model.channelById(
          widget.threadKey.substring('channel:'.length),
        );
        final store = controller?.store;
        if (channel != null && store != null) {
          await Navigator.push(
            context,
            MaterialPageRoute<void>(
              builder: (_) => ChannelPreferences(
                model: widget.model,
                store: store,
                channel: channel,
                setMode: _setChannelNotificationMode,
              ),
            ),
          );
        }
        return;
      }
      if (item == ThreadMenuAction.channelInfo) {
        await _channelInfo(context);
      }
      return;
    }
    if (contact == null) return;
    switch (item) {
      case ThreadMenuAction.requestTelemetry:
        if (!_connected) {
          _snack(context, strings.noRadioForTools);
          return;
        }
        await requestTelemetryAndShow(context, controller!, contact);
      case ThreadMenuAction.setPath:
        if (!_connected) {
          _snack(context, strings.noRadioForTools);
          return;
        }
        final saved = await Navigator.of(context).push<bool>(
          MaterialPageRoute<bool>(
            builder: (BuildContext context) =>
                ContactEditPage(controller: controller!, contact: contact),
          ),
        );
        if (saved == true && context.mounted) {
          _snack(context, strings.changeApplied);
        }
      case ThreadMenuAction.resetOutgoingPath:
        if (!_connected) {
          _snack(context, strings.noRadioForTools);
          return;
        }
        try {
          await controller!.resetContactPath(
            bytesFromHex(contact.publicKeyHex),
          );
          if (context.mounted) _snack(context, strings.commandSent);
        } on Object catch (error) {
          if (context.mounted) _snack(context, describeError(error));
        }
      default:
        return;
    }
  }

  Future<void> _clearMessages(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: Text(strings.clearMessagesConfirmTitle),
        content: Text(strings.clearMessagesConfirmBody),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(strings.cancelAction),
          ),
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: context.palette.danger,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(strings.clearAllMessages),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    final controller = widget.controller;
    if (controller != null) {
      try {
        await controller.clearThread(widget.threadKey);
      } on Object catch (error) {
        if (context.mounted) _snack(context, describeError(error));
      }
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
        !await SecureDisplay.authenticate(strings.channelKeyLabel)) {
      if (context.mounted) _snack(context, strings.screenLockFailed);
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
                if (controller?.store case final store?) ...[
                  ChannelRetentionTile(store: store, channel: channel),
                  const SizedBox(height: MeshbaseSpace.md),
                ],
                _InfoRow(label: strings.slotLabel, value: channel.id),
                _InfoRow(
                  label: strings.channelHashLabel,
                  value: channel.hashLabel,
                ),
                if (keyHex != null)
                  _SecretInfoRow(hex: keyHex)
                else
                  _InfoRow(label: strings.channelKeyLabel, value: '—'),
                _InfoRow(
                  label: strings.pathHashModeLabel,
                  value: strings.threadRouteByte(
                    (widget.model.device?.pathHashMode ?? 0) + 1,
                  ),
                ),
                _InfoNote(
                  icon: Icons.warning_amber_outlined,
                  iconColor: context.palette.warning,
                  title: strings.channelInfoWarningTitle,
                  body: strings.channelWarning,
                ),
                _InfoNote(
                  icon: Icons.gpp_bad_outlined,
                  iconColor: context.palette.danger,
                  title: strings.channelInfoClaimedNamesTitle,
                  body: strings.channelInfoClaimedNamesBody,
                ),
                _InfoNote(
                  icon: Icons.chat_bubble_outline,
                  title: strings.channelInfoDirectNamesTitle,
                  body: strings.channelInfoDirectNamesBody,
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
                          strings.channelNotificationsTitle,
                          style: Theme.of(context).textTheme.labelMedium,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          strings.channelNotificationsNote,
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
                                    strings.notificationModeAll,
                                  ),
                                  (
                                    ChannelNotificationMode.mentionsOnly,
                                    strings.notificationModeMentions,
                                  ),
                                  (
                                    ChannelNotificationMode.muted,
                                    strings.notificationModeMuted,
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
                child: Text(strings.removeChannelAction),
              ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(strings.closeAction),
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
          title: Text(strings.removeChannelConfirmTitle),
          content: Text(strings.removeChannelConfirmBody),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(strings.cancelAction),
            ),
            TextButton(
              style: TextButton.styleFrom(
                foregroundColor: context.palette.danger,
              ),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(strings.removeChannelAction),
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
            child: Text(strings.closeAction),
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
      _snack(context, strings.noRadioForTools);
      return;
    }
    final device = widget.model.device;
    final name = device?.nodeName.trim() ?? '';
    if (device == null || name.isEmpty) {
      _snack(context, strings.contactShareNoName);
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
      _snack(context, strings.contactShareTooLong);
      return;
    }
    // `sendGroupMessage` prepends "<node name>: " and truncates whatever does
    // not fit in MAX_TEXT_LEN (`BaseChatMesh.cpp:530-550`). Refuse rather
    // than send a link the firmware would cut in half.
    if (utf8.encode('$name: $uri').length > maxTextLength) {
      _snack(context, strings.contactShareTooLong);
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: Text(strings.shareContactDialogTitle),
        content: Text(strings.shareContactDialogBody(name)),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(strings.cancelAction),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(strings.shareAction),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    widget.model.sendThreadMessage(widget.threadKey, uri);
  }

  Future<void> _addContactFromCard(ContactQrData data) async {
    if (!_connected) {
      _snack(context, strings.noRadioForTools);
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
      _snack(context, strings.contactCardPrefixCollision);
      return;
    }
    final first = key.substring(0, 8);
    final last = key.substring(key.length - 8);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        scrollable: true,
        title: Text(strings.addContactTitle),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(strings.addContactFromCardBody(data.name)),
            const SizedBox(height: MeshbaseSpace.sm),
            SelectableText(
              strings.contactCardVerifyKey(first, last),
              style: const TextStyle(fontFamily: 'monospace'),
            ),
            if (existing != null) ...<Widget>[
              const SizedBox(height: MeshbaseSpace.sm),
              Text(strings.contactCardSameKeyUpdate(data.name)),
            ],
            if (sameName != null) ...<Widget>[
              const SizedBox(height: MeshbaseSpace.sm),
              Text(
                strings.contactCardSameNameWarning(data.name),
                style: TextStyle(color: context.palette.warning),
              ),
            ],
          ],
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(strings.cancelAction),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(strings.addScannedContactAction),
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
          existing != null ? strings.contactQrUpdated : strings.contactQrAdded,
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
    final strings = context.messages;
    return Padding(
      padding: const EdgeInsets.only(bottom: MeshbaseSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            strings.channelKeyLabel,
            style: Theme.of(context).textTheme.labelMedium,
          ),
          const SizedBox(height: 2),
          SensitiveHex(hex: hex),
        ],
      ),
    );
  }
}
