import 'package:material_ui/material_ui.dart';

import 'strings.dart';

/// The state of an outbound direct message, as the radio reported it.
enum MessageStatus {
  queued,
  sent,
  acknowledged,
  failed,
  sending,
  unconfirmed,
  localFailure,
  rejected,
  cancelled,
  expired;

  bool get retryable =>
      this == failed ||
      this == unconfirmed ||
      this == localFailure ||
      this == rejected;
  bool get uncertain => this == failed || this == unconfirmed;
}

/// One message as the thread needs it. Deliberately not the store's row type:
/// the UI depends on what a thread shows, not on the database's columns.
@immutable
class ChatMessageView {
  const ChatMessageView({
    required this.id,
    required this.text,
    required this.isOutbound,
    required this.time,
    this.receivedAt,
    this.wireTimestamp,
    this.status,
    this.senderName,
    this.txtType = 0,
    this.senderPrefix,
    this.frameSenderPrefix,
    this.attempt = 0,
    this.snr,
    this.pathLength,
    this.ackTripTimeMs,
  });

  final String id;
  final String text;
  final bool isOutbound;
  final DateTime time;
  // Outbound queue time can differ from the sender timestamp on air.
  final int? wireTimestamp;

  /// When this phone received an inbound message, from the store's
  /// `received_at` column. The sender-supplied [time] is unauthenticated and
  /// may be wrong or deliberately in the future; the chat list orders by this
  /// arrival time instead. Null for outbound messages and for rows that were
  /// never stored.
  final DateTime? receivedAt;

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

  /// Peer key prefix from the envelope of a direct frame, distinct from any
  /// signed-plaintext [senderPrefix]. Stored in memory on the inbound view.
  final String? frameSenderPrefix;

  /// The firmware's attempt byte (0–3 in the plaintext; higher values append
  /// an extra byte and lower the text limit to 158 bytes).
  final int attempt;

  /// Received signal-to-noise ratio in dB reported by the radio for a V3
  /// contact/channel message or a channel-data frame. Null when the frame
  /// does not carry SNR (sent messages and legacy frames).
  final double? snr;

  /// Encoded incoming path-length metadata from the received frame, or null
  /// when the radio reported none. The firmware sends `pkt->path_len` only
  /// for flooded packets and 0xFF for a direct route (`MyMesh.cpp:440,559,604`
  /// at `companion-v1.19.0`); 0xFF is preserved as the explicit direct-route
  /// sentinel and must not be confused with a missing legacy value.
  /// The byte is encoded, not a raw hop count: low six bits are the hop
  /// count and the top two bits plus one are the hash size
  /// (`src/Packet.cpp:13-17`).
  final int? pathLength;

  /// Radio-reported trip time in milliseconds from
  /// `PUSH_CODE_SEND_CONFIRMED` when its ACK matched this direct send
  /// (`MyMesh.cpp:404-425`). Null until acknowledged or when not reported.
  final int? ackTripTimeMs;

  /// The decoded hop count when [pathLength] is a valid receive encoding.
  int? get pathHopCount {
    final encoded = pathLength;
    if (encoded == null || !isValidIncomingPathLength(encoded)) return null;
    return encoded & 0x3F;
  }

  /// The hash size in bytes when [pathLength] is a valid receive encoding.
  int? get pathHashSize {
    final encoded = pathLength;
    if (encoded == null || !isValidIncomingPathLength(encoded)) return null;
    return (encoded >> 6) + 1;
  }

  bool get hasPathMetadata => pathHopCount != null && pathHashSize != null;

  ChatMessageView copyWith({
    MessageStatus? status,
    int? attempt,
    int? wireTimestamp,
    double? snr,
    int? pathLength,
    int? ackTripTimeMs,
  }) => ChatMessageView(
    id: id,
    text: text,
    isOutbound: isOutbound,
    time: time,
    wireTimestamp: wireTimestamp ?? this.wireTimestamp,
    receivedAt: receivedAt,
    status: status ?? this.status,
    senderName: senderName,
    txtType: txtType,
    senderPrefix: senderPrefix,
    frameSenderPrefix: frameSenderPrefix,
    attempt: attempt ?? this.attempt,
    snr: snr ?? this.snr,
    pathLength: pathLength ?? this.pathLength,
    ackTripTimeMs: ackTripTimeMs ?? this.ackTripTimeMs,
  );
}

/// Retains the envelope peer key without altering persisted, signed sender
/// metadata. [frameSenderPrefix] is an app-only runtime annotation for the
/// already-received frame; it does not claim the prefix identifies a contact.
ChatMessageView withFrameSenderPrefix(ChatMessageView message, String prefix) =>
    message.frameSenderPrefix == prefix
    ? message
    : ChatMessageView(
        id: message.id,
        text: message.text,
        isOutbound: message.isOutbound,
        time: message.time,
        wireTimestamp: message.wireTimestamp,
        status: message.status,
        senderName: message.senderName,
        txtType: message.txtType,
        senderPrefix: message.senderPrefix,
        frameSenderPrefix: prefix,
        attempt: message.attempt,
        snr: message.snr,
        pathLength: message.pathLength,
        ackTripTimeMs: message.ackTripTimeMs,
      );

/// Whether [encoded] is a valid receive path-length byte under the firmware's
/// `Packet::isValidPathLen` rule: low six bits are the hop/hash count, the top
/// two bits plus one are the hash size, hash size 4 is reserved and the total
/// path bytes may not exceed `MAX_PATH_SIZE` 64 (`src/Packet.cpp:13-17`,
/// `src/MeshCore.h:22` at `companion-v1.19.0`).
bool isValidIncomingPathLength(int encoded) {
  if (encoded < 0 || encoded > 0xFF) return false;
  final hashCount = encoded & 0x3F;
  final hashSize = (encoded >> 6) + 1;
  if (hashSize == 4) return false;
  return hashCount * hashSize <= 64;
}

/// Normalizes a received path-length byte. Invalid encodings become null;
/// valid encodings and the explicit 0xFF direct-route sentinel are kept as
/// the metadata the radio reported.
int? decodeIncomingPathLength(int encoded) {
  if (encoded == 0xFF) return encoded;
  if (!isValidIncomingPathLength(encoded)) return null;
  return encoded;
}

String formatMessageTime(DateTime time) {
  final hour = time.hour.toString().padLeft(2, '0');
  final minute = time.minute.toString().padLeft(2, '0');
  return '$hour:$minute';
}

List<String> get _weekdays => <String>[
  strings.chatMessageMon,
  strings.chatMessageTue,
  strings.chatMessageWed,
  strings.chatMessageThu,
  strings.chatMessageFri,
  strings.chatMessageSat,
  strings.chatMessageSun,
];

List<String> get _months => <String>[
  strings.chatMessageJan,
  strings.chatMessageFeb,
  strings.chatMessageMar,
  strings.chatMessageApr,
  strings.chatMessageMay,
  strings.chatMessageJun,
  strings.chatMessageJul,
  strings.chatMessageAug,
  strings.chatMessageSep,
  strings.chatMessageOct,
  strings.chatMessageNov,
  strings.chatMessageDec,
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
  if (diff == 0) return strings.chatMessageToday;
  if (diff == 1) return strings.chatMessageYesterday;
  final base = strings.chatDayLabel(
    _weekdays[day.weekday - 1],
    day.day,
    _months[day.month - 1],
  );
  return day.year == current.year
      ? base
      : strings.chatDateWithYear(base, day.year);
}

/// The compact timestamp on a chat-list row: the time today, `Yesterday`, the
/// weekday within the last week, then `12 Oct` (with the year when it is not
/// the current one).
String formatListTimestamp(DateTime time, {DateTime? now}) {
  final current = now ?? DateTime.now();
  final diff = _calendarDaysBetween(time, current);
  if (diff <= 0) return formatMessageTime(time);
  if (diff == 1) return strings.chatMessageYesterday;
  if (diff < 7) return _weekdays[time.weekday - 1];
  final base = strings.chatShortDate(time.day, _months[time.month - 1]);
  return time.year == current.year
      ? base
      : strings.chatDateWithYear(base, time.year);
}

/// A full date and time for a fact row: `21 Dec, 15:58`, with the year when it
/// is not the current one and seconds only where a clock is being checked.
String formatDateTime(DateTime time, {DateTime? now, bool seconds = false}) {
  final base = strings.chatShortDate(time.day, _months[time.month - 1]);
  final date = time.year == (now ?? DateTime.now()).year
      ? base
      : strings.chatDateWithYear(base, time.year);
  final suffix = seconds ? ':${time.second.toString().padLeft(2, '0')}' : '';
  return '$date, ${formatMessageTime(time)}$suffix';
}

/// A battery reading in volts, `4.03 V`, wherever one is shown.
String formatVolts(int millivolts) =>
    '${(millivolts / 1000).toStringAsFixed(2)} V';

/// How long something has run: `45s`, `12m`, `7h 41m`, `3d 4h`.
String formatDuration(Duration duration) {
  if (duration.inMinutes < 1)
    return strings.durationSeconds(duration.inSeconds);
  if (duration.inHours < 1) return strings.compactMinutes(duration.inMinutes);
  if (duration.inDays < 1) {
    return '${strings.compactHours(duration.inHours)} '
        '${strings.compactMinutes(duration.inMinutes % 60)}';
  }
  return '${strings.durationDays(duration.inDays)} '
      '${strings.compactHours(duration.inHours % 24)}';
}

/// How long ago [time] was, for a node row: `just now`, `12m ago`, `3h ago`,
/// `Yesterday`, then the date as in [formatListTimestamp].
String formatAge(DateTime time, {DateTime? now}) {
  final current = now ?? DateTime.now();
  final elapsed = current.difference(time);
  if (elapsed.isNegative || elapsed.inMinutes < 1)
    return strings.chatMessageJustNow;
  if (elapsed.inMinutes < 60) return strings.chatMessageMAgo(elapsed.inMinutes);
  if (elapsed.inHours < 24 && isSameDay(time, current)) {
    return strings.chatMessageHAgo(elapsed.inHours);
  }
  return formatListTimestamp(time, now: current);
}

/// The compact list-row age drops `ago` within the day (`12m`, `3h`).
/// Beyond today it always gives an explicit date (`19 Dec 2026` or
/// `19 Dec` in the current year), never an ambiguous weekday.
String formatShortAge(DateTime time, {DateTime? now}) {
  final current = now ?? DateTime.now();
  final elapsed = current.difference(time);
  if (elapsed.isNegative || elapsed.inMinutes < 1)
    return strings.chatMessageJustNow;
  if (elapsed.inMinutes < 60) return strings.compactMinutes(elapsed.inMinutes);
  if (elapsed.inHours < 24 && isSameDay(time, current)) {
    return strings.compactHours(elapsed.inHours);
  }
  final base = strings.chatShortDate(time.day, _months[time.month - 1]);
  return time.year == current.year
      ? base
      : strings.chatDateWithYear(base, time.year);
}
