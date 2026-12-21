enum ChatItemKind { link, coordinates, phone }

typedef ChatItem = ({ChatItemKind kind, String text});

/// Local extraction for individual copy actions. Never fetch links, dial,
/// geocode, or register any external intent while rendering a message.
List<ChatItem> chatItems(String text) {
  final matches = RegExp(
    r'''https?://[^\s<>"']+'''
    r'|[-+]?\d{1,2}\.\d{2,}\s*,\s*[-+]?\d{1,3}\.\d{2,}'
    r'|\+?\d[\d() -]{5,23}\d',
    caseSensitive: false,
  );
  final items = <ChatItem>{};
  final word = RegExp(r'[\w.+]');
  for (final match in matches.allMatches(text)) {
    if (match.start > 0 && word.hasMatch(text[match.start - 1])) continue;
    final value = match[0]!;
    if (value.toLowerCase().startsWith('http')) {
      final clean = value.replaceFirst(RegExp(r'[.,;:!?]+$'), '');
      final url = Uri.tryParse(clean);
      if (url != null &&
          url.hasAuthority &&
          url.host.isNotEmpty &&
          url.userInfo.isEmpty) {
        items.add((kind: ChatItemKind.link, text: clean));
      }
      continue;
    }
    if (match.end < text.length && RegExp(r'\w').hasMatch(text[match.end]))
      continue;
    if (value.contains(',')) {
      final parts = value.split(',');
      if (double.parse(parts.first).abs() <= 90 &&
          double.parse(parts.last).abs() <= 180) {
        items.add((kind: ChatItemKind.coordinates, text: value));
      }
    } else {
      final digits = value.replaceAll(RegExp(r'\D'), '');
      if (digits.length >= 7 &&
          digits.length <= 15 &&
          !RegExp(r'^\d{4}-\d\d-\d\d$').hasMatch(value)) {
        items.add((kind: ChatItemKind.phone, text: value));
      }
    }
  }
  return items.toList();
}
