import 'dart:convert';

/// The number of mention suggestions offered at once. This is a UI cap taken
/// from the MeshCore Open convention (research #139), not a protocol limit:
/// nothing about a mention leaves the phone as a mention.
const int mentionSuggestionLimit = 8;

/// One active `@` mention being typed in a channel composer.
///
/// [start] is the index of the `@`; [end] is the collapsed caret, so
/// `text.substring(start + 1, end)` is the partial name being matched.
class MentionQuery {
  const MentionQuery({
    required this.start,
    required this.end,
    required this.query,
  });

  final int start;
  final int end;
  final String query;
}

/// The result of accepting a suggestion: the new composer text and where the
/// collapsed caret goes (just after the inserted trailing space).
class MentionInsertion {
  const MentionInsertion({required this.text, required this.cursor});

  final String text;
  final int cursor;
}

final RegExp _whitespace = RegExp(r'\s', unicode: true);

/// Line breaks rejected in mention candidate names: LF, CR, VT, FF, NEL and
/// the Unicode line and paragraph separators. A name containing one would
/// otherwise produce a multiline `@[Name] ` token.
final RegExp _lineBreak = RegExp(r'[\n\r\u000B\u000C\u0085\u2028\u2029]');

/// Finds the mention token the caret is inside, if any.
///
/// The convention is MeshCore Open's local text convention (research #139):
/// an `@` at the start of the text or directly after whitespace opens a
/// mention; a space, line break, `[` or `]`, a non-collapsed selection, or an
/// `@` that follows a non-whitespace character dismisses it. This function
/// reads only the text before the caret, so a caret moved back into an earlier
/// token shows the suggestions for that token.
MentionQuery? findMentionQuery(
  String text, {
  required int selectionStart,
  required int selectionEnd,
}) {
  if (selectionStart != selectionEnd) return null;
  final cursor = selectionStart;
  if (cursor <= 0 || cursor > text.length) return null;
  final at = text.lastIndexOf('@', cursor - 1);
  if (at < 0) return null;
  if (at > 0) {
    final before = String.fromCharCode(text.substring(0, at).runes.last);
    if (!_whitespace.hasMatch(before)) return null;
  }
  final query = text.substring(at + 1, cursor);
  if (query.contains('[') || query.contains(']')) return null;
  if (query.isNotEmpty && _whitespace.hasMatch(query)) return null;
  if (query.contains('@')) return null;
  return MentionQuery(start: at, end: cursor, query: query);
}

/// Ranked mention suggestions for [query] from recent inbound channel senders
/// followed by local contacts.
///
/// Names are trimmed; empty names, names containing `]` or any line break
/// (LF, CR, VT, FF, NEL and the Unicode U+2028/U+2029 separators) and the
/// local node's own name (case-insensitive) are dropped. Duplicates are
/// collapsed case-insensitively, with the first source winning: a recent
/// sender shadows a contact with the same name. Recent senders are always
/// listed before contacts, and at most [limit] names are returned.
///
/// Matching is case-insensitive and fuzzy: prefix matches rank first,
/// then substring matches by position, then ordered subsequences (with a
/// tighter span first). Regex characters and spaces in the query are literal.
List<String> mentionSuggestions({
  required String query,
  required Iterable<String> recentInboundSenders,
  required Iterable<String> contactNames,
  required String localNodeName,
  int limit = mentionSuggestionLimit,
}) {
  if (limit <= 0) return const <String>[];
  final self = localNodeName.trim().toLowerCase();
  final seen = <String>{};
  final result = <String>[];

  void addFrom(Iterable<String> names) {
    final matches = <(String, int, int, int, int)>[];
    var order = 0;
    for (final raw in names) {
      final name = raw.trim();
      if (name.isEmpty || name.contains(']') || _lineBreak.hasMatch(name)) {
        continue;
      }
      final lower = name.toLowerCase();
      if (lower == self) continue;
      if (!seen.add(lower)) continue;
      final score = _matchScore(lower, query.trim().toLowerCase());
      if (score == null) continue;
      matches.add((name, score.$1, score.$2, score.$3, order));
      order++;
    }
    matches.sort((a, b) {
      var compared = a.$2.compareTo(b.$2);
      if (compared != 0) return compared;
      compared = a.$3.compareTo(b.$3);
      if (compared != 0) return compared;
      compared = a.$4.compareTo(b.$4);
      if (compared != 0) return compared;
      return a.$5.compareTo(b.$5);
    });
    for (final match in matches) {
      if (result.length >= limit) return;
      result.add(match.$1);
    }
  }

  addFrom(recentInboundSenders);
  if (result.length < limit) addFrom(contactNames);
  return result;
}

/// `(tier, startRune, gap)` for [query] against a lowercased [name], or null.
/// Tier 0 is a prefix, 1 a substring, 2 an ordered subsequence.
(int, int, int)? _matchScore(String name, String query) {
  if (query.isEmpty) return (0, 0, 0);
  if (name.startsWith(query)) return (0, 0, 0);
  final substring = name.indexOf(query);
  if (substring >= 0) {
    return (1, name.substring(0, substring).runes.length, 0);
  }
  final nameRunes = name.runes.toList();
  final queryRunes = query.runes.toList();
  var queryIndex = 0;
  var first = -1;
  var last = -1;
  for (var i = 0; i < nameRunes.length && queryIndex < queryRunes.length; i++) {
    if (nameRunes[i] != queryRunes[queryIndex]) continue;
    if (first == -1) first = i;
    last = i;
    queryIndex++;
  }
  if (queryIndex != queryRunes.length) return null;
  return (2, first, last - first - (queryRunes.length - 1));
}

/// Replaces the active [query] with the bracketed `@[name] ` token, inserts
/// the literal trailing space and returns the collapsed caret after it.
///
/// Returns null when the resulting text would exceed [maxBytes] UTF-8 bytes.
/// The trailing space is part of the token and therefore of the budget; a
/// token that cannot fit is refused whole and the composer is left untouched.
/// [name] is inserted literally, with no escaping. A name containing `]` or a
/// line break is refused rather than producing a malformed or multiline token;
/// the suggestion list already drops those names.
MentionInsertion? applyMention({
  required String text,
  required MentionQuery query,
  required String name,
  required int maxBytes,
}) {
  if (query.start < 0 || query.start > query.end || query.end > text.length) {
    return null;
  }
  if (name.contains(']') || _lineBreak.hasMatch(name)) return null;
  final token = '@[$name] ';
  final next = text.replaceRange(query.start, query.end, token);
  if (utf8.encode(next).length > maxBytes) return null;
  return MentionInsertion(text: next, cursor: query.start + token.length);
}
