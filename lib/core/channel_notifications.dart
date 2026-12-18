/// The per-channel local notification preference.
///
/// This is an app-only setting: no protocol or firmware field represents it.
/// [all] is the default and keeps the original notify-everything behaviour;
/// [muted] reuses the existing thread mute; [mentionsOnly] filters on the local
/// text convention checked by [channelBodyMentionsLocalNode].
enum ChannelNotificationMode { all, mentionsOnly, muted }

final RegExp _wordRune = RegExp(r'[\p{L}\p{N}_]', unicode: true);

/// True when the untrusted channel message [body] mentions [localNodeName]
/// under MeshCore Open's client-only text convention (research #139).
///
/// [body] is the text after the firmware's `"<claimed name>: "` prefix is
/// split off, never the claimed sender name. A match is either the literal
/// `@[name]` anywhere or the plain `@name` with no Unicode letter, digit or
/// underscore immediately before the `@` or after the name. Matching is
/// case-insensitive, and spaces and regex characters in the name are literal
/// (this is not a regular expression). A missing, empty or whitespace-only
/// [localNodeName] never matches.
///
/// Channel text is unauthenticated, so this is an approximate, spoofable text
/// match and not identity proof that someone addressed this radio.
bool channelBodyMentionsLocalNode(String body, String localNodeName) {
  final name = localNodeName.trim().toLowerCase();
  if (name.isEmpty || body.isEmpty) return false;
  final lowerBody = body.toLowerCase();
  if (lowerBody.contains('@[$name]')) return true;
  final plain = '@$name';
  var from = 0;
  while (true) {
    final index = lowerBody.indexOf(plain, from);
    if (index < 0) return false;
    final before = _runeBefore(lowerBody, index);
    final after = _runeAfter(lowerBody, index + plain.length);
    final beforeOk = before == null || !_wordRune.hasMatch(before);
    final afterOk = after == null || !_wordRune.hasMatch(after);
    if (beforeOk && afterOk) return true;
    from = index + 1;
  }
}

String? _runeBefore(String text, int index) {
  if (index <= 0) return null;
  return String.fromCharCode(text.substring(0, index).runes.last);
}

String? _runeAfter(String text, int index) {
  if (index >= text.length) return null;
  return String.fromCharCode(text.substring(index).runes.first);
}
