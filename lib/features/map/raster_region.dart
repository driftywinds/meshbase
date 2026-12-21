import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:file_selector/file_selector.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';

import '../../core/strings.dart';
import 'offline_region.dart';
import 'quick_region.dart';

const rasterLimit = 128 * 1024 * 1024;
const rasterTileLimit = 512 * 1024;
const rasterCountLimit = 10000;
final _invalid = FormatException(
  strings.rasterRegionChooseAFlatRasterMBTilesFile,
);

/// MBTiles 1.3 stores TMS rows, counted from the south.
/// https://github.com/mapbox/mbtiles-spec/blob/master/1.3/spec.md#tiles
int xyzRow(int z, int tms) => (1 << z) - 1 - tms;

typedef RasterSource = ({String name, String credit, String format, int count});

/// Never open the user's file for writes. Read an isolated bounded copy and
/// remove it on cancellation, validation failure and success alike.
Future<void> withRasterFile(
  XFile file,
  Future<void> Function(Database, RasterSource) use,
) async {
  if (await file.length() > rasterLimit)
    throw FormatException(strings.rasterRegionChooseAnMBTilesFileUpTo);
  final temp = await Directory.systemTemp.createTemp('meshbase-maps-');
  try {
    final target = File(path.join(temp.path, 'import.mbtiles'));
    final writer = await target.open(mode: FileMode.write);
    try {
      var length = 0;
      await for (final chunk in file.openRead()) {
        length += chunk.length;
        if (length > rasterLimit)
          throw FormatException(strings.rasterRegionChooseAnMBTilesFileUpTo);
        await writer.writeFrom(chunk);
      }
    } finally {
      await writer.close();
    }
    final source = await openReadOnlyDatabase(
      target.path,
      singleInstance: false,
    );
    try {
      await use(source, await inspectRaster(source));
    } finally {
      await source.close();
    }
  } finally {
    await temp.delete(recursive: true);
  }
}

Future<RasterSource> inspectRaster(Database db) async {
  // Accept ordinary tables only. Never query views, virtual tables, or
  // generated columns supplied by an imported database.
  final schema = await db.rawQuery('''SELECT type,name,substr(sql,1,4097) AS def
  FROM sqlite_master WHERE name IN ('tiles','metadata')''');
  if (schema.length != 2) throw _invalid;
  for (final row in schema) {
    final definition = (row['def'] as String).toUpperCase();
    if (row['type'] != 'table' ||
        !definition.startsWith('CREATE TABLE ') ||
        definition.length > 4096 ||
        RegExp(r'\b(AS|GENERATED|WITHOUT|ROWID)\b').hasMatch(definition))
      throw _invalid;
  }
  final meta = <String, String>{};
  for (final row in await db.rawQuery(
    '''SELECT name,substr(value,1,2048) AS val FROM metadata NOT INDEXED
    WHERE name IN ('name','format','attribution','scheme') LIMIT 5''',
  )) {
    final key = row['name'] as String;
    if (meta.containsKey(key) || row['val'] is! String) throw _invalid;
    meta[key] = (row['val'] as String).trim();
  }
  final format = meta['format']?.toLowerCase();
  if (!{'png', 'jpeg', 'jpg'}.contains(format) ||
      (meta['scheme'] ?? 'tms').toLowerCase() != 'tms')
    throw _invalid;
  final count = Sqflite.firstIntValue(
    await db.rawQuery(
      'SELECT count(*) FROM (SELECT 1 FROM tiles NOT INDEXED LIMIT 10001)',
    ),
  )!;
  if (count == 0) throw _invalid;
  if (count > rasterCountLimit)
    throw FormatException(strings.rasterRegionUseASmallerArchiveWithUp);
  String plain(String? text) => (text ?? '')
      .replaceAll(RegExp('<[^>]*>'), '')
      .replaceAll('&copy;', '©')
      .replaceAll('&amp;', '&')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  final credit = plain(meta['attribution']);
  final name = plain(meta['name']);
  return (
    format: format!,
    count: count,
    credit: credit.length <= 100 ? credit : '',
    name: name.length <= 60 ? name : '',
  );
}

Future<void> _validateImage(Uint8List data, String format) async {
  if (data.length < 24 || data.length > rasterTileLimit) throw _invalid;
  if (format == 'png'
      ? data[0] != 137 || data[1] != 80 || data[2] != 78 || data[3] != 71
      : data[0] != 255 || data[1] != 216 || data[2] != 255)
    throw _invalid;
  final buffer = await ui.ImmutableBuffer.fromUint8List(data);
  try {
    final descriptor = await ui.ImageDescriptor.encoded(buffer);
    try {
      if (descriptor.width != descriptor.height ||
          !{256, 512}.contains(descriptor.width))
        throw _invalid;
      final codec = await descriptor.instantiateCodec();
      try {
        if (codec.frameCount != 1) throw _invalid;
        final frame = await codec.getNextFrame();
        frame.image.dispose();
      } finally {
        codec.dispose();
      }
    } finally {
      descriptor.dispose();
    }
  } finally {
    buffer.dispose();
  }
}

extension RasterLibrary on RegionLibrary {
  Future<FieldRegion> loadRegion(int id) async {
    final bytes = await read(id);
    if (bytes.isNotEmpty) return Isolate.run(() => FieldRegion.parse(bytes));
    final meta = (await db.query(
      'raster_info',
      where: 'region=?',
      whereArgs: [id],
    )).single;
    final z = meta['max_z'] as int;
    // Start on an actual tile near the middle, even if the archive is sparse.
    final middle = (await db.rawQuery(
      '''
      SELECT x,y FROM raster_tiles WHERE region=? AND z=?
      ORDER BY x LIMIT 1 OFFSET (SELECT count(*)/2 FROM raster_tiles WHERE region=? AND z=?)
      ''',
      [id, z, id, z],
    )).single;
    final x = middle['x'] as int;
    final y = middle['y'] as int;
    return RasterRegion(
      this,
      id,
      meta['min_z'] as int,
      z,
      tileCorner(x, y, z),
      tileCorner(x + 1, y + 1, z),
    );
  }

  Future<int> importRaster(
    Database source,
    RasterSource header,
    String name,
    String credit, {
    required bool Function() cancelled,
    required void Function(int) progress,
  }) async {
    if (name.trim().isEmpty ||
        credit.trim().isEmpty ||
        name.length > 60 ||
        credit.length > 100)
      throw FormatException(strings.rasterRegionProvideANameAndAttribution);
    return db.transaction((txn) async {
      final id = await txn.insert('regions', {
        'name': name.trim(),
        'credit': credit.trim(),
        'content': Uint8List(0),
      });
      var size = 0, count = 0, min = 20, max = -1;
      int? after;
      while (count < header.count) {
        if (cancelled()) throw StateError(strings.chatThreadCancelled);
        // Four images per batch keep the platform channel bounded. SQL
        // checks lengths before returning any tile blob to Android.
        final rows = await source.rawQuery(
          '''SELECT rowid AS source_row,
          CASE WHEN typeof(zoom_level)='integer' THEN zoom_level END AS zoom_level,
          CASE WHEN typeof(tile_column)='integer' THEN tile_column END AS tile_column,
          CASE WHEN typeof(tile_row)='integer' THEN tile_row END AS tile_row,
          CASE WHEN typeof(tile_data)='blob' AND length(tile_data)<=? THEN tile_data END AS image
          FROM tiles NOT INDEXED ${after == null ? '' : 'WHERE rowid>?'} ORDER BY rowid LIMIT 4''',
          [rasterTileLimit, ?after],
        );
        if (rows.isEmpty) throw _invalid;
        final batch = txn.batch();
        for (final row in rows) {
          after = row['source_row'] as int;
          final z = row['zoom_level'],
              x = row['tile_column'],
              tms = row['tile_row'],
              image = row['image'];
          if (z is! int ||
              z < 0 ||
              z > 19 ||
              x is! int ||
              tms is! int ||
              x < 0 ||
              x >= (1 << z) ||
              tms < 0 ||
              tms >= (1 << z) ||
              image is! Uint8List)
            throw _invalid;
          final y = xyzRow(z, tms);
          size += image.length;
          if (size > rasterLimit || ++count > rasterCountLimit) throw _invalid;
          await _validateImage(image, header.format);
          if (z < min) min = z;
          if (z > max) {
            max = z;
          }

          batch.insert('raster_tiles', {
            'region': id,
            'z': z,
            'x': x,
            'y': y,
            'image': image,
          });
        }
        await batch.commit(noResult: true);
        progress(count);
      }
      if (cancelled() || count != header.count)
        throw StateError(strings.chatThreadCancelled);
      await txn.insert('raster_info', {
        'region': id,
        'bytes': size,
        'min_z': min,
        'max_z': max,
      });
      return id;
    });
  }
}

class RasterRegion extends FieldRegion {
  RasterRegion(
    this.library,
    this.id,
    this.minZoom,
    this.maxZoom,
    this.nw,
    this.se,
  ) : super(const [], const []);
  final RegionLibrary library;
  final int id, minZoom, maxZoom;
  double get initialZoom => maxZoom.clamp(2, 19).toDouble();
  final LatLng nw, se;
  @override
  List<LatLng> get points => [
    LatLng((nw.latitude + se.latitude) / 2, (nw.longitude + se.longitude) / 2),
  ];

  Future<Uint8List?> tile(int x, int y, int z) async {
    final rows = await library.db.query(
      'raster_tiles',
      columns: ['image'],
      where: 'region=? AND z=? AND x=? AND y=?',
      whereArgs: [id, z, x, y],
    );
    return rows.isEmpty ? null : rows.single['image'] as Uint8List;
  }
}

class RasterProvider extends TileProvider {
  RasterProvider(this.region);
  final RasterRegion region;
  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) =>
      _RasterImage(region, coordinates);
}

class _RasterImage extends ImageProvider<_RasterImage> {
  const _RasterImage(this.region, this.coordinates);
  final RasterRegion region;
  final TileCoordinates coordinates;
  @override
  Future<_RasterImage> obtainKey(ImageConfiguration configuration) async =>
      this;
  @override
  ImageStreamCompleter loadImage(
    _RasterImage key,
    ImageDecoderCallback decode,
  ) => MultiFrameImageStreamCompleter(codec: _load(decode), scale: 1);
  Future<ui.Codec> _load(ImageDecoderCallback decode) async {
    final bytes = await region.tile(
      coordinates.x,
      coordinates.y,
      coordinates.z,
    );
    return decode(
      await ui.ImmutableBuffer.fromUint8List(
        bytes ?? TileProvider.transparentImage,
      ),
    );
  }
}

class RasterBase extends StatelessWidget {
  const RasterBase(this.region, {super.key});
  final RasterRegion region;

  @override
  Widget build(BuildContext context) {
    final strings = context.messages;
    // Limit zoom-out to one extra level so flutter_map cannot request
    // thousands of high-zoom tiles to fill a world-scale viewport.
    if (MapCamera.of(context).zoom.round() < region.minZoom - 1) {
      return Center(
        child: Text(strings.rasterRegionZoomInToLevelToSee(region.minZoom)),
      );
    }
    return TileLayer(
      tileProvider: RasterProvider(region),
      minNativeZoom: region.minZoom,
      maxNativeZoom: region.maxZoom,
      minZoom: region.minZoom - 1.0,
      maxZoom: 19,
      panBuffer: 0,
    );
  }
}
