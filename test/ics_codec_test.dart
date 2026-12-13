import 'package:flutter_test/flutter_test.dart';
import 'package:palnote/data/models/recurrence.dart';
import 'package:palnote/services/calendar_links.dart';
import 'package:palnote/services/ics_codec.dart';

import 'helpers/test_env.dart';

void main() {
  group('encode', () {
    test('timed, all-day, repeating and reminders', () {
      final tasks = [
        makeTask(
          id: 'a',
          title: 'Gym, legs; heavy',
          start: 18 * 60,
          duration: 60,
        ),
        makeTask(id: 'b', title: 'Birthday', start: null),
        makeTask(
          id: 'c',
          title: 'Standup',
          start: 9 * 60 + 30,
          duration: 15,
          reminder: true,
          offset: 5,
          recurrence: Recurrence(
            type: RepeatType.weekly,
            weekdays: const {1, 2, 3, 4, 5},
            endDate: DateTime(2027, 3, 1),
          ),
        ),
      ];
      final ics = IcsCodec.encode(tasks, now: DateTime.utc(2026, 12, 13, 10));
      expect(ics, startsWith('BEGIN:VCALENDAR\r\n'));
      expect(ics, endsWith('END:VCALENDAR\r\n'));
      expect(ics, contains('SUMMARY:Gym\\, legs\\; heavy'));
      expect(ics, contains('DTSTART:20261214T180000'));
      expect(ics, contains('DTEND:20261214T190000'));
      expect(ics, contains('DTSTART;VALUE=DATE:20261214'));
      expect(ics, contains('DTEND;VALUE=DATE:20261215'));
      expect(
        ics,
        contains(
          'RRULE:FREQ=WEEKLY;BYDAY=MO,TU,WE,TH,FR;UNTIL=20270301T235959',
        ),
      );
      expect(ics, contains('TRIGGER:-PT5M'));
      expect('BEGIN:VEVENT'.allMatches(ics), hasLength(3));
    });

    test('long lines are folded', () {
      final long = 'x' * 200;
      final ics = IcsCodec.encode([makeTask(title: long)]);
      for (final line in ics.split('\r\n')) {
        expect(line.length, lessThanOrEqualTo(75));
      }
      // And unfolding restores the title.
      final back = IcsCodec.decode(ics);
      expect(back.tasks.single.title, long);
    });
  });

  test('round trip keeps the important fields', () {
    final original = makeTask(
      title: 'Read, then sleep',
      start: 22 * 60,
      duration: 30,
      reminder: true,
      offset: 10,
      recurrence: const Recurrence(type: RepeatType.daily),
    );
    final back = IcsCodec.decode(IcsCodec.encode([original])).tasks.single;
    expect(back.title, original.title);
    expect(back.date, original.date);
    expect(back.startMinutes, 22 * 60);
    expect(back.durationMinutes, 30);
    expect(back.recurrence.type, RepeatType.daily);
    expect(back.reminderEnabled, isTrue);
    expect(back.reminderOffsetMinutes, 10);
  });

  group('decode Google Calendar style files', () {
    const sample =
        'BEGIN:VCALENDAR\r\n'
        'PRODID:-//Google Inc//Google Calendar 70.9054//EN\r\n'
        'VERSION:2.0\r\n'
        'BEGIN:VEVENT\r\n'
        'DTSTART;TZID=Asia/Kolkata:20261215T100000\r\n'
        'DTEND;TZID=Asia/Kolkata:20261215T110000\r\n'
        'RRULE:FREQ=WEEKLY;BYDAY=TU,TH;COUNT=4\r\n'
        'SUMMARY:Team sync\r\n'
        'DESCRIPTION:Line one\\nLine two with a very long description that goes o\r\n'
        ' n and on\r\n'
        'LOCATION:Room 4\r\n'
        'BEGIN:VALARM\r\n'
        'ACTION:DISPLAY\r\n'
        'TRIGGER:-P0DT0H15M0S\r\n'
        'END:VALARM\r\n'
        'END:VEVENT\r\n'
        'BEGIN:VEVENT\r\n'
        'DTSTART;VALUE=DATE:20261225\r\n'
        'DTEND;VALUE=DATE:20261226\r\n'
        'SUMMARY:Christmas\r\n'
        'END:VEVENT\r\n'
        'BEGIN:VEVENT\r\n'
        'DTSTART:20200101T090000Z\r\n'
        'SUMMARY:Old event\r\n'
        'END:VEVENT\r\n'
        'BEGIN:VEVENT\r\n'
        'DTSTART:20261220T090000\r\n'
        'RRULE:FREQ=WEEKLY;INTERVAL=2\r\n'
        'SUMMARY:Every other week\r\n'
        'END:VEVENT\r\n'
        'BEGIN:VEVENT\r\n'
        'DTSTART:20261221T090000\r\n'
        'STATUS:CANCELLED\r\n'
        'SUMMARY:Cancelled\r\n'
        'END:VEVENT\r\n'
        'END:VCALENDAR\r\n';

    test('parses events, rules, alarms and folding', () {
      final result = IcsCodec.decode(sample);
      final titles = result.tasks.map((t) => t.title).toList();
      expect(titles, [
        'Team sync',
        'Christmas',
        'Old event',
        'Every other week',
      ]);
      expect(result.skipped, 1); // cancelled

      final sync = result.tasks[0];
      expect(sync.date, DateTime(2026, 12, 15));
      expect(sync.startMinutes, 600);
      expect(sync.durationMinutes, 60);
      expect(sync.recurrence.type, RepeatType.weekly);
      expect(sync.recurrence.weekdays, {2, 4});
      // COUNT=4 on Tue/Thu from Tue 15 Dec: 15, 17, 22, 24.
      expect(sync.recurrence.endDate, DateTime(2026, 12, 24));
      expect(sync.reminderEnabled, isTrue);
      expect(sync.reminderOffsetMinutes, 15);
      expect(sync.notes, contains('Line one\nLine two'));
      expect(sync.notes, contains('goes on and on'));
      expect(sync.notes, contains('Location: Room 4'));

      final xmas = result.tasks[1];
      expect(xmas.startMinutes, isNull);
      expect(xmas.date, DateTime(2026, 12, 25));

      final biweekly = result.tasks[3];
      expect(biweekly.recurrence.type, RepeatType.weekly);
      expect(biweekly.recurrence.step, 2);
      expect(biweekly.recurrence.weekdays, {DateTime.sunday});
      expect(biweekly.occursOn(DateTime(2027, 1, 3)), isTrue);
      expect(biweekly.occursOn(DateTime(2026, 12, 27)), isFalse);
    });

    test('fromDate skips past one-off events', () {
      final result = IcsCodec.decode(sample, fromDate: DateTime(2026, 12, 1));
      expect(result.tasks.map((t) => t.title), isNot(contains('Old event')));
      expect(result.skipped, 2);
    });

    test('UTC times are converted to local time', () {
      final result = IcsCodec.decode(
        'BEGIN:VCALENDAR\nBEGIN:VEVENT\nDTSTART:20261214T120000Z\nSUMMARY:x\nEND:VEVENT\nEND:VCALENDAR',
      );
      final local = DateTime.utc(2026, 12, 14, 12).toLocal();
      expect(result.tasks.single.startMinutes, local.hour * 60 + local.minute);
    });

    test('ignores files without events', () {
      expect(IcsCodec.decode('hello').tasks, isEmpty);
    });
  });

  test('escape and unescape are inverse', () {
    const text = 'a,b;c\\d\ne';
    expect(IcsCodec.unescape(IcsCodec.escape(text)), text);
  });

  test('Google Calendar link', () {
    final t = makeTask(
      title: 'Dentist',
      start: 15 * 60,
      duration: 45,
      recurrence: const Recurrence(type: RepeatType.monthly),
    );
    final uri = CalendarLinks.googleCalendar(t);
    expect(uri.host, 'calendar.google.com');
    expect(uri.queryParameters['action'], 'TEMPLATE');
    expect(uri.queryParameters['text'], 'Dentist');
    expect(uri.queryParameters['dates'], '20261214T150000/20261214T154500');
    expect(uri.queryParameters['recur'], 'RRULE:FREQ=MONTHLY;BYMONTHDAY=14');

    final allDay = CalendarLinks.googleCalendar(makeTask(title: 'Trip'));
    expect(allDay.queryParameters['dates'], '20261214/20261215');
  });
}
