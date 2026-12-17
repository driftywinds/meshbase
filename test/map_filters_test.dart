import 'package:flutter_test/flutter_test.dart';
import 'package:meshbase/core/map_state.dart';
import 'package:meshbase/features/map/map_filters.dart';
import 'package:meshbase/features/map/map_markers.dart';

void main() {
  test('filter state tracks type and last-seen changes and resets', () {
    const initial = MapFilters();
    expect(initial.isDefault, isTrue);
    expect(initial.activeCount, 0);

    final noChat = initial.toggleKind(MapMarkerKind.chat, false);
    expect(noChat.isDefault, isFalse);
    expect(noChat.activeCount, 1);
    expect(noChat.visibleKinds.contains(MapMarkerKind.chat), isFalse);
    expect(initial.visibleKinds.contains(MapMarkerKind.chat), isTrue);

    final aged = noChat.withMaxAgeHours(24);
    expect(aged.activeCount, 2);
    expect(aged.maxAgeHours, 24);
    expect(noChat.maxAgeHours, 0);
    expect(aged.toggleKind(MapMarkerKind.chat, true).isDefault, isFalse);
    expect(aged.toggleKind(MapMarkerKind.chat, true).activeCount, 1);
    expect(aged.toggleKind(MapMarkerKind.self, false).activeCount, 2);
    expect(const MapFilters().isDefault, isTrue);
    final prefixed = aged.withKeyPrefix(enabled: true, prefix: 'ab12');
    expect(prefixed.keyPrefixActive, isTrue);
    expect(prefixed.activeCount, 3);
    final invalid = aged.withKeyPrefix(enabled: true, prefix: 'zz');
    expect(invalid.keyPrefixInvalid, isTrue);
    expect(invalid.activeCount, 2);
    expect(prefixed.toggleKind(MapMarkerKind.chat, true).keyPrefix, 'ab12');
  });

  test('saved filter decoding rejects unknown kinds and keeps fallback', () {
    const saved = SavedMapState(
      lat: 1,
      lon: 2,
      zoom: 12,
      visibleKinds: <String>{'chat', 'unknown'},
      maxAgeHours: 168,
    );
    final filters = mapFiltersFromSaved(saved);
    expect(filters.visibleKinds, <MapMarkerKind>{
      MapMarkerKind.chat,
      MapMarkerKind.unknown,
    });
    expect(filters.maxAgeHours, 168);
    const bogus = SavedMapState(
      lat: 1,
      lon: 2,
      zoom: 12,
      visibleKinds: <String>{'chat', 'self', 'bogus'},
      maxAgeHours: 0,
    );
    expect(mapFiltersFromSaved(bogus).isDefault, isTrue);
  });
}
