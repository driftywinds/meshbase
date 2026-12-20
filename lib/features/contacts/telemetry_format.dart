import 'package:meshcore_protocol/meshcore_protocol.dart';

/// Human-readable lines for decoded CayenneLPP telemetry. Scaling and kinds
/// come from the protocol decoder (`LPPDataHelpers.h`); this is presentation
/// only.
List<String> telemetryLines(List<CayenneLppEntry> entries) {
  return entries.map(_lineFor).toList();
}

String telemetryLabel(CayenneLppEntry entry) =>
    'ch ${entry.channel} ${_metric(entry)!.$1}';

String telemetryValue(CayenneLppEntry entry) {
  final unit = _metric(entry)!.$2;
  return '${_number(entry.values.single)}${unit.isEmpty ? '' : ' $unit'}';
}

(String, String)? _metric(CayenneLppEntry entry) {
  switch (entry.kind) {
    case CayenneLppKind.temperature:
      return ('temperature', '°C');
    case CayenneLppKind.relativeHumidity:
      return ('humidity', '%');
    case CayenneLppKind.voltage:
      return ('voltage', 'V');
    case CayenneLppKind.current:
      return ('current', 'A');
    case CayenneLppKind.power:
      return ('power', 'W');
    case CayenneLppKind.barometricPressure:
      return ('pressure', 'hPa');
    case CayenneLppKind.luminosity:
      return ('luminosity', 'lx');
    case CayenneLppKind.altitude:
      return ('altitude', 'm');
    case CayenneLppKind.distance:
      return ('distance', 'm');
    case CayenneLppKind.energy:
      return ('energy', 'kWh');
    case CayenneLppKind.frequency:
      return ('frequency', 'Hz');
    case CayenneLppKind.concentration:
      return ('concentration', 'ppm');
    case CayenneLppKind.percentage:
      return ('percentage', '%');
    case CayenneLppKind.direction:
      return ('direction', '°');
    case CayenneLppKind.unixTime:
      return ('unix time', 's');
    case CayenneLppKind.genericSensor:
      return ('generic', '');
    case CayenneLppKind.analogInput:
      return ('analog input', '');
    case CayenneLppKind.analogOutput:
      return ('analog output', '');
    case CayenneLppKind.digitalInput:
      return ('digital input', '');
    case CayenneLppKind.digitalOutput:
      return ('digital output', '');
    case CayenneLppKind.presence:
      return ('presence', '');
    case CayenneLppKind.switchInput:
      return ('switch', '');
    default:
      return null;
  }
}

String _lineFor(CayenneLppEntry entry) {
  final prefix = 'ch ${entry.channel}';
  if (_metric(entry) != null)
    return '${telemetryLabel(entry)}: ${telemetryValue(entry)}';
  switch (entry.kind) {
    case CayenneLppKind.accelerometer:
      return '$prefix accelerometer: '
          'x ${_number(entry.values[0])} y ${_number(entry.values[1])} '
          'z ${_number(entry.values[2])} g';
    case CayenneLppKind.gyrometer:
      return '$prefix gyrometer: '
          'x ${_number(entry.values[0])} y ${_number(entry.values[1])} '
          'z ${_number(entry.values[2])} °/s';
    case CayenneLppKind.colour:
      return '$prefix colour: r ${entry.values[0].round()} '
          'g ${entry.values[1].round()} b ${entry.values[2].round()}';
    case CayenneLppKind.gps:
      return '$prefix gps: ${entry.values[0].toStringAsFixed(5)}, '
          '${entry.values[1].toStringAsFixed(5)}, '
          '${_number(entry.values[2])} m';
    case CayenneLppKind.polyline:
      final coords = entry.values;
      final pairs = [
        for (var i = 0; i < coords.length; i += 2)
          '${coords[i].toStringAsFixed(4)}, ${coords[i + 1].toStringAsFixed(4)}',
      ];
      return '$prefix polyline: ${pairs.length} points\n${pairs.join('\n')}';
    case CayenneLppKind.unknown:
      final hex = entry.raw
          .map((int b) => b.toRadixString(16).padLeft(2, '0'))
          .join();
      return '$prefix type 0x${entry.type.toRadixString(16)}: $hex';
    default:
      throw StateError('Missing telemetry metric');
  }
}

String _number(double value) {
  if (value == value.roundToDouble()) return value.toStringAsFixed(0);
  final fixed = value.toStringAsFixed(2);
  return fixed
      .replaceFirst(RegExp(r'0+$'), '')
      .replaceFirst(RegExp(r'\.$'), '');
}
