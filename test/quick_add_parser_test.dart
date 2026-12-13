import 'package:flutter_test/flutter_test.dart';
import 'package:palnote/services/quick_add_parser.dart';

void main() {
  // Monday 14 Dec 2026.
  final now = DateTime(2026, 12, 14, 9);
  QuickAddResult p(String s) => QuickAddParser.parse(s, now: now);

  test('plain title', () {
    final r = p('Buy milk');
    expect(r.title, 'Buy milk');
    expect(r.date, isNull);
    expect(r.startMinutes, isNull);
  });

  test('everything at once', () {
    final r = p('Gym tomorrow at 6pm for 1h !high #health');
    expect(r.title, 'Gym');
    expect(r.date, DateTime(2026, 12, 15));
    expect(r.startMinutes, 18 * 60);
    expect(r.durationMinutes, 60);
    expect(r.priority, 2);
    expect(r.categoryName, 'health');
  });

  test('times', () {
    expect(p('Call at 6:30 pm').startMinutes, 18 * 60 + 30);
    expect(p('Call 7am').startMinutes, 7 * 60);
    expect(p('Call 12am').startMinutes, 0);
    expect(p('Lunch 12pm').startMinutes, 12 * 60);
    expect(p('Meeting at 14:15').startMinutes, 14 * 60 + 15);
    expect(p('Meeting at 9').startMinutes, 9 * 60);
    expect(p('Standup 09:45').startMinutes, 9 * 60 + 45);
    expect(p('Party tonight').startMinutes, 20 * 60);
    expect(p('Party tonight at 9pm').startMinutes, 21 * 60);
  });

  test('dates', () {
    expect(p('x today').date, DateTime(2026, 12, 14));
    expect(p('x in 3 days').date, DateTime(2026, 12, 17));
    expect(p('x friday').date, DateTime(2026, 12, 18));
    expect(p('x on wed').date, DateTime(2026, 12, 16));
    // Same weekday as today means today; "next" means a week later.
    expect(p('x monday').date, DateTime(2026, 12, 14));
    expect(p('x next monday').date, DateTime(2026, 12, 21));
  });

  test('durations and priorities', () {
    expect(p('Walk for 30m').durationMinutes, 30);
    expect(p('Walk for 1.5 hours').durationMinutes, 90);
    expect(p('Walk for 45 min').durationMinutes, 45);
    expect(p('Pay bill !!!').priority, 2);
    expect(p('Pay bill !!').priority, 1);
    expect(p('Pay bill !low').priority, 0);
  });

  test('numbers in titles are kept', () {
    final r = p('Read 20 pages');
    expect(r.title, 'Read 20 pages');
    expect(r.startMinutes, isNull);
    final r2 = p('Buy 2 apples at 5pm');
    expect(r2.title, 'Buy 2 apples');
    expect(r2.startMinutes, 17 * 60);
  });
}
