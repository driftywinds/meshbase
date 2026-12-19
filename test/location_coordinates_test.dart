import 'package:flutter_test/flutter_test.dart';
import 'package:meshbase/core/location/coordinates.dart';

void main() {
  test('coordinates are formatted to five decimals with a comma separator', () {
    expect(formatCoordinates(12.3456789, -77.123456), '12.34568, -77.12346');
    expect(formatCoordinates(0, 0), '0.00000, 0.00000');
    expect(formatCoordinates(-0.1, 0.007716), '-0.10000, 0.00772');
    expect(formatCoordinates(90, -180), '90.00000, -180.00000');
  });

  test('the formatted pair parses back to the same coordinates', () {
    final parsed = parseCoordinates('12.34568', '-77.12346');
    expect(parsed, isNotNull);
    expect(parsed!.latitude, closeTo(12.34568, 1e-9));
    expect(parsed.longitude, closeTo(-77.12346, 1e-9));
  });

  test(
    'manual coordinates accept both valid extremes and surrounding text',
    () {
      for (final (String lat, String lon) in <(String, String)>[
        ('-90', '-180'),
        ('90', '180'),
        ('  10.5 ', ' 20.25\t'),
      ]) {
        final parsed = parseCoordinates(lat, lon);
        expect(parsed, isNotNull, reason: 'should accept $lat, $lon');
      }
    },
  );

  test('manual coordinates reject out-of-range or non-finite values', () {
    for (final (String lat, String lon) in <(String, String)>[
      ('90.00001', '0'),
      ('-90.00001', '0'),
      ('0', '180.00001'),
      ('0', '-180.00001'),
      ('not-a-place', '20.25'),
      ('10.5', 'not-a-place'),
      ('', ''),
      ('NaN', '0'),
      ('Infinity', '0'),
      ('0', '-Infinity'),
    ]) {
      expect(
        parseCoordinates(lat, lon),
        isNull,
        reason: 'should reject $lat, $lon',
      );
    }
  });
}
