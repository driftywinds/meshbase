import '../../core/map_state.dart';
import '../../core/strings.dart';
import 'map_markers.dart';

/// Contact types with individual map filter toggles, in display order.
const List<MapMarkerKind> kMapFilterKinds = <MapMarkerKind>[
  MapMarkerKind.chat,
  MapMarkerKind.repeater,
  MapMarkerKind.roomServer,
  MapMarkerKind.sensor,
];

/// All contact kinds shown when no type filter is active (including the
/// fallback for an unrecognised advert type).
const Set<MapMarkerKind> kMapContactKinds = <MapMarkerKind>{
  ...kMapFilterKinds,
  MapMarkerKind.unknown,
};

/// Legend order: contact types first, then the self marker.
const List<MapMarkerKind> kMapLegendOrder = <MapMarkerKind>[
  MapMarkerKind.chat,
  MapMarkerKind.repeater,
  MapMarkerKind.roomServer,
  MapMarkerKind.sensor,
  MapMarkerKind.unknown,
  MapMarkerKind.self,
];

/// Last-seen cutoffs in hours; `0` is the reference all-time value.
const List<int> kMapTimeFilterHours = <int>[0, 1, 24, 168, 720, 4380];

/// A chip's identity and action are independent of its translated label.
typedef AppliedMapFilter = ({
  String id,
  String label,
  MapFilters Function(MapFilters current) remove,
});

/// In-memory map filter state for the core local map.
class MapFilters {
  const MapFilters({
    this.visibleKinds = kMapContactKinds,
    this.maxAgeHours = 0,
    this.keyPrefixEnabled = false,
    this.keyPrefix = '',
  });

  final Set<MapMarkerKind> visibleKinds;
  final int maxAgeHours;
  final bool keyPrefixEnabled;
  final String keyPrefix;

  bool get keyPrefixActive =>
      keyPrefixEnabled && _validHexPrefix(keyPrefix.trim());

  bool get keyPrefixInvalid =>
      keyPrefixEnabled &&
      keyPrefix.trim().isNotEmpty &&
      !_validHexPrefix(keyPrefix.trim());

  bool get isDefault =>
      maxAgeHours == 0 &&
      !keyPrefixEnabled &&
      keyPrefix.isEmpty &&
      kMapContactKinds.every(visibleKinds.contains) &&
      visibleKinds.every(kMapContactKinds.contains);

  int get activeCount =>
      kMapFilterKinds.where((kind) => !visibleKinds.contains(kind)).length +
      (maxAgeHours > 0 ? 1 : 0) +
      (keyPrefixActive ? 1 : 0);

  /// A compact applied-filter chip description: one per active condition.
  /// Types removed from [visibleKinds] are active conditions; the last-seen
  /// window and a valid key prefix are active when set. An invalid key prefix
  /// is not applied, so it is not shown here (the sheet explains the error).
  List<AppliedMapFilter> get appliedFilters => <AppliedMapFilter>[
    for (final kind in kMapFilterKinds)
      if (!visibleKinds.contains(kind))
        (
          id: 'kind-${kind.name}',
          label: mapMarkerKindLabel(kind),
          remove: (current) => current.toggleKind(kind, true),
        ),
    if (maxAgeHours > 0)
      (
        id: 'age',
        label: mapFilterAgeLabel(maxAgeHours),
        remove: (current) => current.clearMaxAge(),
      ),
    if (keyPrefixActive)
      (
        id: 'prefix',
        label: strings.mapFiltersKey(keyPrefix.trim()),
        remove: (current) => current.clearKeyPrefix(),
      ),
  ];

  List<String> get appliedLabels => [
    for (final chip in appliedFilters) chip.label,
  ];

  MapFilters clearMaxAge() => withMaxAgeHours(0);

  MapFilters clearKeyPrefix() => withKeyPrefix(enabled: false, prefix: '');

  MapFilters toggleKind(MapMarkerKind kind, bool visible) {
    if (!kMapContactKinds.contains(kind)) return this;
    final next = Set<MapMarkerKind>.of(visibleKinds);
    if (visible) {
      next.add(kind);
    } else {
      next.remove(kind);
    }
    return MapFilters(
      visibleKinds: next,
      maxAgeHours: maxAgeHours,
      keyPrefixEnabled: keyPrefixEnabled,
      keyPrefix: keyPrefix,
    );
  }

  MapFilters withMaxAgeHours(int hours) => MapFilters(
    visibleKinds: visibleKinds,
    maxAgeHours: hours,
    keyPrefixEnabled: keyPrefixEnabled,
    keyPrefix: keyPrefix,
  );

  MapFilters withKeyPrefix({required bool enabled, required String prefix}) =>
      MapFilters(
        visibleKinds: visibleKinds,
        maxAgeHours: maxAgeHours,
        keyPrefixEnabled: enabled,
        keyPrefix: prefix,
      );
}

String mapFilterAgeLabel(int hours) => switch (hours) {
  1 => strings.mapFilterOneHour,
  24 => strings.mapFilterOneDay,
  168 => strings.mapFilterSevenDays,
  720 => strings.mapFilterThirtyDays,
  4380 => strings.mapFilterSixMonths,
  _ => '$hours h',
};

bool _validHexPrefix(String value) =>
    value.length >= 2 &&
    value.length <= 64 &&
    RegExp(r'^[0-9a-fA-F]+$').hasMatch(value);

/// Converts persisted kind names back to contact filter kinds. Unknown names
/// fall back to the default filter state rather than hiding markers silently.
MapFilters mapFiltersFromSaved(SavedMapState saved) {
  final byName = <String, MapMarkerKind>{
    for (final kind in kMapContactKinds) kind.name: kind,
  };
  final kinds = <MapMarkerKind>{};
  for (final name in saved.visibleKinds) {
    final kind = byName[name];
    if (kind == null) return const MapFilters();
    kinds.add(kind);
  }
  if (kinds.isEmpty) return const MapFilters();
  // The unknown-type fallback is always visible and is not a filter chip.
  kinds.add(MapMarkerKind.unknown);
  return MapFilters(
    visibleKinds: kinds,
    maxAgeHours: saved.maxAgeHours,
    keyPrefixEnabled: saved.keyPrefixEnabled,
    keyPrefix: saved.keyPrefix,
  );
}
