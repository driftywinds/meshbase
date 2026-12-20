import 'dart:typed_data';

import 'package:meshcore_protocol/meshcore_protocol.dart';
import 'package:test/test.dart';

void main() {
  group('hashtagChannelKey', () {
    test('matches the documented #test key', () {
      // docs/companion_protocol.md "Channel Types": #test has key
      // 9cd8fcf22a47333b591d96a2b848b73f.
      expect(
        hashtagChannelKey('#test')
            .map((int b) => b.toRadixString(16).padLeft(2, '0'))
            .join(),
        '9cd8fcf22a47333b591d96a2b848b73f',
      );
    });

    test('rejects a name without a leading hash', () {
      expect(() => hashtagChannelKey('test'), throwsArgumentError);
    });
  });

  group('parseCayenneLpp', () {
    test('decodes temperature, voltage and humidity on separate channels', () {
      final bytes = Uint8List.fromList(<int>[
        1, CayenneLppType.temperature, 0x02, 0x26, // 55.0 °C
        2, CayenneLppType.relativeHumidity, 0x02, 0xBC, // 70.0 %
        3, CayenneLppType.voltage, 0x0C, 0x0E, // 30.86 V
      ]);
      final entries = parseCayenneLpp(bytes);
      expect(entries, hasLength(3));
      expect(entries[0].kind, CayenneLppKind.temperature);
      expect(entries[0].values.single, closeTo(55.0, 0.001));
      expect(entries[1].kind, CayenneLppKind.relativeHumidity);
      expect(entries[1].values.single, closeTo(70.0, 0.001));
      expect(entries[2].kind, CayenneLppKind.voltage);
      expect(entries[2].values.single, closeTo(30.86, 0.001));
    });

    test('decodes a negative temperature', () {
      final bytes = Uint8List.fromList(<int>[
        1, CayenneLppType.temperature, 0xFF, 0xCE, // -50 / 10
      ]);
      expect(parseCayenneLpp(bytes).single.values.single, closeTo(-5.0, 0.001));
    });

    test('decodes GPS lat, lon and altitude with their own scales', () {
      // LPPWriter::writeGPS: lat/lon x10000, altitude x100, big-endian 3-byte
      // signed fields.
      int three(int value) => value & 0xFFFFFF;
      final lat = three((52.1234 * 10000).round());
      final lon = three((4.1234 * 10000).round());
      final alt = three((12.34 * 100).round());
      final bytes = Uint8List.fromList(<int>[
        1,
        CayenneLppType.gps,
        (lat >> 16) & 0xFF,
        (lat >> 8) & 0xFF,
        lat & 0xFF,
        (lon >> 16) & 0xFF,
        (lon >> 8) & 0xFF,
        lon & 0xFF,
        (alt >> 16) & 0xFF,
        (alt >> 8) & 0xFF,
        alt & 0xFF,
      ]);
      final entry = parseCayenneLpp(bytes).single;
      expect(entry.kind, CayenneLppKind.gps);
      expect(entry.values[0], closeTo(52.1234, 0.0001));
      expect(entry.values[1], closeTo(4.1234, 0.0001));
      expect(entry.values[2], closeTo(12.34, 0.01));
    });

    test('accepts GPS exactly on the geographic bounds', () {
      // CayenneLPP GPS fields are signed degrees x 10000; the app's own
      // geographic range [-90, 90] / [-180, 180] is inclusive.
      List<int> gps(int lat, int lon) => <int>[
        1,
        CayenneLppType.gps,
        (lat >> 16) & 0xFF,
        (lat >> 8) & 0xFF,
        lat & 0xFF,
        (lon >> 16) & 0xFF,
        (lon >> 8) & 0xFF,
        lon & 0xFF,
        0,
        0,
        0,
      ];
      for (final (lat, lon) in <(int, int)>[
        (900000, 1800000),
        (-900000, -1800000),
        (900000, -1800000),
        (-900000, 1800000),
      ]) {
        final entry = parseCayenneLpp(Uint8List.fromList(gps(lat, lon))).single;
        expect(entry.kind, CayenneLppKind.gps);
        expect(entry.values[0], lat / 10000, reason: 'lat $lat');
        expect(entry.values[1], lon / 10000, reason: 'lon $lon');
      }
    });

    test('refuses GPS one step beyond the geographic bounds', () {
      // Smallest 24-bit steps past the inclusive bounds: lat 90.0001,
      // -90.0001; lon 180.0001, -180.0001.
      List<int> gps(int lat, int lon) => <int>[
        1,
        CayenneLppType.gps,
        (lat >> 16) & 0xFF,
        (lat >> 8) & 0xFF,
        lat & 0xFF,
        (lon >> 16) & 0xFF,
        (lon >> 8) & 0xFF,
        lon & 0xFF,
        0,
        0,
        0,
      ];
      for (final (lat, lon) in <(int, int)>[
        (900001, 0),
        (-900001, 0),
        (0, 1800001),
        (0, -1800001),
      ]) {
        expect(
          () => parseCayenneLpp(Uint8List.fromList(gps(lat, lon))),
          throwsA(
            isA<FormatException>().having(
              (e) => e.message,
              'message',
              contains('out of range'),
            ),
          ),
          reason: 'lat $lat, lon $lon',
        );
      }
    });

    test('refuses a GPS entry outside geographic bounds', () {
      // The exact frame from review-security-protocol.md: three signed 24-bit
      // fields that LPPDataHelpers.h:277-289 would encode without bounds and
      // readGPS (:195-200) would return as lat/lon -838.8608.
      final bytes = Uint8List.fromList(<int>[
        1,
        CayenneLppType.gps,
        0x80,
        0x00,
        0x00,
        0x80,
        0x00,
        0x00,
        0x7F,
        0xFF,
        0xFF,
      ]);
      expect(() => parseCayenneLpp(bytes), throwsFormatException);
    });

    test('stops at channel 0 and reads multiple entries', () {
      final bytes = Uint8List.fromList(<int>[
        1,
        CayenneLppType.presence,
        1,
        0,
        1,
        CayenneLppType.temperature,
        0x00,
        0x0A,
      ]);
      final entries = parseCayenneLpp(bytes);
      expect(entries, hasLength(1));
      expect(entries.single.kind, CayenneLppKind.presence);
      expect(entries.single.values.single, 1);
    });

    test('refuses a truncated entry instead of guessing', () {
      final bytes = Uint8List.fromList(<int>[
        1,
        CayenneLppType.temperature,
        0x02,
      ]);
      expect(() => parseCayenneLpp(bytes), throwsFormatException);
    });

    // MeshCore companion-v1.19.0 platformio.ini pins electroniccats/CayenneLPP
    // 1.6.1. CayenneLPPPolyline.cpp: size includes the header, code 228
    // scales by 2. DeltaCoord packs signed latitude low, longitude high.
    test('polyline deltas preserve signs, scale and the next field', () {
      final data = Uint8List.fromList([
        1,
        240,
        10,
        228,
        0xff,
        0xff,
        0xff,
        0,
        0,
        1,
        0x1f,
        0xf1,
        1,
        103,
        0xff,
        0xce,
      ]);
      final entries = parseCayenneLpp(data);
      expect(entries.first.values, [
        -0.0002,
        0.0002,
        -0.0004,
        0.0004,
        -0.0002,
        0.0002,
      ]);
      expect(entries.last.values, [-5.0]);
      data[3] = 2;
      expect(parseCayenneLpp(data).first.values, entries.first.values);
    });
    test('polyline rejects invalid size, factor and out-of-range latitude', () {
      for (final body in [
        <int>[],
        [7, 1, 0, 0, 0, 0, 0, 0],
        [9, 1, 0, 0, 0, 0, 0, 0],
        [8, 0, 0, 0, 0, 0, 0, 0],
        [8, 224, 0, 0, 0, 0, 0, 0],
        [8, 239, 0, 0, 91, 0, 0, 0],
      ]) {
        expect(
          () => parseCayenneLpp(Uint8List.fromList([1, 240, ...body])),
          throwsFormatException,
        );
      }
    });
    test('refuses empty polyline entries', () {
      final bytes = Uint8List.fromList(<int>[1, CayenneLppType.polyline, 0]);
      expect(() => parseCayenneLpp(bytes), throwsFormatException);
    });

    test('keeps an unknown type as one byte, matching the firmware reader', () {
      final bytes = Uint8List.fromList(<int>[1, 0x7F, 0xAB]);
      final entry = parseCayenneLpp(bytes).single;
      expect(entry.kind, CayenneLppKind.unknown);
      expect(entry.raw, <int>[0xAB]);
    });
  });
}
