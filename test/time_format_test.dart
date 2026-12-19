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

  group('formatAge', () {
    test('says just now inside a minute or for a future time', () {
      expect(
        formatAge(DateTime(2026, 12, 15, 14, 29, 40), now: now),
        'just now',
      );
      expect(formatAge(DateTime(2026, 12, 15, 14, 45), now: now), 'just now');
    });

    test('counts minutes, then hours, within the day', () {
      expect(formatAge(DateTime(2026, 12, 15, 14, 18), now: now), '12m ago');
      expect(formatAge(DateTime(2026, 12, 15, 11, 30), now: now), '3h ago');
    });

    test('falls back to the list timestamp across midnight', () {
      expect(formatAge(DateTime(2026, 12, 14, 20), now: now), 'Yesterday');
      expect(formatAge(DateTime(2026, 12, 8), now: now), '8 Dec');
    });
  });

  group('formatShortAge', () {
    test('drops the ago suffix for minutes and hours only', () {
      expect(formatShortAge(DateTime(2026, 12, 15, 14, 18), now: now), '12m');
      expect(formatShortAge(DateTime(2026, 12, 15, 11, 30), now: now), '3h');
      expect(
        formatShortAge(DateTime(2026, 12, 15, 14, 29, 40), now: now),
        'just now',
      );
      expect(formatShortAge(DateTime(2026, 12, 14, 20), now: now), '14 Dec');
      expect(formatShortAge(DateTime(2026, 12, 8), now: now), '8 Dec');
      expect(
        formatShortAge(DateTime(2025, 12, 19, 12, 9), now: now),
        '19 Dec 2025',
      );
      expect(formatShortAge(DateTime(2026, 11, 19, 12, 9), now: now), '19 Nov');
      expect(formatShortAge(DateTime(2026, 12, 10, 12, 9), now: now), '10 Dec');
    });
  });
}
