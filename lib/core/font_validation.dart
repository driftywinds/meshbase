import 'dart:typed_data';

const maxFontBytes = 16 * 1024 * 1024;

/// Bounded text-font preflight, not an outline decoder. The platform loader
/// still has to accept the font. Layouts follow the OpenType specification:
/// https://learn.microsoft.com/en-us/typography/opentype/spec/otff
/// https://learn.microsoft.com/en-us/typography/opentype/spec/cmap
bool isTextFont(Uint8List bytes) {
  if (bytes.length > maxFontBytes || bytes.length < 12) return false;
  try {
    final data = ByteData.sublistView(bytes);
    final cff = data.getUint32(0) == 0x4f54544f; // OTTO
    if (!cff && data.getUint32(0) != 0x10000) return false;
    final count = data.getUint16(4);
    if (count > 256) return false;
    final tables = <String, ByteData>{};
    for (var i = 0; i < count; i++) {
      final p = 12 + i * 16;
      final tag = String.fromCharCodes(bytes, p, p + 4);
      final offset = data.getUint32(p + 8), size = data.getUint32(p + 12);
      if (tables.containsKey(tag) ||
          const {
            'COLR',
            'CPAL',
            'CBDT',
            'CBLC',
            'sbix',
            'SVG ',
          }.contains(tag) ||
          offset < 12 + count * 16 ||
          offset % 4 != 0 ||
          size > bytes.length - offset)
        return false;
      final table = ByteData.sublistView(bytes, offset, offset + size);
      for (final other in tables.values) {
        if (table.offsetInBytes < other.offsetInBytes + other.lengthInBytes &&
            other.offsetInBytes < table.offsetInBytes + size)
          return false;
      }
      tables[tag] = table;
    }
    final head = tables['head'],
        maxp = tables['maxp'],
        hhea = tables['hhea'],
        cmap = tables['cmap'];
    if (head == null ||
        head.lengthInBytes < 54 ||
        head.getUint32(12) != 0x5f0f3cf5 ||
        head.getUint16(18) < 16 ||
        head.getUint16(18) > 16384 ||
        maxp == null ||
        hhea == null ||
        cmap == null ||
        !tables.containsKey('name'))
      return false;
    final glyphs = maxp.getUint16(4), metrics = hhea.getUint16(34);
    if (metrics < 1 ||
        metrics > glyphs ||
        (tables['hmtx']?.lengthInBytes ?? 0) < (metrics + glyphs) * 2)
      return false;
    if (cff) {
      final outlines = tables['CFF '] ?? tables['CFF2'];
      if (outlines == null ||
          outlines.lengthInBytes < 4 ||
          outlines.getUint8(0) != (tables.containsKey('CFF ') ? 1 : 2))
        return false;
    } else {
      final loca = tables['loca'], glyf = tables['glyf'];
      final format = head.getUint16(50);
      if (loca == null || glyf == null || format > 1) return false;
      var last = 0;
      for (var i = 0; i <= glyphs; i++) {
        final end = format == 0
            ? loca.getUint16(i * 2) * 2
            : loca.getUint32(i * 4);
        if (end < last || end > glyf.lengthInBytes) return false;
        last = end;
      }
      if (last == 0) return false;
    }
    if (cmap.getUint16(0) != 0) return false;
    final encodings = cmap.getUint16(2);
    if (encodings > 32) return false;
    var accepted = false;
    final seen = <int>{};
    for (var i = 0; i < encodings; i++) {
      final p = 4 + i * 8, offset = cmap.getUint32(p + 4);
      if (offset < 4 + encodings * 8 || offset + 2 > cmap.lengthInBytes)
        return false;
      final platform = cmap.getUint16(p), encoding = cmap.getUint16(p + 2);
      if (platform != 0 &&
          !(platform == 3 && (encoding == 1 || encoding == 10)))
        continue;
      if (!seen.add(offset)) continue;
      final format = cmap.getUint16(offset);
      if (format != 4 && format != 12) continue;
      final size = format == 4
          ? cmap.getUint16(offset + 2)
          : cmap.getUint32(offset + 4);
      if (!_coversText(
        ByteData.sublistView(cmap, offset, offset + size),
        glyphs,
        format,
      ))
        return false;
      accepted = true;
    }
    return accepted;
  } on RangeError {
    // Checked views keep every read inside the containing table.
    return false;
  }
}

bool _coversText(ByteData map, int glyphs, int format) {
  const requiredText =
      ' 0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz';
  final bmp = format == 4;
  final n = bmp ? map.getUint16(6) ~/ 2 : map.getUint32(12);
  if (n < 1 || n > 65536 || map.lengthInBytes < 16 + n * (bmp ? 8 : 12))
    return false;
  var previous = -1, index = 0;
  for (var i = 0; i < n; i++) {
    final p = bmp ? 14 + i * 2 : 16 + i * 12;
    final start = bmp ? map.getUint16(p + 2 + 2 * n) : map.getUint32(p);
    final end = bmp ? map.getUint16(p) : map.getUint32(p + 4);
    if (start <= previous || end < start || end > 0x10ffff) return false;
    previous = end;
    final range = p + 2 + 6 * n;
    final offset = bmp ? map.getUint16(range) : 0;
    if (offset != 0 &&
        (offset.isOdd ||
            range + offset < 16 + 8 * n ||
            range + offset + 2 * (end - start + 1) > map.lengthInBytes))
      return false;
    while (index < requiredText.length &&
        requiredText.codeUnitAt(index) <= end) {
      final code = requiredText.codeUnitAt(index++);
      if (code < start) return false;
      int id;
      if (bmp) {
        final base = offset == 0
            ? code
            : map.getUint16(range + offset + 2 * (code - start));
        if (base == 0) return false;
        id = (base + map.getInt16(p + 2 + 4 * n)) & 0xffff;
      } else {
        id = map.getUint32(p + 8) + code - start;
      }
      if (id == 0 || id >= glyphs) return false;
    }
  }
  return index == requiredText.length && (!bmp || previous == 0xffff);
}
