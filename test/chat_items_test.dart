import 'package:flutter_test/flutter_test.dart';
import 'package:meshbase/core/chat_items.dart';

void main() {
  test(
    'extract distinct literal items and skip unsafe or ambiguous candidates',
    () {
      expect(
        chatItems(
          'Check https://example.org/x. +1 (555) 555-0111 at -12.2500, 34.50; https://example.org/x',
        ),
        [
          (kind: ChatItemKind.link, text: 'https://example.org/x'),
          (kind: ChatItemKind.phone, text: '+1 (555) 555-0111'),
          (kind: ChatItemKind.coordinates, text: '-12.2500, 34.50'),
        ],
      );
      expect(
        chatItems('https://a@b.test 91.20, 12.50 2026-12-21 abc12345678b'),
        isEmpty,
      );
    },
  );
}
