import '../../core/app_model.dart';
import 'map_markers.dart';

enum MapSearchRank { exact, prefix, wordStart, substring, keyPrefix }

class MapSearchMatch {
  const MapSearchMatch({required this.contact, required this.rank});
  final ContactView contact;
  final MapSearchRank rank;

  bool get hasReportedLocation =>
      isPlausibleMapPosition(contact.latE6, contact.lonE6);
}

String? _hexPrefix(String query) {
  var cleaned = query;
  if (cleaned.startsWith('<'))
    cleaned = cleaned.substring(1).replaceAll('>', '');
  if (cleaned.startsWith('0x')) cleaned = cleaned.substring(2);
  cleaned = cleaned.replaceAll(' ', '');
  if (cleaned.length < 2 || !RegExp(r'^[0-9a-f]+$').hasMatch(cleaned)) {
    return null;
  }
  return cleaned;
}

MapSearchRank? _nameRank(String candidate, String query) {
  final name = candidate.trim().toLowerCase();
  if (name.isEmpty) return null;
  if (name == query) return MapSearchRank.exact;
  if (name.startsWith(query)) return MapSearchRank.prefix;
  final words = name.split(RegExp(r'[^a-z0-9]+'));
  if (words.any((String word) => word.isNotEmpty && word.startsWith(query))) {
    return MapSearchRank.wordStart;
  }
  if (name.contains(query)) return MapSearchRank.substring;
  return null;
}

/// Reference-style name/key ranking adapted to `ContactView` (no fuzzy typo
/// layer yet): exact > prefix > word start > substring > public-key prefix.
MapSearchRank? rankMapContact(ContactView contact, String query) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return null;
  MapSearchRank? best;
  for (final candidate in <String>[
    contact.displayName,
    contact.name,
    contact.advertName,
    contact.localName,
  ]) {
    final rank = _nameRank(candidate, q);
    if (rank != null && (best == null || rank.index < best.index)) best = rank;
  }
  if (best != null) return best;
  final hex = _hexPrefix(q);
  if (hex != null && contact.publicKeyHex.toLowerCase().startsWith(hex)) {
    return MapSearchRank.keyPrefix;
  }
  return null;
}

List<MapSearchMatch> searchMapContacts(AppModel model, String query) {
  final matches = <MapSearchMatch>[
    for (final contact in model.contacts)
      if (rankMapContact(contact, query) case final rank?)
        MapSearchMatch(contact: contact, rank: rank),
  ];
  matches.sort((MapSearchMatch a, MapSearchMatch b) {
    final byRank = a.rank.index.compareTo(b.rank.index);
    if (byRank != 0) return byRank;
    if (a.hasReportedLocation != b.hasReportedLocation) {
      return a.hasReportedLocation ? -1 : 1;
    }
    final aTime = a.contact.lastAdvert?.millisecondsSinceEpoch ?? 0;
    final bTime = b.contact.lastAdvert?.millisecondsSinceEpoch ?? 0;
    final byTime = bTime.compareTo(aTime);
    if (byTime != 0) return byTime;
    return a.contact.displayName.toLowerCase().compareTo(
      b.contact.displayName.toLowerCase(),
    );
  });
  return matches.take(8).toList();
}
