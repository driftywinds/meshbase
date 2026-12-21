import 'package:meshcore_protocol/meshcore_protocol.dart';

import '../../core/strings.dart';

/// Human-readable lines for decoded CayenneLPP telemetry. Scaling and kinds
/// come from the protocol decoder (`LPPDataHelpers.h`); this is presentation
/// only.
List<String> telemetryLines(List<CayenneLppEntry> entries) {
  return entries.map(_lineFor).toList();
}

String telemetryLabel(CayenneLppEntry entry) =>
    strings.telemetryFormatCh(entry.channel, _metric(entry)!.$1);

String telemetryValue(CayenneLppEntry entry) {
  final unit = _metric(entry)!.$2;
  return '${_number(entry.values.single)}${unit.isEmpty ? '' : ' $unit'}';
}

(String, String)? _metric(CayenneLppEntry entry) {
  switch (entry.kind) {
    case CayenneLppKind.temperature:
      return (strings.metricTemperature, '°C');
    case CayenneLppKind.relativeHumidity:
      return (strings.metricHumidity, '%');
    case CayenneLppKind.voltage:
      return (strings.metricVoltage, 'V');
    case CayenneLppKind.current:
      return (strings.metricCurrent, 'A');
    case CayenneLppKind.power:
      return (strings.metricPower, 'W');
    case CayenneLppKind.barometricPressure:
      return (strings.metricPressure, 'hPa');
    case CayenneLppKind.luminosity:
      return (strings.metricLuminosity, 'lx');
    case CayenneLppKind.altitude:
      return (strings.metricAltitude, 'm');
    case CayenneLppKind.distance:
      return (strings.metricDistance, 'm');
    case CayenneLppKind.energy:
      return (strings.metricEnergy, 'kWh');
    case CayenneLppKind.frequency:
      return (strings.metricFrequency, 'Hz');
    case CayenneLppKind.concentration:
      return (strings.metricConcentration, 'ppm');
    case CayenneLppKind.percentage:
      return (strings.metricPercentage, '%');
    case CayenneLppKind.direction:
      return (strings.metricDirection, '°');
    case CayenneLppKind.unixTime:
      return (strings.metricUnixTime, 's');
    case CayenneLppKind.genericSensor:
      return (strings.metricGeneric, '');
    case CayenneLppKind.analogInput:
      return (strings.metricAnalogInput, '');
    case CayenneLppKind.analogOutput:
      return (strings.metricAnalogOutput, '');
    case CayenneLppKind.digitalInput:
      return (strings.metricDigitalInput, '');
    case CayenneLppKind.digitalOutput:
      return (strings.metricDigitalOutput, '');
    case CayenneLppKind.presence:
      return (strings.metricPresence, '');
    case CayenneLppKind.switchInput:
      return (strings.metricSwitch, '');
    default:
      return null;
  }
}

String _lineFor(CayenneLppEntry entry) {
  final prefix = strings.telemetryFormatCh2(entry.channel);
  if (_metric(entry) != null)
    return '${telemetryLabel(entry)}: ${telemetryValue(entry)}';
  switch (entry.kind) {
    case CayenneLppKind.accelerometer:
      return strings.telemetryFormatAccelerometerXYZG(
        prefix,
        _number(entry.values[0]),
        _number(entry.values[1]),
        _number(entry.values[2]),
      );
    case CayenneLppKind.gyrometer:
      return strings.telemetryFormatGyrometerXYZS(
        prefix,
        _number(entry.values[0]),
        _number(entry.values[1]),
        _number(entry.values[2]),
      );
    case CayenneLppKind.colour:
      return strings.telemetryFormatColourRGB(
        prefix,
        entry.values[0].round(),
        entry.values[1].round(),
        entry.values[2].round(),
      );
    case CayenneLppKind.gps:
      return strings.telemetryFormatGpsM(
        prefix,
        entry.values[0].toStringAsFixed(5),
        entry.values[1].toStringAsFixed(5),
        _number(entry.values[2]),
      );
    case CayenneLppKind.polyline:
      final coords = entry.values;
      final pairs = [
        for (var i = 0; i < coords.length; i += 2)
          '${coords[i].toStringAsFixed(4)}, ${coords[i + 1].toStringAsFixed(4)}',
      ];
      return strings.telemetryFormatPolylinePoints(
        prefix,
        pairs.length,
        pairs.join('\n'),
      );
    case CayenneLppKind.unknown:
      final hex = entry.raw
          .map((int b) => b.toRadixString(16).padLeft(2, '0'))
          .join();
      return strings.telemetryFormatType0x(
        prefix,
        entry.type.toRadixString(16),
        hex,
      );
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
