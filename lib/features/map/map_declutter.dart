// Zoom bucketing, grid clustering, overlap-prefix detection and label
// visibility are adapted from zjs81/meshcore-open
// `lib/screens/map_screen.dart` at
// 89c1fb85791b48a80095213ea971cc8ff0299944.
// Copyright (c) 2025 zjs81. MIT License; see third_party/meshcore-open/LICENSE.
//
// The spatial overlap stack and its chooser are a Meshbase addition, not part
// of the pinned reference. The reference only highlights colliding repeater /
// room hop-key prefixes; it never merges or hides markers spatially.

import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

import '../../app/theme/meshbase_theme.dart';
import '../../core/strings.dart';
import 'map_markers.dart';

/// Below this bucketed zoom nearby contacts collapse into clusters, matching
/// the reference's `_clusterOffZoom`.
const double kMapClusterOffZoom = 12.5;

/// At or above this raw camera zoom individual node labels appear, matching
/// the reference's `_labelZoomThreshold`.
const double kMapLabelZoomThreshold = 14.0;

/// Screen-space size of a clustering cell in the reference grid.
const double kMapClusterCellPixels = 64;

/// Hitbox side of an individual map marker (including self) in `MapPage`.
const double kMapMarkerHitboxPx = 40;

/// Declutter overlap size of a low-zoom cluster marker in `MapPage`: self
/// merges with a cluster when their centers are closer than its 20px
/// half-hitbox plus this side's half. Geometry only; the painted/tappable
/// cluster target is [kMapClusterTargetSize].
const double kMapClusterHitboxPx = 46;

/// Painted circle side of a low-zoom cluster marker in `MapPage`.
const double kMapClusterCirclePx = 44;

/// Tappable target side of a low-zoom cluster marker in `MapPage`. Follows
/// the app's 48dp minimum touch target token, independent of the 46px
/// declutter overlap geometry above.
const double kMapClusterTargetSize = MeshbaseTarget.minSize;

/// Hitbox side of a spatial overlap stack marker in `MapPage`.
const double kMapStackHitboxPx = 48;

/// Maximum center distance in screen pixels for two individual markers to be
/// grouped into a spatial overlap stack: two 40px hitboxes intersect while
/// their centers are closer than the side length.
const double kMapOverlapDistancePx = kMapMarkerHitboxPx;

/// Web Mercator's maximum representable latitude (±85.05112878°).
const double kMapWebMercatorMaxLatitude = 85.0511287798066;

/// Rounds a raw camera zoom to the reference's half-step rebuild bucket.
///
/// The reference tracks `(zoom * 2).roundToDouble() / 2` so detail levels only
/// change at half zoom steps instead of rebuilding every camera frame.
double mapZoomBucket(double zoom) => (zoom * 2).roundToDouble() / 2;

/// Whether normal node labels are visible at [zoom].
///
/// The reference checks the raw camera zoom against 14.0; the label toggle is
/// deliberately independent of the half-step clustering bucket.
bool mapLabelsVisibleAtZoom(double zoom) => zoom >= kMapLabelZoomThreshold;

/// Width of a latitude/longitude grid cell in degrees at [zoom].
///
/// This follows the reference's documented non-Mercator approximation:
/// `360 / (256 * 2^zoom) * cellPixels`. Cells are square in degree space, not
/// projected screen space, so their on-screen width shrinks towards the poles.
double mapGridCellDegrees(
  double zoom, {
  double cellPixels = kMapClusterCellPixels,
}) => 360.0 / (256.0 * math.pow(2.0, zoom)) * cellPixels;

/// The grid cell identifier for [point] at [cellDegrees].
///
/// Latitude and longitude are floored independently and joined with `:`;
/// preserving insertion order while iterating cells keeps result ordering
/// deterministic.
String mapGridCellKey(LatLng point, double cellDegrees) =>
    '${(point.latitude / cellDegrees).floor()}:'
    '${(point.longitude / cellDegrees).floor()}';

/// A point in Web Mercator world-pixel space at a zoom level.
class MapScreenPoint {
  const MapScreenPoint(this.x, this.y);

  final double x;
  final double y;

  @override
  bool operator ==(Object other) =>
      other is MapScreenPoint && other.x == x && other.y == y;

  @override
  int get hashCode => Object.hash(x, y);

  @override
  String toString() => 'MapScreenPoint($x, $y)';
}

/// Projects [point] to Web Mercator pixel coordinates at [zoom].
///
/// Uses the same `256 * 2^zoom` world scale as flutter_map's default
/// EPSG:3857 CRS. Latitude is clamped to the Web Mercator limit.
MapScreenPoint mapProjectPointAtZoom(LatLng point, double zoom) {
  final worldSize = 256.0 * math.pow(2.0, zoom);
  final latitude = point.latitude
      .clamp(-kMapWebMercatorMaxLatitude, kMapWebMercatorMaxLatitude)
      .toDouble();
  final radians = latitude * math.pi / 180.0;
  final mercatorY = math.log(math.tan(math.pi / 4.0 + radians / 2.0));
  return MapScreenPoint(
    (point.longitude + 180.0) / 360.0 * worldSize,
    (1.0 - mercatorY / math.pi) / 2.0 * worldSize,
  );
}

/// Shortest Web Mercator screen distance in pixels between [a] and [b] at
/// [zoom].
///
/// The longitude delta wraps across the antimeridian, and latitude is projected
/// (not linear), so high-latitude distances match the rendered map.
double mapScreenDistancePx(LatLng a, LatLng b, double zoom) {
  final worldSize = 256.0 * math.pow(2.0, zoom);
  final pa = mapProjectPointAtZoom(a, zoom);
  final pb = mapProjectPointAtZoom(b, zoom);
  var dx = (pa.x - pb.x).abs();
  if (dx > worldSize / 2) dx = worldSize - dx;
  final dy = (pa.y - pb.y).abs();
  return math.sqrt(dx * dx + dy * dy);
}

/// Byte width of the hop-hash prefix used for overlap highlighting.
///
/// [pathHashMode] is the radio's `pathHashMode`; `0`, `1` and `2` mean one,
/// two and three bytes respectively. Missing device info defaults to one byte
/// and out-of-range values clamp to 1..3 like the reference's clamp.
int mapPathHashByteWidth(int? pathHashMode) =>
    pathHashMode == null ? 1 : (pathHashMode + 1).clamp(1, 3).toInt();

/// The lowercase hex key prefix [marker] contributes to overlap detection,
/// or null when the marker is not an eligible repeater/room with enough key.
///
/// Only repeaters and room servers participate, as in the reference's
/// overlap-prefix check. The prefix is the first `byteWidth * 2` lowercase
/// hex characters of the public key.
String? mapOverlapPrefixFor(MapMarker marker, int byteWidth) {
  if (marker.kind != MapMarkerKind.repeater &&
      marker.kind != MapMarkerKind.roomServer) {
    return null;
  }
  final key = marker.publicKeyHex.trim().toLowerCase();
  final chars = byteWidth * 2;
  if (key.length < chars) return null;
  return key.substring(0, chars);
}

/// Prefixes that collide between at least two visible repeater/room markers.
class MapOverlapPrefixes {
  const MapOverlapPrefixes({
    required this.byteWidth,
    required this.collidingPrefixes,
  });

  /// The hop-hash byte width used to compute the prefixes.
  final int byteWidth;

  /// Lowercase hex prefixes shared by two or more eligible visible markers.
  final Set<String> collidingPrefixes;

  bool get isEmpty => collidingPrefixes.isEmpty;

  /// Whether [prefix] is a colliding prefix.
  bool contains(String? prefix) =>
      prefix != null && collidingPrefixes.contains(prefix);

  @override
  bool operator ==(Object other) =>
      other is MapOverlapPrefixes &&
      other.byteWidth == byteWidth &&
      _setEquals(other.collidingPrefixes, collidingPrefixes);

  @override
  int get hashCode =>
      Object.hash(byteWidth, Object.hashAllUnordered(collidingPrefixes));
}

/// Finds prefix collisions among the already-filtered visible markers.
///
/// All visible underlying repeater/room markers are considered, including one
/// that is currently selected. Clusters and stacks do not change the input:
/// collisions are about public-key prefixes, not screen position.
MapOverlapPrefixes findMapOverlapPrefixes(
  Iterable<MapMarker> visibleMarkers, {
  required int byteWidth,
}) {
  final counts = <String, int>{};
  for (final marker in visibleMarkers) {
    final prefix = mapOverlapPrefixFor(marker, byteWidth);
    if (prefix == null) continue;
    counts.update(prefix, (int count) => count + 1, ifAbsent: () => 1);
  }
  return MapOverlapPrefixes(
    byteWidth: byteWidth,
    collidingPrefixes: Set.unmodifiable(<String>{
      for (final entry in counts.entries)
        if (entry.value > 1) entry.key,
    }),
  );
}

/// Display text for a contact label, adding the lowercase key prefix before
/// the name when the marker participates in a prefix collision.
String mapMarkerLabelText(MapMarker marker, {String? overlapPrefix}) {
  final label = marker.label;
  if (label.isEmpty) return '';
  if (overlapPrefix == null) return label;
  return '$overlapPrefix:$label';
}

/// One marker produced by [declutterMapMarkers].
sealed class MapDeclutterItem {
  const MapDeclutterItem();

  /// Where this item is drawn, in reported coordinates.
  LatLng get point;

  /// The underlying visible markers represented by this item, in input order.
  List<MapMarker> get members;
}

/// A single underlying marker drawn at its reported position.
final class MapSingleMarker extends MapDeclutterItem {
  const MapSingleMarker({required this.marker, this.isSelected = false});

  final MapMarker marker;

  /// Whether this is the currently selected visible contact (or selected
  /// self marker).
  final bool isSelected;

  @override
  LatLng get point => marker.point;

  @override
  List<MapMarker> get members => <MapMarker>[marker];

  @override
  bool operator ==(Object other) =>
      other is MapSingleMarker &&
      other.marker == marker &&
      other.isSelected == isSelected;

  @override
  int get hashCode => Object.hash(marker, isSelected);
}

/// A low-zoom cluster of two or more contacts in one 64px-based grid cell.
final class MapCluster extends MapDeclutterItem {
  const MapCluster({
    required this.cellKey,
    required this.members,
    required this.center,
    this.hasOverlapCollision = false,
  });

  final String cellKey;

  @override
  final List<MapMarker> members;

  /// Arithmetic mean of the member latitudes and longitudes.
  final LatLng center;

  /// Whether any member has a colliding repeater/room key prefix.
  final bool hasOverlapCollision;

  int get count => members.length;

  @override
  LatLng get point => center;

  @override
  bool operator ==(Object other) =>
      other is MapCluster &&
      other.cellKey == cellKey &&
      _listEquals(other.members, members) &&
      other.center == center &&
      other.hasOverlapCollision == hasOverlapCollision;

  @override
  int get hashCode => Object.hash(
    cellKey,
    Object.hashAll(members),
    center.latitude,
    center.longitude,
    hasOverlapCollision,
  );
}

/// Meshbase's spatial overlap chooser stack.
///
/// At high zoom it holds markers whose reported positions are within
/// [kMapOverlapDistancePx] of the group's deterministic anchor in Web Mercator
/// screen space. At low zoom a self marker that overlaps a rendered cluster or
/// singleton merges that item and self into a stack. This is a Meshbase
/// addition beyond the pinned reference.
final class MapOverlapStack extends MapDeclutterItem {
  const MapOverlapStack({
    required this.key,
    required this.members,
    required this.center,
    this.isSelected = false,
    this.hasOverlapCollision = false,
    this.containsSelf = false,
  });

  /// Stable group identity: the high-zoom anchor marker id, or the self marker
  /// id for a low-zoom self-overlap merge.
  final String key;

  @override
  final List<MapMarker> members;

  /// Arithmetic mean of the member latitudes and longitudes.
  final LatLng center;

  /// Whether any member is the currently selected visible marker.
  final bool isSelected;

  /// Whether any member has a colliding repeater/room key prefix.
  final bool hasOverlapCollision;

  /// Whether the self marker is one of the members.
  final bool containsSelf;

  int get count => members.length;

  @override
  LatLng get point => center;

  @override
  bool operator ==(Object other) =>
      other is MapOverlapStack &&
      other.key == key &&
      _listEquals(other.members, members) &&
      other.center == center &&
      other.isSelected == isSelected &&
      other.hasOverlapCollision == hasOverlapCollision &&
      other.containsSelf == containsSelf;

  @override
  int get hashCode => Object.hash(
    key,
    Object.hashAll(members),
    center.latitude,
    center.longitude,
    isSelected,
    hasOverlapCollision,
    containsSelf,
  );
}

/// One label emitted by [declutterMapMarkers].
class MapMarkerLabel {
  const MapMarkerLabel({
    required this.marker,
    required this.text,
    this.isSelected = false,
    this.isOverlap = false,
  });

  final MapMarker marker;

  /// Single-line text; overlapping repeater/room labels are `hexprefix:name`
  /// and the self label is `You`.
  final String text;

  final bool isSelected;

  /// Whether this marker's repeater/room prefix collided with another visible
  /// repeater/room marker.
  final bool isOverlap;

  @override
  bool operator ==(Object other) =>
      other is MapMarkerLabel &&
      other.marker == marker &&
      other.text == text &&
      other.isSelected == isSelected &&
      other.isOverlap == isOverlap;

  @override
  int get hashCode => Object.hash(marker, text, isSelected, isOverlap);
}

/// The complete decluttered rendering plan for one frame.
class MapDeclutterResult {
  const MapDeclutterResult({
    required this.items,
    required this.labels,
    required this.overlapPrefixes,
    required this.overlapPrefixByMarkerId,
  });

  /// Markers in draw order. Low zoom: contact clusters/singles, self-overlap
  /// stacks, normal self singles, then an unmerged selected contact last. High
  /// zoom: proximity groups, then a selected stack or selected singleton last.
  final List<MapDeclutterItem> items;

  /// Labels for individually drawn markers only; clusters and stacks emit no
  /// labels. Order follows [items].
  final List<MapMarkerLabel> labels;

  /// All colliding prefixes among the visible underlying markers.
  final MapOverlapPrefixes overlapPrefixes;

  /// The colliding prefix for each highlighted marker id.
  final Map<String, String> overlapPrefixByMarkerId;

  Iterable<MapSingleMarker> get singles => items.whereType<MapSingleMarker>();

  Iterable<MapCluster> get clusters => items.whereType<MapCluster>();

  Iterable<MapOverlapStack> get stacks => items.whereType<MapOverlapStack>();

  /// The highlighted lowercase hex prefix for [marker], when it collides.
  String? overlapPrefixFor(MapMarker marker) =>
      overlapPrefixByMarkerId[marker.id];

  @override
  bool operator ==(Object other) =>
      other is MapDeclutterResult &&
      _listEquals(other.items, items) &&
      _listEquals(other.labels, labels) &&
      other.overlapPrefixes == overlapPrefixes &&
      _mapEquals(other.overlapPrefixByMarkerId, overlapPrefixByMarkerId);

  @override
  int get hashCode => Object.hash(
    Object.hashAll(items),
    Object.hashAll(labels),
    overlapPrefixes,
    Object.hashAllUnordered(
      overlapPrefixByMarkerId.entries.map(
        (MapEntry<String, String> entry) => Object.hash(entry.key, entry.value),
      ),
    ),
  );
}

/// Declutters already-filtered visible markers for [bucketZoom].
///
/// Below [kMapClusterOffZoom] (the reference's cluster-off threshold), non-self
/// contacts other than [selectedMarkerId] are grouped in the reference's
/// 64px-based latitude/longitude grid cells: a single member renders
/// individually and two or more become a [MapCluster] at the arithmetic mean of
/// their coordinates. A visible selected contact is excluded from that
/// reference grouping and appended individually last so it is drawn on top.
///
/// The self marker never joins a low-zoom contact cluster. Meshbase resolves
/// self occlusion truthfully instead: if the self marker's hitbox overlaps a
/// rendered cluster or singleton in Web Mercator screen space, the self marker
/// and that item's members merge into a [MapOverlapStack] chooser (decked with
/// the self icon). A self marker that overlaps nothing stays an ordinary
/// individual marker.
///
/// At or above [kMapClusterOffZoom] all visible markers, including self and
/// the selected marker, are grouped by true Web Mercator screen-space
/// proximity: scanning input order greedily, each unassigned anchor collects
/// later unassigned markers within [kMapOverlapDistancePx]. Groups of two or
/// more become a [MapOverlapStack] keyed by the anchor's marker id, with
/// members in input order, a centroid at their arithmetic mean, and
/// `containsSelf` when self is present. A selected member stays in its stack
/// and marks the stack selected; an individually drawn selected marker is
/// appended last. A lone marker renders as a [MapSingleMarker].
///
/// When [showLabels] is true (raw camera zoom at or above 14), individually
/// rendered contacts and the self marker (`You`) get labels. An individually
/// drawn selected visible contact always gets a label, even when [showLabels]
/// is false. Clusters and stacks never emit labels; a selected marker inside a
/// stack is reached through the chooser and card instead.
///
/// [pathHashByteWidth] selects the hop-hash prefix width for the
/// repeater/room prefix-collision highlight. The collision set is computed
/// from all visible underlying markers before grouping. Colliding members
/// propagate the warning to their cluster or stack ([MapCluster.hasOverlapCollision]
/// / [MapOverlapStack.hasOverlapCollision]); individually drawn colliding
/// contacts keep their prefixed labels.
MapDeclutterResult declutterMapMarkers(
  Iterable<MapMarker> visibleMarkers, {
  required double bucketZoom,
  required bool showLabels,
  required int pathHashByteWidth,
  String? selectedMarkerId,
}) {
  final input = List<MapMarker>.of(visibleMarkers);
  final overlaps = findMapOverlapPrefixes(input, byteWidth: pathHashByteWidth);
  final highlightedPrefixes = <String, String>{};
  for (final marker in input) {
    final prefix = mapOverlapPrefixFor(marker, pathHashByteWidth);
    if (prefix != null && overlaps.contains(prefix)) {
      highlightedPrefixes[marker.id] = prefix;
    }
  }

  bool isSelected(String id) => selectedMarkerId == id;
  bool collides(MapMarker marker) => highlightedPrefixes.containsKey(marker.id);
  final items = <MapDeclutterItem>[];

  if (bucketZoom < kMapClusterOffZoom) {
    // Reference low-zoom clustering: contacts only, selected contact excluded.
    final gridMarkers = <MapMarker>[];
    final selfMarkers = <MapMarker>[];
    MapMarker? selectedContact;
    for (final marker in input) {
      if (marker.isSelf) {
        selfMarkers.add(marker);
      } else if (isSelected(marker.id) && selectedContact == null) {
        selectedContact = marker;
      } else {
        gridMarkers.add(marker);
      }
    }
    final cellDegrees = mapGridCellDegrees(
      bucketZoom,
      cellPixels: kMapClusterCellPixels,
    );
    final cells = <String, List<MapMarker>>{};
    for (final marker in gridMarkers) {
      final key = mapGridCellKey(marker.point, cellDegrees);
      (cells[key] ??= <MapMarker>[]).add(marker);
    }

    final contactItems = <MapDeclutterItem>[];
    for (final entry in cells.entries) {
      final members = entry.value;
      if (members.length == 1) {
        contactItems.add(MapSingleMarker(marker: members.single));
        continue;
      }
      contactItems.add(
        MapCluster(
          cellKey: entry.key,
          members: List<MapMarker>.unmodifiable(members),
          center: _centroid(members),
          hasOverlapCollision: members.any(collides),
        ),
      );
    }

    final selectedItem = selectedContact == null
        ? null
        : MapSingleMarker(marker: selectedContact, isSelected: true);
    final pending = <MapDeclutterItem>[...contactItems, ?selectedItem];
    final selfSingles = <MapSingleMarker>[];
    final selfStacks = <MapOverlapStack>[];
    for (final self in selfMarkers) {
      const selfRadius = kMapMarkerHitboxPx / 2;
      final overlapped = <MapDeclutterItem>[
        for (final item in pending)
          if (mapScreenDistancePx(self.point, item.point, bucketZoom) <
              selfRadius + _mapItemHitRadius(item))
            item,
      ];
      if (overlapped.isEmpty) {
        selfSingles.add(
          MapSingleMarker(marker: self, isSelected: isSelected(self.id)),
        );
        continue;
      }
      pending.removeWhere(overlapped.contains);
      final members = <MapMarker>[
        self,
        for (final item in overlapped) ...item.members,
      ];
      selfStacks.add(
        MapOverlapStack(
          key: self.id,
          members: List<MapMarker>.unmodifiable(members),
          center: _centroid(members),
          isSelected: members.any((MapMarker marker) => isSelected(marker.id)),
          hasOverlapCollision: members.any(collides),
          containsSelf: true,
        ),
      );
    }

    // Unmerged contacts keep reference order; self-derived stacks and normal
    // self singles follow unselected contacts; an unmerged selected contact is
    // appended last so it stays drawn on top.
    MapDeclutterItem? unmergedSelected;
    for (final item in pending) {
      if (identical(item, selectedItem)) {
        unmergedSelected = item;
      } else {
        items.add(item);
      }
    }
    items.addAll(selfStacks);
    items.addAll(selfSingles);
    if (unmergedSelected != null) items.add(unmergedSelected);
  } else {
    // Meshbase high-zoom truth: group all visible markers (self and selected
    // included) by real Web Mercator screen-space proximity, not a degree grid.
    final groups = <List<MapMarker>>[];
    final assigned = List<bool>.filled(input.length, false);
    for (var i = 0; i < input.length; i++) {
      if (assigned[i]) continue;
      final anchor = input[i];
      assigned[i] = true;
      final members = <MapMarker>[anchor];
      for (var j = i + 1; j < input.length; j++) {
        if (assigned[j]) continue;
        if (mapScreenDistancePx(anchor.point, input[j].point, bucketZoom) <
            kMapOverlapDistancePx) {
          assigned[j] = true;
          members.add(input[j]);
        }
      }
      groups.add(members);
    }

    final selectedItems = <MapDeclutterItem>[];
    for (final group in groups) {
      if (group.length == 1) {
        final marker = group.single;
        final item = MapSingleMarker(
          marker: marker,
          isSelected: isSelected(marker.id),
        );
        if (item.isSelected) {
          selectedItems.add(item);
        } else {
          items.add(item);
        }
        continue;
      }
      final stack = MapOverlapStack(
        key: group.first.id,
        members: List<MapMarker>.unmodifiable(group),
        center: _centroid(group),
        isSelected: group.any((MapMarker marker) => isSelected(marker.id)),
        hasOverlapCollision: group.any(collides),
        containsSelf: group.any((MapMarker marker) => marker.isSelf),
      );
      if (stack.isSelected) {
        selectedItems.add(stack);
      } else {
        items.add(stack);
      }
    }
    items.addAll(selectedItems);
  }

  final labels = <MapMarkerLabel>[];
  for (final item in items) {
    if (item is! MapSingleMarker) continue;
    final marker = item.marker;
    if (marker.isSelf) {
      if (showLabels) {
        labels.add(
          MapMarkerLabel(
            marker: marker,
            text: Strings.mapSelfLabel,
            isSelected: item.isSelected,
          ),
        );
      }
      continue;
    }
    if (!showLabels && !item.isSelected) continue;
    final overlapPrefix = highlightedPrefixes[marker.id];
    final text = mapMarkerLabelText(marker, overlapPrefix: overlapPrefix);
    if (text.isEmpty) continue;
    labels.add(
      MapMarkerLabel(
        marker: marker,
        text: text,
        isSelected: item.isSelected,
        isOverlap: overlapPrefix != null,
      ),
    );
  }

  return MapDeclutterResult(
    items: List<MapDeclutterItem>.unmodifiable(items),
    labels: List<MapMarkerLabel>.unmodifiable(labels),
    overlapPrefixes: overlaps,
    overlapPrefixByMarkerId: Map<String, String>.unmodifiable(
      highlightedPrefixes,
    ),
  );
}

LatLng _centroid(List<MapMarker> members) {
  var latitude = 0.0;
  var longitude = 0.0;
  final referenceLongitude = members.first.point.longitude;
  for (final marker in members) {
    latitude += marker.point.latitude;
    // Unwrap each longitude relative to the first member so a group straddling
    // ±180 averages near the date line, not near the prime meridian.
    longitude +=
        referenceLongitude +
        _shortestLongitudeDelta(referenceLongitude, marker.point.longitude);
  }
  return LatLng(
    latitude / members.length,
    _normalizeLongitude(longitude / members.length),
  );
}

/// Signed shortest longitude delta from [from] to [to] in (-180, 180].
double _shortestLongitudeDelta(double from, double to) {
  var delta = (to - from) % 360.0;
  if (delta > 180.0) delta -= 360.0;
  return delta;
}

/// Normalizes [longitude] to [-180, 180).
double _normalizeLongitude(double longitude) =>
    (longitude + 180.0) % 360.0 - 180.0;

double _mapItemHitRadius(MapDeclutterItem item) => switch (item) {
  MapCluster() => kMapClusterHitboxPx / 2,
  MapOverlapStack() => kMapStackHitboxPx / 2,
  MapSingleMarker() => kMapMarkerHitboxPx / 2,
};

bool _listEquals<T>(List<T> a, List<T> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

bool _setEquals<T>(Set<T> a, Set<T> b) =>
    a.length == b.length && a.containsAll(b);

bool _mapEquals<K, V>(Map<K, V> a, Map<K, V> b) {
  if (a.length != b.length) return false;
  for (final entry in a.entries) {
    if (!b.containsKey(entry.key) || b[entry.key] != entry.value) return false;
  }
  return true;
}
