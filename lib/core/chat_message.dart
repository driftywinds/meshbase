import 'package:material_ui/material_ui.dart';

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

  ChatMessageView copyWith({MessageStatus? status}) => ChatMessageView(
    id: id,
    text: text,
    isOutbound: isOutbound,
    time: time,
    status: status ?? this.status,
    senderName: senderName,
  );
}

String formatMessageTime(DateTime time) {
  final hour = time.hour.toString().padLeft(2, '0');
  final minute = time.minute.toString().padLeft(2, '0');
  return '$hour:$minute';
}
