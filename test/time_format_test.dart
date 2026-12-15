import 'package:flutter_test/flutter_test.dart';
import 'package:meshbase/core/chat_message.dart';

void main() {
  // Tuesday 15 December 2026, mid-afternoon.
  final now = DateTime(2026, 12, 15, 14, 30);

  group('formatDayLabel', () {
    test('names today and yesterday', () {
      expect(formatDayLabel(DateTime(2026, 12, 15, 0, 5), now: now), 'Today');
      expect(
        formatDayLabel(DateTime(2026, 12, 14, 23, 59), now: now),
        'Yesterday',
      );
    });

    test('gives the weekday and date, with the year only when it differs', () {
      expect(formatDayLabel(DateTime(2026, 12, 10), now: now), 'Thu 10 Dec');
      expect(formatDayLabel(DateTime(2025, 3, 2), now: now), 'Sun 2 Mar 2025');
    });
  });

  group('formatListTimestamp', () {
    test('shows the time for today', () {
      expect(
        formatListTimestamp(DateTime(2026, 12, 15, 9, 5), now: now),
        '09:05',
      );
    });

    test('shows Yesterday, then the weekday inside a week', () {
      expect(
        formatListTimestamp(DateTime(2026, 12, 14, 20), now: now),
        'Yesterday',
      );
      expect(formatListTimestamp(DateTime(2026, 12, 12, 8), now: now), 'Sat');
    });

    test('shows the date from a week on, with the year when it differs', () {
      expect(formatListTimestamp(DateTime(2026, 12, 8), now: now), '8 Dec');
      expect(
        formatListTimestamp(DateTime(2025, 11, 30), now: now),
        '30 Nov 2025',
      );
    });
  });

  test('isSameDay compares calendar dates, not instants', () {
    final early = DateTime(2026, 1, 1, 0, 1);
    final late = DateTime(2026, 1, 1, 23, 59);
    final nextDay = DateTime(2026, 1, 2, 0, 1);
    expect(isSameDay(early, late), isTrue);
    expect(isSameDay(late, nextDay), isFalse);
  });
}
