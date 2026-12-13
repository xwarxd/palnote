import 'package:flutter_test/flutter_test.dart';
import 'package:palnote/core/utils/date_utils.dart';
import 'package:palnote/data/models/recurrence.dart';

void main() {
  final start = DateTime(2026, 12, 14); // a Monday

  group('Recurrence.occursOn', () {
    test('one-off only on its date', () {
      const r = Recurrence();
      expect(r.occursOn(start, start), isTrue);
      expect(r.occursOn(start, DateTime(2026, 12, 15)), isFalse);
      expect(r.occursOn(start, DateTime(2026, 12, 13)), isFalse);
    });

    test('daily from the start date on', () {
      const r = Recurrence(type: RepeatType.daily);
      expect(r.occursOn(start, DateTime(2026, 12, 13)), isFalse);
      expect(r.occursOn(start, start), isTrue);
      expect(r.occursOn(start, DateTime(2027, 3, 1)), isTrue);
    });

    test('weekly on chosen weekdays', () {
      const r = Recurrence(type: RepeatType.weekly, weekdays: {1, 3, 5});
      expect(r.occursOn(start, DateTime(2026, 12, 14)), isTrue); // Mon
      expect(r.occursOn(start, DateTime(2026, 12, 15)), isFalse); // Tue
      expect(r.occursOn(start, DateTime(2026, 12, 16)), isTrue); // Wed
      expect(r.occursOn(start, DateTime(2026, 12, 20)), isFalse); // Sun
    });

    test('weekly without weekdays uses the start weekday', () {
      const r = Recurrence(type: RepeatType.weekly);
      expect(r.occursOn(start, DateTime(2026, 12, 21)), isTrue);
      expect(r.occursOn(start, DateTime(2026, 12, 22)), isFalse);
    });

    test('monthly clamps to the last day of short months', () {
      final jan31 = DateTime(2027, 1, 31);
      const r = Recurrence(type: RepeatType.monthly);
      expect(r.occursOn(jan31, DateTime(2027, 2, 28)), isTrue);
      expect(r.occursOn(jan31, DateTime(2027, 2, 27)), isFalse);
      expect(r.occursOn(jan31, DateTime(2027, 3, 31)), isTrue);
      expect(r.occursOn(jan31, DateTime(2027, 4, 30)), isTrue);
    });

    test('yearly, including 29 February', () {
      final leap = DateTime(2028, 2, 29);
      const r = Recurrence(type: RepeatType.yearly);
      expect(r.occursOn(leap, DateTime(2029, 2, 28)), isTrue);
      expect(r.occursOn(leap, DateTime(2032, 2, 29)), isTrue);
      expect(r.occursOn(leap, DateTime(2032, 2, 28)), isFalse);
    });

    test('end date is inclusive', () {
      final r = Recurrence(
        type: RepeatType.daily,
        endDate: DateTime(2026, 12, 16),
      );
      expect(r.occursOn(start, DateTime(2026, 12, 16)), isTrue);
      expect(r.occursOn(start, DateTime(2026, 12, 17)), isFalse);
    });
  });

  test('nextOccurrence', () {
    const weekly = Recurrence(type: RepeatType.weekly, weekdays: {5});
    expect(weekly.nextOccurrence(start, start), DateTime(2026, 12, 18));
    const once = Recurrence();
    expect(once.nextOccurrence(start, DateTime(2026, 12, 1)), start);
    expect(once.nextOccurrence(start, DateTime(2026, 12, 15)), isNull);
    final ended = Recurrence(
      type: RepeatType.daily,
      endDate: DateTime(2026, 12, 15),
    );
    expect(ended.nextOccurrence(start, DateTime(2026, 12, 20)), isNull);
  });

  test('describe', () {
    expect(const Recurrence().describe(start), 'Does not repeat');
    expect(
      const Recurrence(
        type: RepeatType.weekly,
        weekdays: {1, 2, 3, 4, 5},
      ).describe(start),
      'Every weekday',
    );
    expect(
      const Recurrence(
        type: RepeatType.weekly,
        weekdays: {6, 7},
      ).describe(start),
      'Every weekend',
    );
    expect(
      const Recurrence(
        type: RepeatType.weekly,
        weekdays: {1, 4},
      ).describe(start),
      'Every Mon, Thu',
    );
    expect(
      const Recurrence(type: RepeatType.monthly).describe(start),
      'Every month on day 14',
    );
  });

  test('JSON round trip and equality', () {
    final r = Recurrence(
      type: RepeatType.weekly,
      weekdays: const {2, 6},
      endDate: DateTime(2027, 1, 5),
    );
    final back = Recurrence.fromJson(r.toJson());
    expect(back, r);
    expect(back.hashCode, r.hashCode);
    expect(Recurrence.fromJson(null), const Recurrence());
    expect(Recurrence.fromJson({'type': 'bogus'}).type, RepeatType.none);
  });

  group('DateUtil', () {
    test('keys and parsing', () {
      expect(DateUtil.key(DateTime(2026, 3, 7)), '2026-03-07');
      expect(DateUtil.parseKey('2026-03-07'), DateTime(2026, 3, 7));
    });

    test('start of week', () {
      final wed = DateTime(2026, 12, 16);
      expect(DateUtil.startOfWeek(wed), DateTime(2026, 12, 14));
      expect(
        DateUtil.startOfWeek(wed, firstWeekday: DateTime.sunday),
        DateTime(2026, 12, 13),
      );
      expect(
        DateUtil.startOfWeek(wed, firstWeekday: DateTime.saturday),
        DateTime(2026, 12, 12),
      );
    });

    test('formatting', () {
      expect(DateUtil.formatMinutes(0), '12:00 AM');
      expect(DateUtil.formatMinutes(13 * 60 + 5), '1:05 PM');
      expect(DateUtil.formatMinutes(13 * 60 + 5, use24h: true), '13:05');
      expect(DateUtil.formatDuration(45), '45m');
      expect(DateUtil.formatDuration(90), '1h 30m');
      expect(DateUtil.formatDuration(120), '2h');
    });

    test('relative labels', () {
      final now = DateTime(2026, 12, 14, 10);
      expect(DateUtil.relativeLabel(DateTime(2026, 12, 14), now: now), 'Today');
      expect(
        DateUtil.relativeLabel(DateTime(2026, 12, 15), now: now),
        'Tomorrow',
      );
      expect(
        DateUtil.relativeLabel(DateTime(2026, 12, 13), now: now),
        'Yesterday',
      );
    });

    test('ordered weekdays', () {
      expect(DateUtil.orderedWeekdays(DateTime.sunday), [7, 1, 2, 3, 4, 5, 6]);
    });
  });

  group('intervals', () {
    final start = DateTime(2026, 12, 14); // Monday

    test('every other day and every 3 days', () {
      const two = Recurrence(type: RepeatType.daily, interval: 2);
      expect(two.occursOn(start, start), isTrue);
      expect(two.occursOn(start, DateTime(2026, 12, 15)), isFalse);
      expect(two.occursOn(start, DateTime(2026, 12, 16)), isTrue);
      // Across a month and year boundary.
      expect(two.occursOn(start, DateTime(2027, 1, 1)), isTrue);
      expect(two.describe(start), 'Every other day');
      const three = Recurrence(type: RepeatType.daily, interval: 3);
      expect(
        three.nextOccurrence(start, DateTime(2026, 12, 15)),
        DateTime(2026, 12, 17),
      );
      expect(three.describe(start), 'Every 3 days');
    });

    test('every other week on chosen days', () {
      const r = Recurrence(type: RepeatType.weekly, weekdays: {7}, interval: 2);
      expect(r.occursOn(start, DateTime(2026, 12, 20)), isTrue);
      expect(r.occursOn(start, DateTime(2026, 12, 27)), isFalse);
      expect(r.occursOn(start, DateTime(2027, 1, 3)), isTrue);
      expect(r.describe(start), 'Every other week on Sun');
    });

    test('monthly ignores the interval and json round trips', () {
      const m = Recurrence(type: RepeatType.monthly, interval: 4);
      expect(m.step, 1);
      expect(m.toJson().containsKey('interval'), isFalse);
      const d = Recurrence(type: RepeatType.daily, interval: 2);
      expect(Recurrence.fromJson(d.toJson()), d);
      expect(
        Recurrence.fromJson(const Recurrence(type: RepeatType.daily).toJson())
            .step,
        1,
      );
    });
  });
}
