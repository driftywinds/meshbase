import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:meshbase/core/font_validation.dart';

// Minimal directory fixtures exercise the preflight without bundling fonts.
Uint8List fixture({bool cff = false}) {
  final tables = <String, ByteData>{
    'head': ByteData(54)
      ..setUint32(12, 0x5f0f3cf5)
      ..setUint16(18, 1000),
    'maxp': ByteData(32)
      ..setUint32(0, cff ? 0x5000 : 0x10000)
      ..setUint16(4, 128),
    'name': ByteData(12)..setUint16(2, 1),
    'hhea': ByteData(36)..setUint16(34, 1),
    'hmtx': ByteData(258),
    if (cff)
      'CFF ': ByteData(16)..setUint8(0, 1)
    else ...{
      'glyf': ByteData(16),
      'loca': ByteData(258)..setUint16(256, 8),
    },
    'cmap': ByteData(44)
      ..setUint16(2, 1)
      ..setUint16(4, 3)
      ..setUint16(6, cff ? 10 : 1)
      ..setUint32(8, 12),
  };
  final map = tables['cmap']!;
  if (cff) {
    map
      ..setUint16(12, 12)
      ..setUint32(16, 28)
      ..setUint32(24, 1)
      ..setUint32(28, 32)
      ..setUint32(32, 126)
      ..setUint32(36, 1);
  } else {
    map
      ..setUint16(12, 4)
      ..setUint16(14, 32)
      ..setUint16(18, 4)
      ..setUint16(26, 126)
      ..setUint16(28, 65535)
      ..setUint16(32, 32)
      ..setUint16(34, 65535)
      ..setUint16(38, 1);
  }
  final font = ByteData(1024)
    ..setUint32(0, cff ? 0x4f54544f : 0x10000)
    ..setUint16(4, tables.length);
  final bytes = font.buffer.asUint8List();
  var p = 12, offset = p + 16 * tables.length;
  tables.forEach((tag, data) {
    bytes.setAll(p, tag.codeUnits);
    font
      ..setUint32(p + 8, offset)
      ..setUint32(p + 12, data.lengthInBytes);
    bytes.setAll(offset, data.buffer.asUint8List());
    offset += (data.lengthInBytes + 3) & ~3;
    p += 16;
  });
  return Uint8List.sublistView(bytes, 0, offset);
}

void main() {
  test('accepts ordinary coverage from TTF and OTF Unicode maps', () {
    expect(isTextFont(fixture()), isTrue);
    expect(isTextFont(fixture(cff: true)), isTrue);
  });
  test('rejects emoji, oversized, overlapping, truncated and invalid table offsets', () {
    expect(isTextFont(File('assets/JoyPixels.ttf').readAsBytesSync()), isFalse);
    expect(isTextFont(Uint8List(maxFontBytes + 1)), isFalse);
    final bytes = fixture();
    for (var n = 0; n < bytes.length; n++) {
      expect(isTextFont(Uint8List.sublistView(bytes, 0, n)), isFalse);
    }
    final d = ByteData.sublistView(bytes);
    d.setUint32(36, d.getUint32(20));
    expect(isTextFont(bytes), isFalse);
    d.setUint32(36, 0xffffffff);
    expect(isTextFont(bytes), isFalse);
  });
  test(
    'rejects missing text coverage, missing glyphs and malformed ranges',
    () {
      for (final cff in [true, false]) {
        final bytes = fixture(cff: cff);
        final d = ByteData.sublistView(bytes);
        final map = d.getUint32(20 + 16 * (d.getUint16(4) - 1));
        if (cff) {
          d.setUint32(map + 28, 48);
        } else {
          d.setUint16(map + 32, 48);
        }
        expect(isTextFont(bytes), isFalse);
        if (cff) {
          d
            ..setUint32(map + 28, 32)
            ..setUint32(map + 36, 0);
        } else {
          d
            ..setUint16(map + 32, 32)
            ..setUint16(map + 40, 0xfffe);
        }
        expect(isTextFont(bytes), isFalse);
      }
    },
  );
}
