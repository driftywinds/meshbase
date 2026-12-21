import 'dart:convert';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:latlong2/latlong.dart';
import 'package:vector_tile/vector_tile.dart';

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
/// One TileJSON request followed by nine serial tile requests. Each is
/// bounded to 4 MiB and the app stops on the first error, including 429.
const fieldCredit =
    'OpenFreeMap · © OpenMapTiles · © OpenStreetMap contributors';
const fieldZoom = 13;
typedef FieldTile = ({int x, int y});

List<FieldTile> areaTiles(LatLng center) {
  const count = 1 << fieldZoom;
  final phi = center.latitude.clamp(-85.05112878, 85.05112878) * math.pi / 180;
  final x = ((center.longitude + 180) / 360 * count).floor();
  final y =
      ((1 - math.log(math.tan(math.pi / 4 + phi / 2)) / math.pi) / 2 * count)
          .floor();
  return [
    for (final dy in [0, -1, 1])
      for (final dx in [0, -1, 1])
        if (y + dy >= 0 && y + dy < count) (x: (x + dx) % count, y: y + dy),
  ];
}

String areaName(LatLng center) =>
    'Area · ${center.latitude.toStringAsFixed(3)}, ${center.longitude.toStringAsFixed(3)}';

Future<PreparedArea> downloadArea(
  LatLng center,
  RegionDownload transfer,
  void Function(int, int) progress,
) async {
  final cells = areaTiles(center);
  final sources = <FieldTile, Uint8List>{};
  var size = 0;
  Future<Uint8List> receive(Uri uri) async {
    if (transfer.cancelled) throw StateError('Cancelled');
    final bytes = await transfer.fetch(uri, (amount, _) {
      if (amount > 4 * 1024 * 1024)
        throw const FormatException('Extract too large.');
      progress(size + amount, sources.length);
    });
    if (transfer.cancelled) throw StateError('Cancelled');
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
          .replaceAll('{z}', '$fieldZoom'),
    );
    if (uri.scheme != 'https' ||
        uri.host != 'tiles.openfreemap.org' ||
        uri.userInfo.isNotEmpty ||
        uri.port != 443)
      throw const FormatException('Invalid map source.');
    sources[tile] = await receive(uri);
  }
  progress(size, cells.length);
  return convertArea(sources);
}

Future<PreparedArea> convertArea(Map<FieldTile, Uint8List> sources) =>
    Isolate.run(() {
      final bytes = decodeArea(sources);
      return (bytes: bytes, data: FieldRegion.parse(bytes));
    });

Uint8List decodeArea(Map<FieldTile, Uint8List> sources) {
  final features = <Map<String, Object>>[];
  final roads = <({int rank, String style, List<List<double>> line})>[];
  for (final pair in sources.entries) {
    if (pair.value.isEmpty) continue;
    final tile = VectorTile.fromBytes(bytes: pair.value);
    for (final layer in tile.layers) {
      if (!{'transportation', 'waterway', 'place'}.contains(layer.name))
        continue;
      for (final feature in layer.features) {
        final data = feature.toGeoJson<GeoJson>(
          x: pair.key.x,
          y: pair.key.y,
          z: fieldZoom,
        );
        final geom = data?.geometry;
        final name = data?.properties?['name']?.value;
        if (layer.name == 'place' &&
            geom is GeometryPoint &&
            name is String &&
            features.length < 120) {
          final xy = geom.coordinates;
          if (xy[0].abs() <= 180 && xy[1].abs() <= 85.05112878)
            features.add({
              'type': 'Feature',
              'properties': {'name': name},
              'geometry': {'type': 'Point', 'coordinates': xy},
            });
          continue;
        }
        final category = data?.properties?['class']?.value;
        final style = layer.name == 'waterway'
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
          'river' => 1,
          'trail' => 2,
          _ => 3,
        };
        void add(List<List<double>> line) {
          if (line.length >= 2 &&
              line.every(
                (xy) => xy[0].abs() <= 180 && xy[1].abs() <= 85.05112878,
              ))
            roads.add((rank: rank, style: style, line: line));
        }

        if (geom is GeometryLineString) add(geom.coordinates);
        if (geom is GeometryMultiLineString) geom.coordinates.forEach(add);
      }
    }
  }
  // Limit the amount of geometry decoded into Flutter map layers. Main roads
  // and waterways take priority over minor streets in dense areas.
  roads.sort((a, b) => a.rank.compareTo(b.rank));
  int points = features.length, lines = 0;
  for (final road in roads) {
    if (lines >= 5000 || points + road.line.length > 50000) break;
    points += road.line.length;
    lines++;
    features.add({
      'type': 'Feature',
      'properties': {'style': road.style},
      'geometry': {'type': 'LineString', 'coordinates': road.line},
    });
  }
  if (features.isEmpty)
    throw const FormatException('No mapped roads, rivers or places here.');
  return utf8.encode(
    jsonEncode({'type': 'FeatureCollection', 'features': features}),
  );
}
