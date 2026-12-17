/// Versioned JSON persisted under the `meta` table's `mapState` key.
///
/// Camera state and contact filters are stored together so a restore is
/// atomic; unknown versions and out-of-range values decode to null and the map
/// falls back to its normal defaults.
class SavedMapState {
  const SavedMapState({
    required this.lat,
    required this.lon,
    required this.zoom,
    required this.visibleKinds,
    required this.maxAgeHours,
    this.keyPrefixEnabled = false,
    this.keyPrefix = '',
  });

  static const int version = 2;

  final double lat;
  final double lon;
  final double zoom;
  final Set<String> visibleKinds;
  final int maxAgeHours;
  final bool keyPrefixEnabled;
  final String keyPrefix;

  Map<String, Object?> toJson() => <String, Object?>{
    'version': version,
    'center': <String, double>{'lat': lat, 'lon': lon},
    'zoom': zoom,
    'filters': <String, Object?>{
      'visibleKinds': visibleKinds.toList()..sort(),
      'maxAgeHours': maxAgeHours,
      'keyPrefixEnabled': keyPrefixEnabled,
      'keyPrefix': keyPrefix,
    },
  };

  static SavedMapState? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final storedVersion = raw['version'];
    if (storedVersion != 1 && storedVersion != version) return null;
    final center = raw['center'];
    final filters = raw['filters'];
    if (center is! Map || filters is! Map) return null;
    final lat = center['lat'];
    final lon = center['lon'];
    final zoom = raw['zoom'];
    final visibleKinds = filters['visibleKinds'];
    final maxAgeHours = filters['maxAgeHours'];
    final keyPrefixEnabled = storedVersion == 1
        ? false
        : filters['keyPrefixEnabled'];
    final keyPrefix = storedVersion == 1 ? '' : filters['keyPrefix'];
    if (lat is! num ||
        lon is! num ||
        zoom is! num ||
        !lat.isFinite ||
        !lon.isFinite ||
        !zoom.isFinite ||
        lat < -90 ||
        lat > 90 ||
        lon < -180 ||
        lon > 180 ||
        zoom < 2 ||
        zoom > 19 ||
        visibleKinds is! List ||
        visibleKinds.isEmpty ||
        visibleKinds.any((Object? kind) => kind is! String) ||
        maxAgeHours is! int ||
        maxAgeHours < 0 ||
        maxAgeHours > 4380 ||
        keyPrefixEnabled is! bool ||
        keyPrefix is! String ||
        keyPrefix.length > 64) {
      return null;
    }
    return SavedMapState(
      lat: lat.toDouble(),
      lon: lon.toDouble(),
      zoom: zoom.toDouble(),
      visibleKinds: visibleKinds.cast<String>().toSet(),
      maxAgeHours: maxAgeHours,
      keyPrefixEnabled: keyPrefixEnabled,
      keyPrefix: keyPrefix,
    );
  }
}
