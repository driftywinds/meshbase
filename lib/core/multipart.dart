import 'dart:convert';

import 'package:material_ui/material_ui.dart';

/// Ordinary chat frames with the human-readable indicators recommended in
/// meshcore-dev/MeshCore docs/companion_protocol.md (companion-v1.19.0,
/// Message Handling). No extra radio fields or receiver support are required.
/// [budget] already accounts for the thread's BLE or channel overhead.
/// Returns an empty list if even one grapheme cannot fit with its indicator.
List<String> splitChatText(String text, int budget) {
  if (text.isEmpty || budget <= 0) return const [];
  if (utf8.encode(text).length <= budget) return [text];

  // Keep words and local mention tokens intact where possible. Whitespace
  // belongs to the message, including newlines at a frame boundary.
  final tokens = RegExp(r'@\[[^\]\r\n]+\]|\S+|\s+');
  var digits = 1;
  while (true) {
    final parts = <String>[];
    final buffer = StringBuffer();
    int capacity() => budget - '[${parts.length + 1}/] '.length - digits;
    var remaining = capacity();
    void flush() {
      if (buffer.isEmpty) return;
      parts.add(buffer.toString());
      buffer.clear();
      remaining = capacity();
    }

    for (final match in tokens.allMatches(text)) {
      final token = match[0]!;
      final length = utf8.encode(token).length;
      if (length > remaining && length <= capacity()) flush();
      if (length <= remaining) {
        buffer.write(token);
        remaining -= length;
        continue;
      }
      for (final glyph in token.characters) {
        final bytes = utf8.encode(glyph).length;
        if (bytes > remaining) flush();
        if (bytes > remaining) return const [];
        buffer.write(glyph);
        remaining -= bytes;
      }
    }
    flush();
    // Growing from nine to ten parts changes the overhead of *every* part.
    final actualDigits = parts.length.toString().length;
    if (actualDigits <= digits) {
      return [
        for (var i = 0; i < parts.length; i++)
          '[${i + 1}/${parts.length}] ${parts[i]}',
      ];
    }
    digits = actualDigits;
  }
}
