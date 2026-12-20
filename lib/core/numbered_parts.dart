import 'chat_message.dart';

/// A display hint, never a stored message. The companion protocol's Message
/// Handling example uses [1/3] prefixes but carries no multipart identity.
final _lastMarker = RegExp(r'^\[([1-9][0-9]*)/([1-9][0-9]*)\] ');

String? joinedChatParts(
  List<ChatMessageView> messages,
  int end, {
  required bool channel,
  required Duration groupGap,
}) {
  final last = messages[end];
  if (last.isOutbound || last.txtType != 0 || !last.text.startsWith('['))
    return null;
  if (channel && (last.senderName == null || last.senderName!.trim().isEmpty))
    return null;
  final match = _lastMarker.firstMatch(last.text);
  if (match == null || match[1] != match[2]) return null;
  final total = int.tryParse(match[1]!);
  if (total == null || total < 2 || total > end + 1) return null;
  final start = end + 1 - total;
  final combined = StringBuffer();
  for (var i = start; i <= end; i++) {
    final m = messages[i];
    final marker = '[${i - start + 1}/$total] ';
    if (m.isOutbound ||
        m.txtType != 0 ||
        m.senderName != last.senderName ||
        m.senderPrefix != last.senderPrefix ||
        m.frameSenderPrefix != last.frameSenderPrefix ||
        !m.text.startsWith(marker) ||
        m.text.length == marker.length)
      return null;
    if (i > start) {
      final gap = m.time.difference(messages[i - 1].time);
      if (gap.isNegative || gap >= groupGap) return null;
    }
    combined.write(m.text.substring(marker.length));
  }
  return combined.toString();
}
