import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:meshcore_protocol/meshcore_protocol.dart';

import '../../app/theme/meshbase_theme.dart';
import '../../core/strings.dart';

/// The state of an outbound direct message, as the radio reported it.
enum MessageStatus { queued, sent, acknowledged, failed }

/// One message as the thread needs it. Deliberately not the store's row type:
/// the UI depends on what a thread shows, not on the database's columns.
@immutable
class ChatMessageView {
  const ChatMessageView({
    required this.id,
    required this.text,
    required this.isOutbound,
    required this.time,
    this.status,
    this.senderName,
  });

  final String id;
  final String text;
  final bool isOutbound;
  final DateTime time;

  /// Null for inbound messages and for channel messages, which have no
  /// per-recipient acknowledgement.
  final MessageStatus? status;

  /// The sender's claimed name; present on channel messages only.
  final String? senderName;
}

/// A conversation: channel or direct message. One layout for both; the
/// differences are named in `docs/chat-thread.md`.
class ChatThreadPage extends StatefulWidget {
  const ChatThreadPage({
    required this.title,
    required this.isChannel,
    this.subtitle,
    this.messages = const <ChatMessageView>[],
    this.connected = true,
    this.onSend,
    this.onRetry,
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final remaining = maxTextLength - _byteCount;

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(widget.title),
            if (widget.subtitle != null)
              Text(
                widget.subtitle!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: MeshbaseColors.textSecondary,
                ),
              ),
          ],
        ),
        actions: const <Widget>[
          IconButton(icon: Icon(Icons.more_vert), onPressed: null),
        ],
      ),
      body: Column(
        children: <Widget>[
          if (widget.isChannel) const _NoticeBar(text: Strings.channelWarning),
          if (!widget.connected)
            const _NoticeBar(text: Strings.radioDisconnectedBar),
          Expanded(
            child: _messages.isEmpty
                ? const _EmptyThread()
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
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: <Widget>[
                Expanded(
                  child: TextField(
                    controller: _controller,
                    minLines: 1,
                    maxLines: 4,
                    decoration: const InputDecoration(
                      hintText: Strings.composerHint,
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(left: 4),
                  child: IconButton(
                    icon: const Icon(Icons.send),
                    tooltip: Strings.sendTooltip,
                    onPressed: _canSend ? _send : null,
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
  const _EmptyThread();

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
            const SizedBox(height: 12),
            Text(Strings.threadNoMessages, style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(
              Strings.threadNoMessagesBody,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: MeshbaseColors.textSecondary,
              ),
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
    final showStatus = out && !isChannel && status != null;
    final failed = status == MessageStatus.failed;

    final bubble = Container(
      constraints: const BoxConstraints(maxWidth: 320),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: out ? MeshbaseColors.surfaceRaised : MeshbaseColors.surface,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Text(
        message.text,
        style: theme.textTheme.bodyMedium?.copyWith(
          color: MeshbaseColors.textPrimary,
        ),
      ),
    );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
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
            ),
          GestureDetector(onTap: failed ? onRetry : null, child: bubble),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                _formatTime(message.time),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: MeshbaseColors.textSecondary,
                ),
              ),
              if (showStatus)
                Padding(
                  padding: const EdgeInsets.only(left: 4),
                  child: Tooltip(
                    message: _statusLabel(status),
                    child: Icon(
                      _statusIcon(status),
                      size: 14,
                      color: failed
                          ? MeshbaseColors.danger
                          : MeshbaseColors.textSecondary,
                    ),
                  ),
                ),
            ],
          ),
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
