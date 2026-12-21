import 'dart:convert';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:latlong2/latlong.dart';
import 'package:vector_tile/vector_tile.dart';

import '../../core/strings.dart';
import 'offline_region.dart';
import 'region_download.dart';

typedef PreparedArea = ({Uint8List bytes, FieldRegion data});
typedef AreaLoader = Future<PreparedArea> Function(
  LatLng,
  RegionDownload,
  void Function(int, int),
);

int areaWidth(LatLng center) =>
    (14676 * math.cos(center.latitude * math.pi / 180)).round();

/// https://openfreemap.org/tos/ permits user-initiated offline downloads.
/// One TileJSON request followed by up to 25 serial tile requests. Stop on
/// the first error, including 429. At 1.9 MB per response the upper bound
/// is 49.4 MB including metadata (provider limit 50 MB and 3000 tiles).
const areaResponseLimit = 1900000;

class AreaSizeException extends FormatException {
  AreaSizeException(super.message);
}

enum AreaDetail {
  overview(12),
  standard(13),
  detailed(14);

  const AreaDetail(this.zoom);
  String get label => switch (this) {
    AreaDetail.overview => strings.quickRegionOverview,
    AreaDetail.standard => strings.quickRegionStandard,
    AreaDetail.detailed => strings.quickRegionDetailed,
  };
  final int zoom;
}

enum AreaSize {
  small(1),
  medium(3),
  large(5);

  const AreaSize(this.side);
  String get label => switch (this) {
    AreaSize.small => strings.chatTextSizeSmall,
    AreaSize.medium => strings.quickRegionMedium,
    AreaSize.large => strings.chatTextSizeLarge,
  };
  final int side;
}

class AreaPlan {
  const AreaPlan({
    this.detail = AreaDetail.standard,
    this.size = AreaSize.medium,
  });
  final AreaDetail detail;
  final AreaSize size;
  double widthKm(LatLng center) =>
      areaWidth(center) /
      1000 *
      size.side /
      3 *
      (1 << fieldZoom) /
      (1 << detail.zoom);
  String summary(LatLng center) {
    final tiles = areaTiles(center, plan: this).length;
    final max = ((tiles + 1) * areaResponseLimit / 1000000).toStringAsFixed(1);
    return strings.quickRegionAboutKmAcrossUp(
      widthKm(center).toStringAsFixed(1),
      tiles,
      max,
    );
  }
}

const fieldCredit =
    'OpenFreeMap · © OpenMapTiles · © OpenStreetMap contributors';
const fieldZoom = 13;
typedef FieldTile = ({int x, int y});

List<FieldTile> areaTiles(LatLng center, {AreaPlan plan = const AreaPlan()}) {
  final count = 1 << plan.detail.zoom;
  final offsets = [
    0,
    for (var i = 1; i <= plan.size.side ~/ 2; i++) ...[-i, i],
  ];
  final phi = center.latitude.clamp(-85.05112878, 85.05112878) * math.pi / 180;
  final x = ((center.longitude + 180) / 360 * count).floor();
  final y =
      ((1 - math.log(math.tan(math.pi / 4 + phi / 2)) / math.pi) / 2 * count)
          .floor()
          .clamp(0, count - 1);
  return [
    for (final dy in offsets)
      for (final dx in offsets)
        if (y + dy >= 0 && y + dy < count) (x: (x + dx) % count, y: y + dy),
  ];
}

/// Slippy map inverse projection, https://wiki.openstreetmap.org/wiki/Slippy_map_tilenames
LatLng tileCorner(int x, int y, int zoom) {
  final count = 1 << zoom;
  final latitude =
      2 * math.atan(math.exp(math.pi * (1 - 2 * y / count))) - math.pi / 2;
  return LatLng(latitude * 180 / math.pi, x / count * 360 - 180);
}

String areaName(LatLng center) => strings.quickRegionArea(
  center.latitude.toStringAsFixed(3),
  center.longitude.toStringAsFixed(3),
);

Future<PreparedArea> downloadArea(
  LatLng center,
  RegionDownload transfer,
  void Function(int, int) progress, {
  AreaPlan plan = const AreaPlan(),
}) async {
  final cells = areaTiles(center, plan: plan);
  final sources = <FieldTile, Uint8List>{};
  var size = 0;
  Future<Uint8List> receive(Uri uri) async {
    if (transfer.cancelled) throw StateError(strings.chatThreadCancelled);
    final bytes = await transfer.fetch(uri, (amount, length) {
      if (amount > areaResponseLimit || length > areaResponseLimit)
        throw AreaSizeException(strings.quickRegionExtractTooLarge);
      progress(size + amount, sources.length);
    });
    if (transfer.cancelled) throw StateError(strings.chatThreadCancelled);
    if (bytes.length > areaResponseLimit)
      throw AreaSizeException(strings.quickRegionTileTooLargeChooseLessDetail);
    size += bytes.length;
    return bytes;
  }

  final metadata = jsonDecode(
    utf8.decode(await receive(Uri.https('tiles.openfreemap.org', '/planet'))),
  );
  final template = metadata['tiles'].first as String;
  for (final tile in cells) {
    final uri = Uri.parse(
      template
          .replaceAll('{x}', '${tile.x}')
          .replaceAll('{y}', '${tile.y}')
          .replaceAll('{z}', '${plan.detail.zoom}'),
    );
    if (uri.scheme != 'https' ||
        uri.host != 'tiles.openfreemap.org' ||
        uri.userInfo.isNotEmpty ||
        uri.port != 443)
      throw FormatException(strings.quickRegionInvalidMapSource);
    sources[tile] = await receive(uri);
  }
  progress(size, cells.length);
  return convertArea(sources, zoom: plan.detail.zoom);
}

Future<PreparedArea> convertArea(
  Map<FieldTile, Uint8List> sources, {
  int zoom = fieldZoom,
}) => Isolate.run(() {
  final bytes = decodeArea(sources, zoom: zoom);
  return (bytes: bytes, data: FieldRegion.parse(bytes));
});

Uint8List decodeArea(
  Map<FieldTile, Uint8List> sources, {
  int zoom = fieldZoom,
}) {
  if (sources.isEmpty) throw FormatException(strings.quickRegionEmptyArea);
  final features = <Map<String, Object>>[];
  final roads = <({int rank, String style, List<List<double>> line})>[];
  // Cap candidates in each tile before sorting. Give every tile a share
  // of the final geometry budget even in dense urban areas.
  var labels = 0;
  final maxLines = 5000 ~/ sources.length;
  final maxPoints = 49500 ~/ sources.length;
  for (final pair in sources.entries) {
    roads.clear();
    var candidatePoints = 0;
    if (pair.value.isEmpty) continue;
    final tile = VectorTile.fromBytes(bytes: pair.value);
    final orderedLayers = [
      'place',
      'transportation',
      'waterway',
      'water',
      'park',
      if (zoom >= 14) ...['building', 'poi'],
    ];
    for (final layer
        in [...tile.layers]..sort(
          (a, b) => orderedLayers
              .indexOf(a.name)
              .compareTo(orderedLayers.indexOf(b.name)),
        )) {
      if (!orderedLayers.contains(layer.name)) continue;
      for (final feature in layer.features) {
        final data = feature.toGeoJson<GeoJson>(
          x: pair.key.x,
          y: pair.key.y,
          z: zoom,
        );
        final geom = data?.geometry;
        final name = data?.properties?['name']?.value;
        if ((layer.name == 'place' || layer.name == 'poi') &&
            geom is GeometryPoint &&
            name is String &&
            name.isNotEmpty &&
            name.length <= 80 &&
            labels < 120) {
          final xy = geom.coordinates;
          if (xy[0].abs() <= 180 && xy[1].abs() <= 85.05112878) {
            labels++;
            features.add({
              'type': 'Feature',
              'properties': {'name': name},
              'geometry': {'type': 'Point', 'coordinates': xy},
            });
          }
          continue;
        }
        final category = data?.properties?['class']?.value;
        final style = {'water', 'park', 'building'}.contains(layer.name)
            ? layer.name
            : layer.name == 'waterway'
            ? 'river'
            : switch (category) {
                'motorway' ||
                'trunk' ||
                'primary' ||
                'secondary' ||
                'tertiary' => 'main',
                'path' || 'track' => 'trail',
                _ => 'road',
              };
        final rank = switch (style) {
          'main' => 0,
          'river' || 'water' => 1,
          'trail' || 'park' => 2,
          'building' => 4,
          _ => 3,
        };
        void add(List<List<double>> line, {int rings = 0}) {
          if (candidatePoints + line.length <= maxPoints * 4 &&
              line.length >= 2 &&
              line.every(
                (xy) => xy[0].abs() <= 180 && xy[1].abs() <= 85.05112878,
              )) {
            candidatePoints += line.length;
            roads.add((rank: rank, style: ringStyle(style, rings), line: line));
          }
        }

        if (geom is GeometryPolygon) {
          for (final ring in geom.coordinates) {
            add(ring, rings: geom.coordinates.length);
          }
        }
        if (geom is GeometryMultiPolygon) {
          for (final poly
              in geom.coordinates ?? const <List<List<List<double>>>>[]) {
            for (final ring in poly) {
              add(ring, rings: poly.length);
            }
          }
        }
        if (geom is GeometryLineString) add(geom.coordinates);
        if (geom is GeometryMultiLineString) geom.coordinates.forEach(add);
      }
    }
    // Limit the amount of geometry decoded into Flutter map layers. Main roads
    // and waterways take priority over minor streets in dense areas.
    roads.sort((a, b) => a.rank.compareTo(b.rank));
    int points = 0, lines = 0;
    for (final road in roads) {
      if (lines >= maxLines) break;
      if (points + road.line.length > maxPoints) continue;
      points += road.line.length;
      lines++;
      features.add({
        'type': 'Feature',
        'properties': {'style': road.style},
        'geometry': {'type': 'LineString', 'coordinates': road.line},
      });
    }
  }
  if (features.isEmpty)
    throw FormatException(strings.quickRegionNoMappedRoadsRiversOrPlaces);
  return utf8.encode(
    jsonEncode({'type': 'FeatureCollection', 'features': features}),
  );
}
