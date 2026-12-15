import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:meshcore_protocol/meshcore_protocol.dart';

import '../../app/theme/meshbase_theme.dart';
import '../../core/chat_message.dart';
import '../../core/strings.dart';

export '../../core/chat_message.dart' show ChatMessageView, MessageStatus;

/// A pushed conversation route: no bottom navigation, back arrow, title and
/// optional subtitle, overflow in the app bar. Layout and behaviour are
/// described in `docs/chat-thread.md`.
class ChatThreadPage extends StatefulWidget {
  const ChatThreadPage({
    required this.title,
    required this.isChannel,
    this.subtitle,
    this.messages = const <ChatMessageView>[],
    this.connected = true,
    this.onSend,
    this.onRetry,
    this.onMenuSelected,
    this.composerNotice,
    super.key,
  });

  final String title;
  final bool isChannel;
  final String? subtitle;
  final List<ChatMessageView> messages;

  /// False shows the non-blocking "messages will queue" bar and keeps the
  /// composer enabled.
  final bool connected;

  final ValueChanged<String>? onSend;
  final ValueChanged<ChatMessageView>? onRetry;
  final ValueChanged<String>? onMenuSelected;

  /// When set, shown in place of the composer (CLI-only or logged-out nodes).
  final String? composerNotice;

  @override
  State<ChatThreadPage> createState() => _ChatThreadPageState();
}

class _ChatThreadPageState extends State<ChatThreadPage> {
  late final List<ChatMessageView> _messages = List<ChatMessageView>.of(
    widget.messages,
  );
  final _controller = TextEditingController();

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onTextChanged);
  }

  @override
  void dispose() {
    _controller.removeListener(_onTextChanged);
    _controller.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant ChatThreadPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.messages, widget.messages)) {
      _messages
        ..clear()
        ..addAll(widget.messages);
    }
  }

  void _onTextChanged() => setState(() {});

  int get _byteCount => utf8.encode(_controller.text).length;

  bool get _tooLong => _byteCount > maxTextLength;

  bool get _canSend => _controller.text.trim().isNotEmpty && !_tooLong;

  void _send() {
    final text = _controller.text.trim();
    if (text.isEmpty || _tooLong) return;
    setState(() {
      _messages.add(
        ChatMessageView(
          id: 'local-${_messages.length}',
          text: text,
          isOutbound: true,
          time: DateTime.now(),
          status: MessageStatus.queued,
        ),
      );
      _controller.clear();
    });
    widget.onSend?.call(text);
  }

  List<String> get _menuItems => widget.isChannel
      ? const <String>[
          Strings.channelInfo,
          Strings.pathHashSize,
          Strings.regionScope,
          Strings.shareMyContact,
          Strings.signedMessages,
          Strings.clearAllMessages,
        ]
      : const <String>[
          Strings.requestTelemetry,
          Strings.setPath,
          Strings.resetOutgoingPath,
          Strings.pathHashSize,
          Strings.fixFloodMode,
        ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final remaining = maxTextLength - _byteCount;

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: <Widget>[
            if (widget.isChannel) ...<Widget>[
              const _ChannelAvatar(),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(widget.title, overflow: TextOverflow.ellipsis),
                  if (widget.subtitle != null)
                    Text(
                      widget.subtitle!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: MeshbaseColors.textSecondary,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
        actions: <Widget>[
          if (widget.isChannel)
            const IconButton(
              icon: Icon(Icons.group_outlined),
              tooltip: Strings.participantsTooltip,
              onPressed: null,
            ),
          PopupMenuButton<String>(
            tooltip: Strings.moreTooltip,
            onSelected: widget.onMenuSelected,
            itemBuilder: (BuildContext context) => <PopupMenuEntry<String>>[
              for (final item in _menuItems)
                PopupMenuItem<String>(value: item, child: Text(item)),
            ],
          ),
        ],
      ),
      body: Column(
        children: <Widget>[
          if (widget.isChannel) const _NoticeBar(text: Strings.channelWarning),
          if (!widget.connected)
            const _NoticeBar(text: Strings.radioDisconnectedBar),
          Expanded(
            child: _messages.isEmpty
                ? _EmptyThread(title: widget.title)
                : ListView.builder(
                    reverse: true,
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    itemCount: _messages.length,
                    itemBuilder: (BuildContext context, int index) {
                      final message = _messages[_messages.length - 1 - index];
                      final previous = index + 1 < _messages.length
                          ? _messages[_messages.length - 2 - index]
                          : null;
                      final gap = previous == null
                          ? null
                          : message.time.difference(previous.time);
                      return Column(
                        children: <Widget>[
                          if (gap != null && gap.inMinutes >= 5)
                            _TimeDivider(time: message.time),
                          _MessageBubble(
                            message: message,
                            isChannel: widget.isChannel,
                            onRetry: widget.onRetry == null
                                ? null
                                : () => widget.onRetry!(message),
                          ),
                        ],
                      );
                    },
                  ),
          ),
          if (widget.composerNotice != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              child: _NoticeBar(text: widget.composerNotice!),
            )
          else ...<Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 2),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  _tooLong
                      ? Strings.messageTooLong
                      : Strings.bytesLeft(remaining),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: _tooLong
                        ? MeshbaseColors.danger
                        : MeshbaseColors.textSecondary,
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: <Widget>[
                  Expanded(
                    child: TextField(
                      controller: _controller,
                      minLines: 1,
                      maxLines: 4,
                      decoration: InputDecoration(
                        hintText: Strings.messagePlaceholder(widget.title),
                        filled: true,
                        fillColor: MeshbaseColors.surfaceRaised,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 12,
                        ),
                        border: const OutlineInputBorder(
                          borderRadius: BorderRadius.all(Radius.circular(24)),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  _SendButton(enabled: _canSend, onPressed: _send),
                ],
              ),
            ),
          ],
        ],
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
    return IconButton(
      tooltip: Strings.sendTooltip,
      onPressed: enabled ? onPressed : null,
      style: IconButton.styleFrom(
        backgroundColor: enabled
            ? MeshbaseColors.textPrimary
            : MeshbaseColors.surfaceRaised,
        foregroundColor: enabled
            ? MeshbaseColors.ground
            : MeshbaseColors.textSecondary,
      ),
      icon: const Icon(Icons.send),
    );
  }
}

class _ChannelAvatar extends StatelessWidget {
  const _ChannelAvatar();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 36,
      height: 36,
      decoration: const BoxDecoration(
        color: MeshbaseColors.surfaceRaised,
        shape: BoxShape.circle,
      ),
      child: const Icon(
        Icons.chat_bubble_outline,
        size: 18,
        color: MeshbaseColors.textPrimary,
      ),
    );
  }
}

class _NoticeBar extends StatelessWidget {
  const _NoticeBar({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      color: MeshbaseColors.surface,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Text(
        text,
        style: theme.textTheme.bodySmall?.copyWith(
          color: MeshbaseColors.textSecondary,
        ),
      ),
    );
  }
}

class _EmptyThread extends StatelessWidget {
  const _EmptyThread({required this.title});

  final String title;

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
              Icons.chat_bubble_outline,
              size: 56,
              color: MeshbaseColors.textSecondary,
            ),
            const SizedBox(height: 12),
            Text(
              Strings.threadEmpty(title),
              style: theme.textTheme.titleMedium,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

class _TimeDivider extends StatelessWidget {
  const _TimeDivider({required this.time});

  final DateTime time;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Text(
        _formatTime(time),
        style: Theme.of(context).textTheme.bodySmall
            ?.copyWith(color: MeshbaseColors.textSecondary),
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({
    required this.message,
    required this.isChannel,
    this.onRetry,
  });

  final ChatMessageView message;
  final bool isChannel;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final out = message.isOutbound;
    final status = message.status;
    final failed = status == MessageStatus.failed;
    final maxWidth = MediaQuery.sizeOf(context).width * 0.75;

    final bubble = Container(
      constraints: BoxConstraints(maxWidth: maxWidth),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
      decoration: BoxDecoration(
        color: out ? MeshbaseColors.ownBubble : MeshbaseColors.surfaceRaised,
        borderRadius: BorderRadius.only(
          topLeft: const Radius.circular(22),
          topRight: const Radius.circular(22),
          bottomLeft: Radius.circular(out ? 22 : 6),
          bottomRight: Radius.circular(out ? 6 : 22),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            message.text,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: MeshbaseColors.textPrimary,
            ),
          ),
          const SizedBox(height: 2),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (failed)
                const Padding(
                  padding: EdgeInsets.only(right: 3),
                  child: Icon(
                    Icons.close,
                    size: 14,
                    color: MeshbaseColors.danger,
                  ),
                )
              else if (!isChannel && status != null)
                Padding(
                  padding: const EdgeInsets.only(right: 3),
                  child: Tooltip(
                    message: _statusLabel(status),
                    child: Icon(
                      _statusIcon(status),
                      size: 14,
                      color: MeshbaseColors.textSecondary,
                    ),
                  ),
                ),
              Text(
                _formatTime(message.time),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: MeshbaseColors.textSecondary,
                ),
              ),
            ],
          ),
        ],
      ),
    );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 3),
      child: Column(
        crossAxisAlignment: out
            ? CrossAxisAlignment.end
            : CrossAxisAlignment.start,
        children: <Widget>[
          if (isChannel && !out && message.senderName != null)
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 2),
              child: Text(
                message.senderName!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: MeshbaseColors.textSecondary,
                ),
              ),
            )
          else if (!isChannel && !out && message.senderPrefix != null)
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 2),
              child: Text(
                '${Strings.signedSenderLabel}: ${message.senderPrefix}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: MeshbaseColors.textSecondary,
                ),
              ),
            ),
          GestureDetector(onTap: failed ? onRetry : null, child: bubble),
        ],
      ),
    );
  }
}

String _formatTime(DateTime time) {
  final hour = time.hour.toString().padLeft(2, '0');
  final minute = time.minute.toString().padLeft(2, '0');
  return '$hour:$minute';
}

String _statusLabel(MessageStatus status) {
  return switch (status) {
    MessageStatus.queued => Strings.statusQueued,
    MessageStatus.sent => Strings.statusSent,
    MessageStatus.acknowledged => Strings.statusAcknowledged,
    MessageStatus.failed => Strings.statusFailed,
  };
}

IconData _statusIcon(MessageStatus status) {
  return switch (status) {
    MessageStatus.queued => Icons.schedule,
    MessageStatus.sent => Icons.check,
    MessageStatus.acknowledged => Icons.done_all,
    MessageStatus.failed => Icons.error_outline,
  };
}
