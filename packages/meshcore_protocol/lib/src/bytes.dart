import 'dart:convert';
import 'dart:typed_data';

import 'frame.dart';

/// Reads fields out of a frame using the catalogue's byte offsets, where
/// byte 0 is the packet type. Every read is bounds-checked: a short frame
/// throws [FormatException] instead of returning zeros or stale bytes.
class DocBytes {
  DocBytes(Frame frame) : _bytes = frame.encode();

  final Uint8List _bytes;

  int get length => _bytes.length;

  void _require(int offset, int count) {
    if (offset < 0 || count < 0 || offset + count > _bytes.length) {
      throw FormatException(
        'packet of ${_bytes.length} bytes is too short at offset $offset '
        '(needs $count bytes)',
      );
    }
  }

  int u8(int offset) {
    _require(offset, 1);
    return _bytes[offset];
  }

  int i8(int offset) {
    final value = u8(offset);
    return value >= 128 ? value - 256 : value;
  }

  int u16(int offset) {
    _require(offset, 2);
    return _bytes[offset] | (_bytes[offset + 1] << 8);
  }

  int i16(int offset) {
    final value = u16(offset);
    return value >= 0x8000 ? value - 0x10000 : value;
  }

  int u32(int offset) {
    _require(offset, 4);
    return _bytes[offset] |
        (_bytes[offset + 1] << 8) |
        (_bytes[offset + 2] << 16) |
        (_bytes[offset + 3] << 24);
  }

  int i32(int offset) {
    final value = u32(offset);
    return value >= 0x80000000 ? value - 0x100000000 : value;
  }

  Uint8List bytes(int offset, int count) {
    _require(offset, count);
    return Uint8List.fromList(_bytes.sublist(offset, offset + count));
  }

  /// The rest of the frame as UTF-8 text.
  String utf8(int offset) {
    _require(offset, 0);
    return utf8Decode(Uint8List.sublistView(_bytes, offset));
  }

  /// A fixed-size UTF-8 field, NUL-terminated/padded.
  String paddedUtf8(int offset, int count) {
    final raw = bytes(offset, count);
    final end = raw.indexOf(0);
    return utf8Decode(
      Uint8List.sublistView(raw, 0, end == -1 ? raw.length : end),
    );
  }
}

/// Decodes UTF-8, replacing malformed sequences rather than throwing: radio
/// names are copied on a code-point boundary by the firmware, but a peer on
/// the mesh can send anything.
String utf8Decode(Uint8List bytes) =>
    const Utf8Decoder(allowMalformed: true).convert(bytes);

String utf8String(List<int> bytes) =>
    const Utf8Decoder(allowMalformed: true).convert(bytes);
