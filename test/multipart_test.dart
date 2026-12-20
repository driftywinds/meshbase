import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:meshbase/core/multipart.dart';
import 'package:meshcore_protocol/meshcore_protocol.dart';

void main() {
  void check(String text, int budget) {
    final parts = splitChatText(text, budget);
    expect(parts.length, greaterThan(1));
    final reconstructed = StringBuffer();
    for (var i = 0; i < parts.length; i++) {
      final header = '[${i + 1}/${parts.length}] ';
      expect(parts[i], startsWith(header));
      expect(utf8.encode(parts[i]).length, lessThanOrEqualTo(budget));
      expect(parts[i].length, greaterThan(header.length));
      reconstructed.write(parts[i].substring(header.length));
    }
    expect(reconstructed.toString(), text);
  }

  test('a single frame is unchanged right up to the UTF-8 limit', () {
    final text = '${"a" * (maxDirectTextBytes - 4)}🛰';
    expect(splitChatText(text, maxDirectTextBytes), [text]);
    check('$texté', maxDirectTextBytes);
  });
  test(
    'numbered frames preserve emoji, combining marks, spaces and newlines',
    () {
      for (final glyph in ['👩🏽‍🚀', 'e\u0301', '🇮🇳']) {
        final input = '${"x" * 150}$glyph  \n${"end " * 42}';
        check(input, maxDirectTextBytes);
        expect(
          splitChatText(input, maxDirectTextBytes)[1],
          startsWith('[2/3] $glyph'),
        );
      }
    },
  );
  test('channel name overhead and changing digit widths fit every frame', () {
    final budget = maxTextLength - utf8.encode('München: ').length;
    for (final length in [2, 9, 10, 99, 100]) {
      check('X' * (budget * length), budget);
    }
  });
  test('preserves whole words and mentions where possible', () {
    final input = '${"a" * 145} @[Jane Doe] hello world';
    final parts = splitChatText(input, maxDirectTextBytes);
    expect(parts.last, contains('@[Jane Doe]'));
    check(input, maxDirectTextBytes);
  });
  test('never emits an empty frame or splits an indivisible grapheme', () {
    expect(splitChatText('abcdef', 5), isEmpty);
    expect(splitChatText('e${"\u0301" * 100}', maxDirectTextBytes), isEmpty);
  });
}
