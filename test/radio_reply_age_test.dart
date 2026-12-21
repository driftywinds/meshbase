import 'package:flutter_test/flutter_test.dart';
import 'package:meshbase/features/tools/insights_page.dart';

void main() {
  test('a clock change cannot make a future radio response look recent', () {
    final now = DateTime(2026, 1, 21, 12);
    expect(radioReplyAge(null, now), isNull);
    expect(radioReplyAge(now, now), 'just now');
    expect(
      radioReplyAge(now.subtract(const Duration(minutes: 7)), now),
      '7m ago',
    );
    expect(
      radioReplyAge(now.add(const Duration(minutes: 7)), now),
      'Time unavailable. Check the phone clock.',
    );
  });
}
