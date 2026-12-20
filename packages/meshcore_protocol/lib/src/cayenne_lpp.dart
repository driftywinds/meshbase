import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// One measurement from a telemetry payload, decoded from CayenneLPP.
///
/// Layout and scaling follow `src/helpers/sensors/LPPDataHelpers.h` in
/// `meshcore-dev/MeshCore` at `companion-v1.19.0` (`LPPData::getDataSize`,
/// `getMultiplier`, `isSigned`; `LPPReader`; `LPPWriter::writeGPS`).
/// Multi-byte values are big-endian, unlike the rest of the host protocol.
final class CayenneLppEntry {
  const CayenneLppEntry({
    required this.channel,
    required this.type,
    required this.kind,
    required this.values,
    required this.raw,
  });

  /// LPP channel; the companion's own sensors use channel 1
  /// (`src/helpers/SensorManager.h:10`, `TELEM_CHANNEL_SELF`).
  final int channel;

  /// Raw LPP type byte.
  final int type;
  final CayenneLppKind kind;

  /// Decoded values in the order named by [kind]: a single number for scalar
  /// kinds, `[x, y, z]` for accelerometer/gyrometer, `[r, g, b]` for colour and
  /// `[lat, lon, alt]` for GPS. Polyline values are alternating latitude and longitude pairs. Empty for [CayenneLppKind.unknown].
  final List<double> values;

  /// The exact type+data bytes of this entry (without channel/type).
  final Uint8List raw;
}

enum CayenneLppKind {
  digitalInput,
  digitalOutput,
  analogInput,
  analogOutput,
  genericSensor,
  luminosity,
  presence,
  temperature,
  relativeHumidity,
  accelerometer,
  barometricPressure,
  voltage,
  current,
  frequency,
  percentage,
  altitude,
  concentration,
  power,
  distance,
  energy,
  direction,
  unixTime,
  gyrometer,
  colour,
  gps,
  switchInput,
  polyline,
  unknown,
}

/// LPP type codes, from `src/helpers/sensors/LPPDataHelpers.h:5-34`.
abstract final class CayenneLppType {
  static const int digitalInput = 0;
  static const int digitalOutput = 1;
  static const int analogInput = 2;
  static const int analogOutput = 3;
  static const int genericSensor = 100;
  static const int luminosity = 101;
  static const int presence = 102;
  static const int temperature = 103;
  static const int relativeHumidity = 104;
  static const int accelerometer = 113;
  static const int barometricPressure = 115;
  static const int voltage = 116;
  static const int current = 117;
  static const int frequency = 118;
  static const int percentage = 120;
  static const int altitude = 121;
  static const int concentration = 125;
  static const int power = 128;
  static const int distance = 130;
  static const int energy = 131;
  static const int direction = 132;
  static const int unixTime = 133;
  static const int gyrometer = 134;
  static const int colour = 135;
  static const int gps = 136;
  static const int switchInput = 142;
  static const int polyline = 240;
}

/// Data size as `LPPData::getDataSize` returns it. This is what the firmware's
/// writer and reader advance by, including the two-byte relative-humidity size
/// the helper uses despite its one-byte comment.
int cayenneLppDataSize(int type) => switch (type) {
  CayenneLppType.gps => 9,
  CayenneLppType.gyrometer || CayenneLppType.accelerometer => 6,
  CayenneLppType.genericSensor ||
  CayenneLppType.frequency ||
  CayenneLppType.distance ||
  CayenneLppType.energy ||
  CayenneLppType.unixTime => 4,
  CayenneLppType.colour => 3,
  CayenneLppType.analogInput ||
  CayenneLppType.analogOutput ||
  CayenneLppType.luminosity ||
  CayenneLppType.temperature ||
  CayenneLppType.concentration ||
  CayenneLppType.barometricPressure ||
  CayenneLppType.relativeHumidity ||
  CayenneLppType.altitude ||
  CayenneLppType.voltage ||
  CayenneLppType.current ||
  CayenneLppType.direction ||
  CayenneLppType.power => 2,
  CayenneLppType.polyline => 8,
  _ => 1,
};

/// Decodes a CayenneLPP telemetry payload into entries.
///
/// Channel 0 ends the stream (`LPPReader::readHeader`). A truncated entry or an invalid
/// variable-length polyline throws [FormatException] rather than guessing.
/// A GPS entry with latitude outside [-90, 90] or longitude outside
/// [-180, 180] degrees also throws [FormatException]; those are geographic
/// bounds, not firmware limits, because the firmware's `writeGPS` trusts its
/// caller and neither `readGPS` nor `getFloat` range-checks
/// (`LPPDataHelpers.h:125-164, 195-200, 272-290`).
List<CayenneLppEntry> parseCayenneLpp(Uint8List bytes) {
  final entries = <CayenneLppEntry>[];
  var offset = 0;
  while (offset + 1 < bytes.length) {
    final channel = bytes[offset];
    if (channel == 0) break;
    final type = bytes[offset + 1];
    var size = cayenneLppDataSize(type);
    if (type == CayenneLppType.polyline) {
      if (offset + 2 >= bytes.length || bytes[offset + 2] < size) {
        throw const FormatException('Invalid CayenneLPP polyline length');
      }
      size = bytes[offset + 2];
    }
    final end = offset + 2 + size;
    if (end > bytes.length) {
      throw FormatException(
        'CayenneLPP entry at offset $offset needs $size data bytes, '
        '${bytes.length - offset - 2} available',
      );
    }
    final data = Uint8List.sublistView(bytes, offset + 2, end);
    entries.add(_decodeEntry(channel, type, data));
    offset = end;
  }
  return entries;
}

CayenneLppEntry _decodeEntry(int channel, int type, Uint8List data) {
  final kind = _kindFor(type);
  final multiplier = _multiplierFor(type);
  final signed = _isSigned(type);
  final values = <double>[];
  switch (type) {
    case CayenneLppType.polyline:
      // companion-v1.19.0 platformio.ini pins electroniccats/CayenneLPP
      // 1.6.1. src/CayenneLPPPolyline.cpp: getFactor, s_valueMap,
      // decode and DeltaCoord. MeshCore LPPDataHelpers.h records only the
      // eight-byte minimum. Arduino builds may omit polyline generation.
      const factors = [
        1,
        2,
        5,
        10,
        20,
        50,
        100,
        200,
        500,
        1000,
        2000,
        5000,
        10000,
      ];
      final code = data[1];
      final factor = switch (code) {
        > 0 && < 200 => code,
        >= 227 && <= 239 => factors[code - 227],
        _ => throw const FormatException('Unsupported polyline precision'),
      };
      var lat = _readSigned(data, 2, 3);
      var lon = _readSigned(data, 5, 3);
      void addPoint() {
        final y = lat * factor / 10000;
        final x = lon * factor / 10000;
        if (y.abs() > 90 || x.abs() > 180) {
          throw const FormatException('Invalid polyline coordinates');
        }
        values
          ..add(y)
          ..add(x);
      }
      addPoint();
      for (final delta in data.skip(8)) {
        lat += delta.toSigned(4);
        lon += (delta >> 4).toSigned(4);
        addPoint();
      }
    case CayenneLppType.gps:
      final lat = _readSigned(data, 0, 3) / 10000;
      final lon = _readSigned(data, 3, 3) / 10000;
      if (lat < -90 || lat > 90 || lon < -180 || lon > 180) {
        throw FormatException(
          'CayenneLPP GPS on channel $channel is out of range: '
          'lat $lat, lon $lon',
        );
      }
      values.addAll(<double>[lat, lon, _readSigned(data, 6, 3) / 100]);
    case CayenneLppType.accelerometer || CayenneLppType.gyrometer:
      for (var i = 0; i < 3; i++) {
        values.add(_readNumber(data, i * 2, 2, signed) / multiplier);
      }
    case CayenneLppType.colour:
      for (var i = 0; i < 3; i++) {
        values.add(data[i].toDouble());
      }
    default:
      values.add(_readNumber(data, 0, data.length, signed) / multiplier);
  }
  return CayenneLppEntry(
    channel: channel,
    type: type,
    kind: kind,
    values: values,
    raw: data,
  );
}

/// Multiplier table from `LPPData::getMultiplier`.
int _multiplierFor(int type) =>
    type == CayenneLppType.current ||
        type == CayenneLppType.distance ||
        type == CayenneLppType.energy
    ? 1000
    : type == CayenneLppType.voltage ||
          type == CayenneLppType.analogInput ||
          type == CayenneLppType.analogOutput
    ? 100
    : type == CayenneLppType.temperature ||
          type == CayenneLppType.barometricPressure ||
          type == CayenneLppType.relativeHumidity
    ? 10
    : type == CayenneLppType.gps
    ? 10000
    : 1;

/// `LPPData::isSigned`.
bool _isSigned(int type) =>
    type == CayenneLppType.altitude ||
    type == CayenneLppType.temperature ||
    type == CayenneLppType.gyrometer ||
    type == CayenneLppType.analogInput ||
    type == CayenneLppType.analogOutput ||
    type == CayenneLppType.gps ||
    type == CayenneLppType.accelerometer;

CayenneLppKind _kindFor(int type) => switch (type) {
  CayenneLppType.digitalInput => CayenneLppKind.digitalInput,
  CayenneLppType.digitalOutput => CayenneLppKind.digitalOutput,
  CayenneLppType.analogInput => CayenneLppKind.analogInput,
  CayenneLppType.analogOutput => CayenneLppKind.analogOutput,
  CayenneLppType.genericSensor => CayenneLppKind.genericSensor,
  CayenneLppType.luminosity => CayenneLppKind.luminosity,
  CayenneLppType.presence => CayenneLppKind.presence,
  CayenneLppType.temperature => CayenneLppKind.temperature,
  CayenneLppType.relativeHumidity => CayenneLppKind.relativeHumidity,
  CayenneLppType.accelerometer => CayenneLppKind.accelerometer,
  CayenneLppType.barometricPressure => CayenneLppKind.barometricPressure,
  CayenneLppType.voltage => CayenneLppKind.voltage,
  CayenneLppType.current => CayenneLppKind.current,
  CayenneLppType.frequency => CayenneLppKind.frequency,
  CayenneLppType.percentage => CayenneLppKind.percentage,
  CayenneLppType.altitude => CayenneLppKind.altitude,
  CayenneLppType.concentration => CayenneLppKind.concentration,
  CayenneLppType.power => CayenneLppKind.power,
  CayenneLppType.distance => CayenneLppKind.distance,
  CayenneLppType.energy => CayenneLppKind.energy,
  CayenneLppType.direction => CayenneLppKind.direction,
  CayenneLppType.unixTime => CayenneLppKind.unixTime,
  CayenneLppType.gyrometer => CayenneLppKind.gyrometer,
  CayenneLppType.colour => CayenneLppKind.colour,
  CayenneLppType.gps => CayenneLppKind.gps,
  CayenneLppType.switchInput => CayenneLppKind.switchInput,
  CayenneLppType.polyline => CayenneLppKind.polyline,
  _ => CayenneLppKind.unknown,
};

double _readNumber(Uint8List data, int offset, int size, bool signed) {
  var value = 0;
  for (var i = 0; i < size; i++) {
    value = (value << 8) | data[offset + i];
  }
  if (signed) {
    final signBit = 1 << (size * 8 - 1);
    if (value & signBit != 0) {
      value = value - (1 << (size * 8));
    }
  }
  return value.toDouble();
}

double _readSigned(Uint8List data, int offset, int size) =>
    _readNumber(data, offset, size, true);

/// The 16-byte key of a hashtag channel: the first 16 bytes of
/// `SHA256("#name")`, with the leading `#` part of [name].
///
/// Documented client convention, not firmware behaviour:
/// `docs/companion_protocol.md` "Channel Types" (hashtag channel `#test` has
/// key `9cd8fcf22a47333b591d96a2b848b73f`).
Uint8List hashtagChannelKey(String name) {
  if (!name.startsWith('#') || name.length < 2) {
    throw ArgumentError.value(name, 'name', 'must start with # and be named');
  }
  final digest = sha256.convert(utf8.encode(name)).bytes;
  return Uint8List.fromList(digest.sublist(0, 16));
}
