import 'package:meshcore_protocol/meshcore_protocol.dart';

/// Human-readable lines for decoded CayenneLPP telemetry. Scaling and kinds
/// come from the protocol decoder (`LPPDataHelpers.h`); this is presentation
/// only.
List<String> telemetryLines(List<CayenneLppEntry> entries) {
  return entries.map(_lineFor).toList();
}

String _lineFor(CayenneLppEntry entry) {
  final prefix = 'ch ${entry.channel}';
  String one(String name, String unit) =>
      '$prefix $name: ${_number(entry.values.single)}${unit.isEmpty ? '' : ' $unit'}';

  switch (entry.kind) {
    case CayenneLppKind.temperature:
      return one('temperature', '°C');
    case CayenneLppKind.relativeHumidity:
      return one('humidity', '%');
    case CayenneLppKind.voltage:
      return one('voltage', 'V');
    case CayenneLppKind.current:
      return one('current', 'A');
    case CayenneLppKind.power:
      return one('power', 'W');
    case CayenneLppKind.barometricPressure:
      return one('pressure', 'hPa');
    case CayenneLppKind.luminosity:
      return one('luminosity', 'lx');
    case CayenneLppKind.altitude:
      return one('altitude', 'm');
    case CayenneLppKind.distance:
      return one('distance', 'm');
    case CayenneLppKind.energy:
      return one('energy', 'kWh');
    case CayenneLppKind.frequency:
      return one('frequency', 'Hz');
    case CayenneLppKind.concentration:
      return one('concentration', 'ppm');
    case CayenneLppKind.percentage:
      return one('percentage', '%');
    case CayenneLppKind.direction:
      return one('direction', '°');
    case CayenneLppKind.unixTime:
      return one('unix time', 's');
    case CayenneLppKind.genericSensor:
      return one('generic', '');
    case CayenneLppKind.analogInput:
      return one('analog input', '');
    case CayenneLppKind.analogOutput:
      return one('analog output', '');
    case CayenneLppKind.digitalInput:
      return one('digital input', '');
    case CayenneLppKind.digitalOutput:
      return one('digital output', '');
    case CayenneLppKind.presence:
      return one('presence', '');
    case CayenneLppKind.switchInput:
      return one('switch', '');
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
      return '$prefix polyline: ${coords.length ~/ 2} points\n' +
          [
            for (var i = 0; i < coords.length; i += 2)
              '${coords[i].toStringAsFixed(4)}, ${coords[i + 1].toStringAsFixed(4)}',
          ].join('\n');
    case CayenneLppKind.unknown:
      final hex = entry.raw
          .map((int b) => b.toRadixString(16).padLeft(2, '0'))
          .join();
      return '$prefix type 0x${entry.type.toRadixString(16)}: $hex';
  }
}

String _number(double value) {
  if (value == value.roundToDouble()) return value.toStringAsFixed(0);
  final fixed = value.toStringAsFixed(2);
  return fixed
      .replaceFirst(RegExp(r'0+$'), '')
      .replaceFirst(RegExp(r'\.$'), '');
}
