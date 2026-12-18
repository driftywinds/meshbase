import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:meshbase/features/map/map_declutter.dart';
import 'package:meshbase/features/map/map_markers.dart';

MapMarker _marker(
  String id,
  double latitude,
  double longitude, {
  MapMarkerKind kind = MapMarkerKind.chat,
  String? label,
  String publicKeyHex = '',
}) => MapMarker(
  id: id,
  kind: kind,
  label: label ?? id,
  kindLabel: mapMarkerKindLabel(kind),
  point: LatLng(latitude, longitude),
  publicKeyHex: publicKeyHex,
);

String _describe(MapDeclutterItem item) => switch (item) {
  MapSingleMarker(:final marker, :final isSelected) =>
    'single:${marker.id}${isSelected ? ':selected' : ''}',
  MapCluster(:final count) => 'cluster:$count',
  MapOverlapStack(:final count) => 'stack:$count',
};

void main() {
  test(
    'zoom buckets, grid degrees and label threshold match the reference',
    () {
      expect(kMapClusterOffZoom, 12.5);
      expect(kMapLabelZoomThreshold, 14.0);

      // Half-step buckets, including the thresholds that matter for detail.
      expect(mapZoomBucket(12.24), 12.0);
      expect(mapZoomBucket(12.25), 12.5);
      expect(mapZoomBucket(12.49), 12.5);
      expect(mapZoomBucket(12.5), 12.5);
      expect(mapZoomBucket(13.74), 13.5);
      expect(mapZoomBucket(13.75), 14.0);
      expect(mapZoomBucket(13.99), 14.0);

      // Labels use the raw camera zoom, not the bucketed clustering zoom.
      expect(mapLabelsVisibleAtZoom(13.99), isFalse);
      expect(mapLabelsVisibleAtZoom(14.0), isTrue);

      expect(
        mapGridCellDegrees(10),
        closeTo(360.0 / (256.0 * math.pow(2.0, 10)) * 64.0, 1e-12),
      );
      expect(mapGridCellKey(const LatLng(1, 2), 0.5), '2:4');
      expect(mapGridCellKey(const LatLng(-0.1, -0.6), 0.5), '-1:-2');
    },
  );

  test('path-hash byte width clamps to 1..3 and defaults to one byte', () {
    expect(mapPathHashByteWidth(null), 1);
    expect(mapPathHashByteWidth(-2), 1);
    expect(mapPathHashByteWidth(0), 1);
    expect(mapPathHashByteWidth(1), 2);
    expect(mapPathHashByteWidth(2), 3);
    expect(mapPathHashByteWidth(7), 3);

    final repeater = _marker(
      'r',
      1,
      2,
      kind: MapMarkerKind.repeater,
      publicKeyHex: 'AB12CDEF',
    );
    expect(mapOverlapPrefixFor(repeater, 1), 'ab');
    expect(mapOverlapPrefixFor(repeater, 2), 'ab12');
    expect(mapOverlapPrefixFor(repeater, 3), 'ab12cd');
    expect(
      mapOverlapPrefixFor(_marker('c', 1, 2, publicKeyHex: 'ab12'), 1),
      isNull,
    );
    expect(
      mapOverlapPrefixFor(
        _marker('s', 1, 2, kind: MapMarkerKind.sensor, publicKeyHex: 'ab12'),
        1,
      ),
      isNull,
    );
    expect(
      mapOverlapPrefixFor(
        _marker('u', 1, 2, kind: MapMarkerKind.unknown, publicKeyHex: 'ab12'),
        1,
      ),
      isNull,
    );
    expect(
      mapOverlapPrefixFor(
        _marker('self', 1, 2, kind: MapMarkerKind.self, publicKeyHex: 'ab12'),
        1,
      ),
      isNull,
    );

    final shortKey = _marker(
      'short',
      1,
      2,
      kind: MapMarkerKind.roomServer,
      publicKeyHex: 'aa',
    );
    expect(mapOverlapPrefixFor(shortKey, 1), 'aa');
    expect(mapOverlapPrefixFor(shortKey, 2), isNull);
  });

  test('overlap prefixes collide for widths 1-3 bytes and eligible types only', () {
    final repeaterA = _marker(
      'r1',
      1,
      2,
      kind: MapMarkerKind.repeater,
      publicKeyHex: 'aa11bb22cc33dd44',
    );
    final roomA = _marker(
      'room1',
      1,
      2,
      kind: MapMarkerKind.roomServer,
      publicKeyHex: 'AA11BB9988776655',
    );
    final roomB = _marker(
      'room2',
      1,
      2,
      kind: MapMarkerKind.roomServer,
      publicKeyHex: 'aa11cc0011223344',
    );
    final chatCopy = _marker('chat', 1, 2, publicKeyHex: 'aa11bb22cc33dd44');
    final shortRepeater = _marker(
      'short',
      1,
      2,
      kind: MapMarkerKind.repeater,
      publicKeyHex: 'aa',
    );
    final markers = <MapMarker>[
      repeaterA,
      roomA,
      roomB,
      chatCopy,
      shortRepeater,
    ];

    final oneByte = findMapOverlapPrefixes(markers, byteWidth: 1);
    expect(oneByte.byteWidth, 1);
    expect(oneByte.collidingPrefixes, <String>{'aa'});
    expect(oneByte.contains('aa'), isTrue);
    expect(oneByte.contains('ab'), isFalse);

    final twoBytes = findMapOverlapPrefixes(markers, byteWidth: 2);
    expect(twoBytes.collidingPrefixes, <String>{'aa11'});

    // At 3 bytes only r1 and roomA share the first six hex characters; the
    // short key is excluded because it does not have enough bytes.
    final threeBytes = findMapOverlapPrefixes(markers, byteWidth: 3);
    expect(threeBytes.collidingPrefixes, <String>{'aa11bb'});

    // Chat/sensor/unknown markers never participate, even with identical keys.
    final ineligible = <MapMarker>[
      _marker('chat', 1, 2, publicKeyHex: 'aabbccdd'),
      _marker(
        'sensor',
        1,
        2,
        kind: MapMarkerKind.sensor,
        publicKeyHex: 'aabbccdd',
      ),
      _marker(
        'unknown',
        1,
        2,
        kind: MapMarkerKind.unknown,
        publicKeyHex: 'aabbccdd',
      ),
    ];
    expect(findMapOverlapPrefixes(ineligible, byteWidth: 1).isEmpty, isTrue);
    expect(oneByte, findMapOverlapPrefixes(markers, byteWidth: 1));
  });

  test('low zoom clusters contacts in 64px cells with centroid and order', () {
    final a = _marker('a', 0.1, 0.1);
    final b = _marker('b', 0.2, 0.2);
    final c = _marker('c', 3.0, 3.0);
    final d = _marker('d', 0.1, 5.0);
    final e = _marker('e', 0.2, 5.1);

    // Bucket 6 has a 64px cell of 360 / (256 * 2^6) * 64 = 1.40625 degrees.
    final result = declutterMapMarkers(
      <MapMarker>[a, c, b, d, e],
      bucketZoom: 6,
      showLabels: false,
      pathHashByteWidth: 1,
    );

    expect(result.items, hasLength(3));
    final first = result.items[0] as MapCluster;
    expect(first.cellKey, '0:0');
    expect(first.members, <MapMarker>[a, b]);
    expect(first.count, 2);
    expect(first.center.latitude, closeTo(0.15, 1e-12));
    expect(first.center.longitude, closeTo(0.15, 1e-12));

    expect((result.items[1] as MapSingleMarker).marker, same(c));

    final third = result.items[2] as MapCluster;
    expect(third.cellKey, '0:3');
    expect(third.members, <MapMarker>[d, e]);
    expect(third.center.latitude, closeTo(0.15, 1e-12));
    expect(third.center.longitude, closeTo(5.05, 1e-12));
    expect(result.clusters, hasLength(2));
    expect(result.singles, hasLength(1));
    expect(result.stacks, isEmpty);
    expect(result.labels, isEmpty);

    // Results support structural equality for tests and rebuild comparisons.
    expect(
      result,
      declutterMapMarkers(
        <MapMarker>[a, c, b, d, e],
        bucketZoom: 6,
        showLabels: false,
        pathHashByteWidth: 1,
      ),
    );
  });

  test('cluster threshold is strictly below bucket zoom 12.5', () {
    // These two points share a 64px cell at bucket 12.49 but are >40px apart
    // in true Web Mercator screen space at bucket 12.5.
    final a = _marker('a', 1.0, 2.02);
    final b = _marker('b', 1.0, 2.03);

    final below = declutterMapMarkers(
      <MapMarker>[a, b],
      bucketZoom: 12.49,
      showLabels: false,
      pathHashByteWidth: 1,
    );
    expect(below.clusters, hasLength(1));
    expect(below.clusters.single.count, 2);
    expect(below.singles, isEmpty);

    final atBoundary = declutterMapMarkers(
      <MapMarker>[a, b],
      bucketZoom: 12.5,
      showLabels: false,
      pathHashByteWidth: 1,
    );
    expect(atBoundary.clusters, isEmpty);
    expect(atBoundary.stacks, isEmpty);
    expect(atBoundary.singles, hasLength(2));
    expect(
      atBoundary.singles.map((MapSingleMarker item) => item.marker.id),
      <String>['a', 'b'],
    );
  });

  test(
    'self stays individual after contacts; selected is excluded and last',
    () {
      final self = _marker(
        'self',
        10.0,
        10.0,
        kind: MapMarkerKind.self,
        label: 'Radio',
      );
      final a = _marker('a', 0.1, 0.1, label: 'A');
      final selected = _marker('s', 0.15, 0.15, label: 'Selected');
      final b = _marker('b', 0.2, 0.2, label: 'B');
      final c = _marker('c', 3.0, 3.0, label: 'C');

      final result = declutterMapMarkers(
        <MapMarker>[self, a, selected, b, c],
        bucketZoom: 6,
        showLabels: false,
        pathHashByteWidth: 1,
        selectedMarkerId: 's',
      );

      expect(result.items.map(_describe).toList(), <String>[
        'cluster:2',
        'single:c',
        'single:self',
        'single:s:selected',
      ]);
      final cluster = result.items.first as MapCluster;
      expect(cluster.members, <MapMarker>[a, b]);
      expect(cluster.members, isNot(contains(selected)));
      expect(cluster.members, isNot(contains(self)));
      expect((result.items.last as MapSingleMarker).isSelected, isTrue);

      // A self marker that overlaps no rendered contact stays individual after
      // the contacts (and is never part of the contact-only cluster count).
      final onlySelfAndContact = declutterMapMarkers(
        <MapMarker>[self, a],
        bucketZoom: 6,
        showLabels: false,
        pathHashByteWidth: 1,
      );
      expect(onlySelfAndContact.items, hasLength(2));
      expect(
        onlySelfAndContact.items.every((item) => item is MapSingleMarker),
        isTrue,
      );
      expect(
        onlySelfAndContact.singles
            .map((MapSingleMarker item) => item.marker.id)
            .toList(),
        <String>['a', 'self'],
      );

      // Below 14 only the selected contact is labelled.
      expect(result.labels, hasLength(1));
      expect(result.labels.single.marker, same(selected));
      expect(result.labels.single.text, 'Selected');
      expect(result.labels.single.isSelected, isTrue);

      // With labels on, singles get labels, the self label is You, and members
      // hidden inside the cluster emit no labels.
      final withLabels = declutterMapMarkers(
        <MapMarker>[self, a, selected, b, c],
        bucketZoom: 6,
        showLabels: true,
        pathHashByteWidth: 1,
        selectedMarkerId: 's',
      );
      expect(
        withLabels.labels.map((MapMarkerLabel label) => label.text).toList(),
        <String>['C', 'You', 'Selected'],
      );
      expect(
        withLabels.labels
            .map((MapMarkerLabel label) => label.marker.id)
            .toList(),
        <String>['c', 'self', 's'],
      );

      // Selecting self does not append a duplicate contact or a label at low
      // zoom; self remains its single individual marker.
      final selfSelected = declutterMapMarkers(
        <MapMarker>[self, a, b],
        bucketZoom: 6,
        showLabels: false,
        pathHashByteWidth: 1,
        selectedMarkerId: 'self',
      );
      expect(
        selfSelected.singles.map((MapSingleMarker item) => item.marker.id),
        <String>['self'],
      );
      expect(selfSelected.singles.single.isSelected, isTrue);
      expect(selfSelected.labels, isEmpty);

      // A selected id that is not among the visible markers is ignored.
      final hiddenSelected = declutterMapMarkers(
        <MapMarker>[a, b],
        bucketZoom: 6,
        showLabels: false,
        pathHashByteWidth: 1,
        selectedMarkerId: 'not-visible',
      );
      expect(hiddenSelected.singles, isEmpty);
      expect(hiddenSelected.clusters.single.count, 2);
    },
  );

  test(
    'at and above 12.5 markers form screen-proximity stacks and dissolve',
    () {
      final a = _marker('a', 1.0, 2.0);
      final b = _marker('b', 1.0, 2.0);
      final c = _marker('c', 5.0, 5.0);
      final stackResult = declutterMapMarkers(
        <MapMarker>[a, b, c],
        bucketZoom: 12.5,
        showLabels: true,
        pathHashByteWidth: 1,
      );

      expect(stackResult.clusters, isEmpty);
      expect(stackResult.stacks, hasLength(1));
      final stack = stackResult.stacks.single;
      expect(stack.key, 'a');
      expect(stack.members, <MapMarker>[a, b]);
      expect(stack.count, 2);
      expect(stack.center.latitude, closeTo(1.0, 1e-12));
      expect(stack.center.longitude, closeTo(2.0, 1e-12));
      expect(stackResult.singles.single.marker, same(c));
      // Stack members do not get labels even when labels are visible.
      expect(
        stackResult.labels.map((MapMarkerLabel label) => label.marker.id),
        <String>['c'],
      );

      // Nearby but distinct contacts overlap in Web Mercator screen space at
      // 12.5, 17 and 18 (center distance < 40px), then separate at 19.
      final nearA = _marker('a', 1.0, 2.0);
      final nearB = _marker('b', 1.0001, 2.0001);
      for (final zoom in <double>[12.5, 17.0, 18.0]) {
        final near = declutterMapMarkers(
          <MapMarker>[nearA, nearB],
          bucketZoom: zoom,
          showLabels: true,
          pathHashByteWidth: 1,
        );
        expect(near.stacks, hasLength(1), reason: 'zoom $zoom');
        expect(near.stacks.single.count, 2);
        expect(near.labels, isEmpty);
        expect(near.clusters, isEmpty);
        expect(near.stacks.single.center.latitude, closeTo(1.00005, 1e-12));
        expect(near.stacks.single.center.longitude, closeTo(2.00005, 1e-12));
      }
      final separated = declutterMapMarkers(
        <MapMarker>[nearA, nearB],
        bucketZoom: 19.0,
        showLabels: true,
        pathHashByteWidth: 1,
      );
      expect(separated.stacks, isEmpty);
      expect(separated.clusters, isEmpty);
      expect(separated.singles, hasLength(2));
      expect(
        separated.labels.map((MapMarkerLabel label) => label.marker.id),
        <String>['a', 'b'],
      );
    },
  );

  test('overlap prefixes add a label prefix without changing eligibility', () {
    final repeater = _marker(
      'r1',
      1,
      2,
      kind: MapMarkerKind.repeater,
      label: 'R1',
      publicKeyHex: 'aa11bb22cc33dd44',
    );
    final room = _marker(
      'r2',
      1.01,
      2.01,
      kind: MapMarkerKind.roomServer,
      label: 'R2',
      publicKeyHex: 'aa11cc0011223344',
    );
    final chat = _marker(
      'c',
      1.02,
      2.02,
      label: 'Chat',
      publicKeyHex: 'aa11bb22cc33dd44',
    );
    final result = declutterMapMarkers(
      <MapMarker>[repeater, room, chat],
      bucketZoom: 14,
      showLabels: true,
      pathHashByteWidth: 1,
    );

    expect(result.overlapPrefixes.collidingPrefixes, <String>{'aa'});
    expect(result.overlapPrefixByMarkerId, <String, String>{
      'r1': 'aa',
      'r2': 'aa',
    });
    expect(result.labels, hasLength(3));
    expect(result.labels[0].text, 'aa:R1');
    expect(result.labels[0].isOverlap, isTrue);
    expect(result.labels[1].text, 'aa:R2');
    expect(result.labels[1].isOverlap, isTrue);
    expect(result.labels[2].text, 'Chat');
    expect(result.labels[2].isOverlap, isFalse);

    // The selected contact still takes part in the collision set; its label is
    // prefixed and emitted even below the normal label threshold.
    final selected = declutterMapMarkers(
      <MapMarker>[repeater, room, chat],
      bucketZoom: 12,
      showLabels: false,
      pathHashByteWidth: 1,
      selectedMarkerId: 'r1',
    );
    expect(selected.overlapPrefixByMarkerId, containsPair('r1', 'aa'));
    expect(selected.labels.single.marker, same(repeater));
    expect(selected.labels.single.text, 'aa:R1');
    expect(selected.labels.single.isOverlap, isTrue);
    expect(
      selected.items.last,
      MapSingleMarker(marker: repeater, isSelected: true),
    );
  });

  test(
    'Web Mercator projection handles latitude, dateline and hitbox distance',
    () {
      expect(kMapOverlapDistancePx, 40);
      expect(
        mapProjectPointAtZoom(const LatLng(0, 0), 0),
        const MapScreenPoint(128, 128),
      );

      final pxPerDegree = 256.0 * math.pow(2.0, 15) / 360.0;
      final equator = mapScreenDistancePx(
        const LatLng(0, 0),
        const LatLng(0.0001, 0),
        15,
      );
      expect(equator, closeTo(0.0001 * pxPerDegree, 1e-9));
      final highLatitude = mapScreenDistancePx(
        const LatLng(60, 0),
        const LatLng(60.0001, 0),
        15,
      );
      // Web Mercator stretches the vertical scale by sec(latitude): at 60° a
      // degree of latitude is about twice as many pixels as at the equator.
      expect(highLatitude, closeTo(equator * 2, equator * 0.005));

      // The shortest longitude delta wraps across the antimeridian.
      final acrossDateline = mapScreenDistancePx(
        const LatLng(0, 179.9999),
        const LatLng(0, -179.9999),
        15,
      );
      expect(acrossDateline, closeTo(0.0002 * pxPerDegree, 1e-9));
      expect(acrossDateline, lessThan(10));
    },
  );

  test(
    'high zoom stacks by true screen proximity across old grid boundaries',
    () {
      const zoom = 15.0;
      // The pre-fix Meshbase stack grid was the reference 64px formula with a
      // 40px cell size; these pairs straddle that old degree boundary.
      final cellDegrees = mapGridCellDegrees(zoom, cellPixels: 40);

      // Straddles the old 40px lon degree cell boundary while staying ~18.6px
      // apart in true Web Mercator screen space.
      final lonBoundary = 1165 * cellDegrees;
      final boundaryA = _marker('a', 1.0, lonBoundary - 0.0004);
      final boundaryB = _marker('b', 1.0, lonBoundary + 0.0004);
      expect(
        mapGridCellKey(boundaryA.point, cellDegrees),
        isNot(mapGridCellKey(boundaryB.point, cellDegrees)),
      );
      expect(
        mapScreenDistancePx(boundaryA.point, boundaryB.point, zoom),
        lessThan(kMapOverlapDistancePx),
      );
      final boundaryResult = declutterMapMarkers(
        <MapMarker>[boundaryA, boundaryB],
        bucketZoom: zoom,
        showLabels: false,
        pathHashByteWidth: 1,
      );
      expect(boundaryResult.singles, isEmpty);
      expect(boundaryResult.stacks.single.count, 2);
      expect(boundaryResult.stacks.single.key, 'a');
      expect(boundaryResult.stacks.single.members, <MapMarker>[
        boundaryA,
        boundaryB,
      ]);

      // At latitude 60° the old latitude/longitude cell floors differ and the
      // degrees are small, but the Mercator screen distance is ~37.3px (<40).
      final latBoundary = 34952 * cellDegrees;
      final highA = _marker('a', latBoundary - 0.0004, 2.0);
      final highB = _marker('b', latBoundary + 0.0004, 2.0);
      expect(
        mapGridCellKey(highA.point, cellDegrees),
        isNot(mapGridCellKey(highB.point, cellDegrees)),
      );
      expect(
        mapScreenDistancePx(highA.point, highB.point, zoom),
        allOf(greaterThan(30), lessThan(kMapOverlapDistancePx)),
      );
      final highResult = declutterMapMarkers(
        <MapMarker>[highA, highB],
        bucketZoom: zoom,
        showLabels: false,
        pathHashByteWidth: 1,
      );
      expect(highResult.stacks, hasLength(1));
      expect(highResult.stacks.single.count, 2);

      // The same high-latitude boundary with a slightly larger degree gap is
      // >40px in true Mercator space, so it must stay individual.
      final farA = _marker('a', latBoundary - 0.00045, 2.0);
      final farB = _marker('b', latBoundary + 0.00045, 2.0);
      expect(
        mapScreenDistancePx(farA.point, farB.point, zoom),
        greaterThan(kMapOverlapDistancePx),
      );
      final farResult = declutterMapMarkers(
        <MapMarker>[farA, farB],
        bucketZoom: zoom,
        showLabels: false,
        pathHashByteWidth: 1,
      );
      expect(farResult.stacks, isEmpty);
      expect(farResult.singles, hasLength(2));

      // Two markers in the same old 40px grid cell at opposite corners are
      // ~45px apart in screen space (non-overlapping hitboxes) and stay single.
      final cellBase = 582 * cellDegrees;
      final cornerA = _marker(
        'a',
        cellBase + 0.1 * cellDegrees,
        cellBase + 0.1 * cellDegrees,
      );
      final cornerB = _marker(
        'b',
        cellBase + 0.9 * cellDegrees,
        cellBase + 0.9 * cellDegrees,
      );
      expect(
        mapGridCellKey(cornerA.point, cellDegrees),
        mapGridCellKey(cornerB.point, cellDegrees),
      );
      expect(
        mapScreenDistancePx(cornerA.point, cornerB.point, zoom),
        greaterThan(kMapOverlapDistancePx),
      );
      final cornerResult = declutterMapMarkers(
        <MapMarker>[cornerA, cornerB],
        bucketZoom: zoom,
        showLabels: false,
        pathHashByteWidth: 1,
      );
      expect(cornerResult.stacks, isEmpty);
      expect(cornerResult.singles, hasLength(2));
    },
  );

  test('self joins high-zoom groups and never covers a lone contact', () {
    final self = _marker(
      'self',
      1.0,
      2.0,
      kind: MapMarkerKind.self,
      label: 'Radio',
    );
    final contact = _marker('a', 1.0, 2.0, label: 'A');
    final loneResult = declutterMapMarkers(
      <MapMarker>[contact, self],
      bucketZoom: 15,
      showLabels: true,
      pathHashByteWidth: 1,
    );
    expect(loneResult.singles, isEmpty);
    expect(loneResult.clusters, isEmpty);
    final loneStack = loneResult.stacks.single;
    expect(loneStack.key, 'a');
    expect(loneStack.count, 2);
    expect(loneStack.containsSelf, isTrue);
    expect(loneStack.members, <MapMarker>[contact, self]);
    expect(loneResult.labels, isEmpty);

    final stackContact = _marker('b', 1.00001, 2.00001, label: 'B');
    final stackResult = declutterMapMarkers(
      <MapMarker>[contact, stackContact, self],
      bucketZoom: 15,
      showLabels: true,
      pathHashByteWidth: 1,
    );
    expect(stackResult.stacks, hasLength(1));
    expect(stackResult.stacks.single.count, 3);
    expect(stackResult.stacks.single.containsSelf, isTrue);
    expect(stackResult.singles, isEmpty);

    // When self overlaps nothing it remains an ordinary individual marker.
    final separateSelf = _marker(
      'self',
      1.0,
      2.002,
      kind: MapMarkerKind.self,
      label: 'Radio',
    );
    final separateResult = declutterMapMarkers(
      <MapMarker>[contact, separateSelf],
      bucketZoom: 15,
      showLabels: true,
      pathHashByteWidth: 1,
    );
    expect(separateResult.stacks, isEmpty);
    expect(
      separateResult.singles
          .map((MapSingleMarker item) => item.marker.id)
          .toList(),
      <String>['a', 'self'],
    );
    expect(
      separateResult.labels.map((MapMarkerLabel label) => label.text).toList(),
      <String>['A', 'You'],
    );
  });

  test('low zoom self over a rendered cluster merges into a chooser stack', () {
    final self = _marker(
      'self',
      0.15,
      0.15,
      kind: MapMarkerKind.self,
      label: 'Radio',
    );
    final a = _marker('a', 0.1, 0.1, label: 'A');
    final b = _marker('b', 0.2, 0.2, label: 'B');
    final c = _marker('c', 3.0, 3.0, label: 'C');
    final result = declutterMapMarkers(
      <MapMarker>[a, b, self, c],
      bucketZoom: 6,
      showLabels: true,
      pathHashByteWidth: 1,
    );

    expect(result.clusters, isEmpty);
    expect(result.stacks, hasLength(1));
    final stack = result.stacks.single;
    expect(stack.key, 'self');
    expect(stack.count, 3);
    expect(stack.containsSelf, isTrue);
    expect(stack.members, <MapMarker>[self, a, b]);
    expect(stack.center.latitude, closeTo(0.15, 1e-12));
    expect(stack.center.longitude, closeTo(0.15, 1e-12));
    expect(
      result.singles.map((MapSingleMarker item) => item.marker.id).toList(),
      <String>['c'],
    );
    // Stack members emit no labels; the unmerged single still does.
    expect(
      result.labels.map((MapMarkerLabel label) => label.marker.id).toList(),
      <String>['c'],
    );

    // A self marker overlapping a singleton merges that singleton too, and no
    // cluster contact is dropped.
    final onlyA = declutterMapMarkers(
      <MapMarker>[a, self],
      bucketZoom: 6,
      showLabels: false,
      pathHashByteWidth: 1,
    );
    expect(onlyA.clusters, isEmpty);
    expect(onlyA.singles, isEmpty);
    expect(onlyA.stacks.single.key, 'self');
    expect(onlyA.stacks.single.members, <MapMarker>[self, a]);
    expect(onlyA.stacks.single.containsSelf, isTrue);
  });

  test('high zoom selected contacts stay in their stack; low zoom stays individual', () {
    final a = _marker('a', 1.0, 2.0, label: 'A');
    final b = _marker('b', 1.0001, 2.0001, label: 'B');
    final high = declutterMapMarkers(
      <MapMarker>[a, b],
      bucketZoom: 15,
      showLabels: true,
      pathHashByteWidth: 1,
      selectedMarkerId: 'b',
    );
    expect(high.singles, isEmpty);
    final highStack = high.stacks.single;
    expect(highStack.key, 'a');
    expect(highStack.members, <MapMarker>[a, b]);
    expect(highStack.isSelected, isTrue);
    expect(high.labels, isEmpty);

    // A selected high-zoom singleton is still an individual and is appended
    // last so it draws on top.
    final c = _marker('c', 5.0, 5.0, label: 'C');
    final highMixed = declutterMapMarkers(
      <MapMarker>[a, b, c],
      bucketZoom: 15,
      showLabels: false,
      pathHashByteWidth: 1,
      selectedMarkerId: 'c',
    );
    expect(highMixed.stacks.single.isSelected, isFalse);
    expect(highMixed.items.last, MapSingleMarker(marker: c, isSelected: true));
    expect(highMixed.labels.single.text, 'C');

    // Low zoom keeps the reference behaviour: selected is excluded from the
    // contact cluster and appended individually last.
    final low = declutterMapMarkers(
      <MapMarker>[a, b],
      bucketZoom: 6,
      showLabels: false,
      pathHashByteWidth: 1,
      selectedMarkerId: 'b',
    );
    expect(low.clusters, isEmpty);
    expect(low.items.map(_describe).toList(), <String>[
      'single:a',
      'single:b:selected',
    ]);
  });

  test('colliding prefixes propagate to cluster and stack flags', () {
    final repeater = _marker(
      'r1',
      0.1,
      0.1,
      kind: MapMarkerKind.repeater,
      label: 'R1',
      publicKeyHex: 'aa11bb22cc33dd44',
    );
    final room = _marker(
      'room',
      0.2,
      0.2,
      kind: MapMarkerKind.roomServer,
      label: 'Room',
      publicKeyHex: 'AA1199',
    );
    final chat = _marker(
      'chat',
      0.15,
      0.15,
      label: 'Chat',
      publicKeyHex: 'aa11bb22cc33dd44',
    );
    final low = declutterMapMarkers(
      <MapMarker>[repeater, room, chat],
      bucketZoom: 6,
      showLabels: true,
      pathHashByteWidth: 1,
    );
    expect(low.clusters.single.count, 3);
    expect(low.clusters.single.hasOverlapCollision, isTrue);
    expect(low.stacks, isEmpty);
    expect(low.labels, isEmpty);

    final highRepeater = _marker(
      'r1',
      1.0,
      2.0,
      kind: MapMarkerKind.repeater,
      label: 'R1',
      publicKeyHex: 'aa11bb22cc33dd44',
    );
    final highRoom = _marker(
      'room',
      1.0001,
      2.0001,
      kind: MapMarkerKind.roomServer,
      label: 'Room',
      publicKeyHex: 'AA1199',
    );
    final highChat = _marker(
      'chat',
      1.0002,
      2.0002,
      label: 'Chat',
      publicKeyHex: 'aa11bb22cc33dd44',
    );
    final high = declutterMapMarkers(
      <MapMarker>[highRepeater, highRoom, highChat],
      bucketZoom: 15,
      showLabels: true,
      pathHashByteWidth: 1,
    );
    expect(high.stacks.single.count, 3);
    expect(high.stacks.single.hasOverlapCollision, isTrue);
    expect(high.stacks.single.containsSelf, isFalse);

    // Chat-only collisions are not eligible prefixes and do not warn.
    final chatA = _marker('ca', 0.1, 0.1, publicKeyHex: 'aa11bb22');
    final chatB = _marker('cb', 0.2, 0.2, publicKeyHex: 'aa11bb22');
    final chats = declutterMapMarkers(
      <MapMarker>[chatA, chatB],
      bucketZoom: 6,
      showLabels: false,
      pathHashByteWidth: 1,
    );
    expect(chats.clusters.single.hasOverlapCollision, isFalse);
  });

  test('antimeridian stacks keep their centroid near the date line', () {
    final west = _marker('a', 1.0, 179.9999);
    final east = _marker('b', 1.0, -179.9999);
    expect(
      mapScreenDistancePx(west.point, east.point, 15),
      lessThan(kMapOverlapDistancePx),
    );
    final result = declutterMapMarkers(
      <MapMarker>[west, east],
      bucketZoom: 15,
      showLabels: false,
      pathHashByteWidth: 1,
    );
    final stack = result.stacks.single;
    expect(stack.key, 'a');
    expect(stack.center.latitude, closeTo(1.0, 1e-12));
    // The shortest path wraps the date line; a raw average would hide both
    // reported points at longitude 0 in the Gulf of Guinea.
    expect(stack.center.longitude.abs(), greaterThan(179.99));
    expect(stack.center.longitude, inInclusiveRange(-180.0, 180.0));

    // Non-wrapping longitude averaging is unchanged.
    final normal = declutterMapMarkers(
      <MapMarker>[_marker('a', 1.0, 2.0), _marker('b', 1.0, 2.0001)],
      bucketZoom: 15,
      showLabels: false,
      pathHashByteWidth: 1,
    );
    expect(normal.stacks.single.center.longitude, closeTo(2.00005, 1e-12));
  });

  test('low zoom self merges across the antimeridian centre near ±180', () {
    final west = _marker('a', 1.0, 179.9999);
    final east = _marker('b', 1.0, -179.9999);
    final self = _marker(
      'self',
      1.0,
      180.0,
      kind: MapMarkerKind.self,
      label: 'Radio',
    );
    final result = declutterMapMarkers(
      <MapMarker>[west, east, self],
      bucketZoom: 6,
      showLabels: false,
      pathHashByteWidth: 1,
    );
    expect(result.clusters, isEmpty);
    expect(result.stacks, hasLength(1));
    final stack = result.stacks.single;
    expect(stack.key, 'self');
    expect(stack.containsSelf, isTrue);
    expect(stack.count, 3);
    expect(stack.center.latitude, closeTo(1.0, 1e-12));
    expect(stack.center.longitude.abs(), greaterThan(179.99));
    expect(stack.center.longitude, inInclusiveRange(-180.0, 180.0));
  });
}
