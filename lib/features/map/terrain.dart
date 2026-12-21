import 'dart:math' as math;
import 'dart:typed_data';

import 'package:latlong2/latlong.dart';

/// NASA SRTM User Guide v3 sections on HGT layout and naming:
/// https://lpdaac.usgs.gov/documents/179/SRTM_User_Guide_V3.pdf
/// https://srtm.kurviger.de/Documentation/Quickstart.pdf
class TerrainTile {
  TerrainTile._(this.name, this.south, this.west, this.side, this._grid);
  final String name;
  final int south, west, side;
  final ByteData _grid;
  static const maxBytes = 3601 * 3601 * 2;
  static final _filename = RegExp(r'^([NS])(\d{2})([EW])(\d{3})\.HGT$');

  static String nameAt(LatLng p) {
    final y = p.latitude.floor().clamp(-90, 89);
    final x = p.longitude.floor().clamp(-180, 179);
    return '${y < 0 ? 'S' : 'N'}${y.abs().toString().padLeft(2, '0')}${x < 0 ? 'W' : 'E'}${x.abs().toString().padLeft(3, '0')}.hgt';
  }

  factory TerrainTile.read(String name, Uint8List bytes) {
    final match = _filename.firstMatch(name.toUpperCase());
    if (match == null)
      throw const FormatException(
        'Choose an unzipped HGT file named like N12E077.hgt.',
      );
    final y = int.parse(match[2]!) * (match[1] == 'S' ? -1 : 1);
    final x = int.parse(match[4]!) * (match[3] == 'W' ? -1 : 1);
    if (y < -90 || y >= 90 || x < -180 || x >= 180)
      throw const FormatException('The HGT filename has invalid coordinates.');
    final side = bytes.length == maxBytes ? 3601 : 1201;
    if (bytes.length != side * side * 2)
      throw const FormatException(
        'Use an uncompressed 1201 or 3601 square HGT grid.',
      );
    return TerrainTile._(
      nameAt(LatLng(y.toDouble(), x.toDouble())),
      y,
      x,
      side,
      ByteData.sublistView(bytes),
    );
  }

  int? elevation(LatLng point) {
    final y = south + 1 - point.latitude, x = point.longitude - west;
    if (x < 0 || x > 1 || y < 0 || y > 1) return null;
    final row = (y * (side - 1)).round(), col = (x * (side - 1)).round();
    final h = _grid.getInt16((row * side + col) * 2, Endian.big);
    if (h == -32768)
      throw FormatException(
        'Missing elevation in $name. Try a void-filled tile.',
      );
    return h;
  }
}

typedef TerrainSample = ({double ground, double ray});

class TerrainProfile {
  TerrainProfile._(this.metres, this.samples, this.lowest);
  final double metres;
  final List<TerrainSample> samples;
  final int lowest;
  double get clearance => samples[lowest].ray - samples[lowest].ground;

  static TerrainProfile estimate(
    List<TerrainTile> tiles,
    LatLng a,
    LatLng b,
    double mastA,
    double mastB,
  ) {
    if ([
      a,
      b,
    ].any((p) => !(p.latitude.abs() <= 90 && p.longitude.abs() <= 180)))
      throw const FormatException('Check both coordinates.');
    if ([mastA, mastB].any((v) => !v.isFinite || v < 0 || v > 1000))
      throw const FormatException(
        'Enter antenna heights from 0 to 1000 m above ground.',
      );
    double ground(LatLng p) {
      for (final tile in tiles) {
        final metres = tile.elevation(p);
        if (metres != null) return metres.toDouble();
      }
      throw FormatException('Add ${TerrainTile.nameAt(p)} to cover this path.');
    }

    final start = ground(a) + mastA, end = ground(b) + mastB;
    // Geometric chord between antenna tips on a mean-radius sphere.
    // Each sample uses the ground location directly below a point on it.
    const radius = 6371000.0;
    ({double x, double y, double z}) xyz(LatLng p, double elevation) {
      final lat = p.latitudeInRad, lon = p.longitudeInRad;
      final r = radius + elevation;
      return (
        x: r * math.cos(lat) * math.cos(lon),
        y: r * math.cos(lat) * math.sin(lon),
        z: r * math.sin(lat),
      );
    }

    final first = xyz(a, start), last = xyz(b, end);
    final angle =
        2 *
        math.asin(
          math
              .sqrt(
                math.pow(math.sin((b.latitudeInRad - a.latitudeInRad) / 2), 2) +
                    math.cos(a.latitudeInRad) *
                        math.cos(b.latitudeInRad) *
                        math.pow(
                          math.sin((b.longitudeInRad - a.longitudeInRad) / 2),
                          2,
                        ),
              )
              .clamp(0, 1),
        );
    final metres = radius * angle;
    if (metres < 1 || metres > 500000)
      throw const FormatException('Choose points 1 m to 500 km apart.');
    final count = math.max(2, (metres / 12).ceil());
    final samples = <TerrainSample>[];
    var worst = double.infinity;
    var lowest = 0;
    for (int i = 0; i <= count; i++) {
      final t = i / count;
      final x = first.x + (last.x - first.x) * t,
          y = first.y + (last.y - first.y) * t,
          z = first.z + (last.z - first.z) * t;
      final xy = math.sqrt(x * x + y * y);
      final point = i == 0
          ? a
          : i == count
          ? b
          : LatLng(
              math.atan2(z, xy) * 180 / math.pi,
              math.atan2(y, x) * 180 / math.pi,
            );
      final h = ground(point);
      final ray = math.sqrt(x * x + y * y + z * z) - radius;
      samples.add((ground: h, ray: ray));
      if (i > 0 && i < count && ray - h < worst) {
        worst = ray - h;
        lowest = i;
      }
    }
    return TerrainProfile._(metres, samples, lowest);
  }
}
