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
    this.txtType = 0,
    this.senderPrefix,
    this.attempt = 0,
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

  /// The firmware's text type byte (`TXT_TYPE_*`): 0 plain, 1 CLI data,
  /// 2 signed plain (carries [senderPrefix]), 3 CLI command.
  final int txtType;

  /// For text type 2 only: the four-byte sender public-key prefix the radio
  /// received, as lowercase hex. It is all the host frame carries — no
  /// signature is exposed to the host.
  final String? senderPrefix;

  /// The firmware's attempt byte (0–3 in the plaintext; higher values append
  /// an extra byte and lower the text limit to 158 bytes).
  final int attempt;

  ChatMessageView copyWith({MessageStatus? status, int? attempt}) =>
      ChatMessageView(
        id: id,
        text: text,
        isOutbound: isOutbound,
        time: time,
        status: status ?? this.status,
        senderName: senderName,
        txtType: txtType,
        senderPrefix: senderPrefix,
        attempt: attempt ?? this.attempt,
      );
}

String formatMessageTime(DateTime time) {
  final hour = time.hour.toString().padLeft(2, '0');
  final minute = time.minute.toString().padLeft(2, '0');
  return '$hour:$minute';
}

const List<String> _weekdays = <String>[
  'Mon',
  'Tue',
  'Wed',
  'Thu',
  'Fri',
  'Sat',
  'Sun',
];

const List<String> _months = <String>[
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// True when both instants fall on the same calendar day (local time).
bool isSameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// The whole days between the calendar dates of [from] and [to], ignoring the
/// time of day (so 23:59 to 00:01 is one day).
int _calendarDaysBetween(DateTime from, DateTime to) {
  final a = DateTime.utc(from.year, from.month, from.day);
  final b = DateTime.utc(to.year, to.month, to.day);
  return b.difference(a).inDays;
}

/// The label of a day separator inside a thread: `Today`, `Yesterday`, then
/// `Mon 12 Oct`, with the year added once it is not the current one.
String formatDayLabel(DateTime day, {DateTime? now}) {
  final current = now ?? DateTime.now();
  final diff = _calendarDaysBetween(day, current);
  if (diff == 0) return 'Today';
  if (diff == 1) return 'Yesterday';
  final base =
      '${_weekdays[day.weekday - 1]} ${day.day} ${_months[day.month - 1]}';
  return day.year == current.year ? base : '$base ${day.year}';
}

/// The compact timestamp on a chat-list row: the time today, `Yesterday`, the
/// weekday within the last week, then `12 Oct` (with the year when it is not
/// the current one).
String formatListTimestamp(DateTime time, {DateTime? now}) {
  final current = now ?? DateTime.now();
  final diff = _calendarDaysBetween(time, current);
  if (diff <= 0) return formatMessageTime(time);
  if (diff == 1) return 'Yesterday';
  if (diff < 7) return _weekdays[time.weekday - 1];
  final base = '${time.day} ${_months[time.month - 1]}';
  return time.year == current.year ? base : '$base ${time.year}';
}

/// How long ago [time] was, for a node row: `just now`, `12m ago`, `3h ago`,
/// `Yesterday`, then the date as in [formatListTimestamp].
String formatAge(DateTime time, {DateTime? now}) {
  final current = now ?? DateTime.now();
  final elapsed = current.difference(time);
  if (elapsed.isNegative || elapsed.inMinutes < 1) return 'just now';
  if (elapsed.inMinutes < 60) return '${elapsed.inMinutes}m ago';
  if (elapsed.inHours < 24 && isSameDay(time, current)) {
    return '${elapsed.inHours}h ago';
  }
  return formatListTimestamp(time, now: current);
}
