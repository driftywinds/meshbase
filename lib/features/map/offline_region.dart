import 'dart:convert';
import 'dart:typed_data';

import 'package:latlong2/latlong.dart';
import 'package:sqflite/sqflite.dart';

import '../../core/strings.dart';

/// Small GeoJSON field extracts. Geometry stays on the phone. Bounded so a
/// map does not try to materialize a country-sized dataset on a phone.
const regionLimit = 8 * 1024 * 1024;

// Flattened rings cannot carry hole relationships. Keep every boundary
// but never fill an island or courtyard as part of its enclosing shape.
String ringStyle(String style, int rings) => rings > 1 ? 'outline' : style;

class FieldRegion {
  const FieldRegion(this.lines, this.pins, [this.styles = const []]);
  final List<String> styles;
  final List<List<LatLng>> lines;
  final List<(LatLng, String)> pins;
  List<LatLng> get points => [
    ...lines.expand((line) => line),
    for (final pin in pins) pin.$1,
  ];

  static FieldRegion parse(Uint8List data) {
    if (data.length > regionLimit)
      throw FormatException(strings.offlineRegionUseAFileUpTo8);
    final root = jsonDecode(utf8.decode(data));
    final invalid = FormatException(
      strings.offlineRegionChooseAGeoJSONFeatureCollectionWith,
    );
    if (root is! Map ||
        root['type'] != 'FeatureCollection' ||
        root['features'] is! List ||
        root.containsKey('crs'))
      throw invalid;
    final lines = <List<LatLng>>[];
    final styles = <String>[];
    String style = '';
    final pins = <(LatLng, String)>[];
    var count = 0;
    List values(Object? value) {
      if (value is! List || value.isEmpty) throw invalid;
      return value;
    }

    LatLng point(Object? pair) {
      if (++count > 50000)
        throw FormatException(strings.offlineRegionUseASmallerAreaWithUp);
      if (pair is! List ||
          pair.length < 2 ||
          pair[0] is! num ||
          pair[1] is! num)
        throw invalid;
      final lon = (pair[0] as num).toDouble(),
          lat = (pair[1] as num).toDouble();
      if (!lat.isFinite ||
          !lon.isFinite ||
          lat.abs() > 85.05112878 ||
          lon.abs() > 180)
        throw invalid;
      return LatLng(lat, lon);
    }

    void line(Object? value, {int rings = 0}) {
      final coords = values(value).map(point).toList();
      if (coords.length < 2 ||
          rings > 0 && (coords.length < 4 || coords.first != coords.last))
        throw invalid;
      lines.add(coords);
      styles.add(ringStyle(style, rings));
    }

    void polygon(Object? coords) {
      final rings = values(coords);
      for (final ring in rings) {
        line(ring, rings: rings.length);
      }
    }

    for (final feature in values(root['features'])) {
      if (feature is! Map ||
          feature['type'] != 'Feature' ||
          feature['geometry'] is! Map)
        throw invalid;
      final geometry = feature['geometry'] as Map;
      final c = geometry['coordinates'];
      final properties = feature['properties'];
      style = properties is Map && properties['style'] is String
          ? properties['style']
          : '';
      final name = properties is Map ? properties['name'] : null;
      void pin(Object? xy) => pins.add((
        point(xy),
        name is String && name.length <= 80
            ? name
            : strings.offlineRegionMapPoint,
      ));
      switch (geometry['type']) {
        case 'Point':
          pin(c);
        case 'MultiPoint':
          values(c).forEach(pin);
        case 'LineString':
          line(c);
        case 'MultiLineString':
          values(c).forEach(line);
        case 'Polygon':
          polygon(c);
        case 'MultiPolygon':
          values(c).forEach(polygon);
        default:
          throw FormatException(
            strings.offlineRegionOnlyPointsLinesAndPolygonOutlines,
          );
      }
      if (pins.length > 500 || lines.length > 5000)
        throw FormatException(strings.offlineRegionUseUpTo500PinsAnd);
    }
    return FieldRegion(lines, pins, styles);
  }
}

typedef RegionInfo = ({int id, String name, String credit, int bytes});

class RegionLibrary {
  RegionLibrary(this.db);
  final Database db;
  static Future<RegionLibrary> open({String path = 'field_maps.db'}) async {
    final db = await openDatabase(
      path,
      version: 1,
      onCreate: (db, _) => db.execute(
        'CREATE TABLE regions(id INTEGER PRIMARY KEY AUTOINCREMENT,name TEXT NOT NULL,credit TEXT NOT NULL,content BLOB NOT NULL)',
      ),
    );
    await db.execute(
      'CREATE TABLE IF NOT EXISTS map_choice(id INTEGER PRIMARY KEY)',
    );
    // New tables sit alongside version-one GeoJSON. Empty content marks
    // a raster region whose validated tiles live in our own database.
    await db.execute('''CREATE TABLE IF NOT EXISTS raster_tiles(
      region INTEGER NOT NULL,z INTEGER NOT NULL,x INTEGER NOT NULL,y INTEGER NOT NULL,
      image BLOB NOT NULL,PRIMARY KEY(region,z,x,y))''');
    await db.execute('''CREATE TABLE IF NOT EXISTS raster_info(
      region INTEGER PRIMARY KEY, bytes INTEGER NOT NULL,
      min_z INTEGER NOT NULL,max_z INTEGER NOT NULL)''');
    return RegionLibrary(db);
  }

  Future<void> choose(int? id) => db.transaction((txn) async {
    await txn.delete('map_choice');
    if (id != null) await txn.insert('map_choice', {'id': id});
  });
  Future<RegionInfo?> active() async {
    final choices = await db.query('map_choice');
    if (choices.isEmpty) return null;
    return (await list()).singleWhere((item) => item.id == choices.first['id']);
  }

  Future<List<RegionInfo>> list() async => [
    for (final row in await db.rawQuery(
      'SELECT id,name,credit,COALESCE(r.bytes,length(content)) AS bytes '
      'FROM regions LEFT JOIN raster_info r ON r.region=id ORDER BY id DESC',
    ))
      (
        id: row['id'] as int,
        name: row['name'] as String,
        credit: row['credit'] as String,
        bytes: row['bytes'] as int,
      ),
  ];
  Future<int> add(String name, String credit, Uint8List data) {
    if (name.trim().isEmpty ||
        credit.trim().isEmpty ||
        data.length > regionLimit)
      throw const FormatException();
    return db.insert('regions', {
      'name': name.trim(),
      'credit': credit.trim(),
      'content': data,
    });
  }

  Future<Uint8List> read(int id) async {
    // Android CursorWindow can be smaller than a region. Read bounded slices.
    final bytes = BytesBuilder(copy: false);
    while (bytes.length <= regionLimit) {
      final rows = await db.rawQuery(
        'SELECT substr(content,?,524288) AS chunk FROM regions WHERE id=?',
        [bytes.length + 1, id],
      );
      final chunk = rows.single['chunk'] as Uint8List?;
      if (chunk == null || chunk.isEmpty) break;
      bytes.add(chunk);
      if (chunk.length < 524288) break;
    }
    if (bytes.length > regionLimit) throw const FormatException();
    return bytes.takeBytes();
  }

  Future<void> remove(int id) => db.transaction((txn) async {
    await txn.delete('raster_tiles', where: 'region=?', whereArgs: [id]);
    await txn.delete('raster_info', where: 'region=?', whereArgs: [id]);
    await txn.delete('map_choice', where: 'id=?', whereArgs: [id]);
    await txn.delete('regions', where: 'id=?', whereArgs: [id]);
  });
}
