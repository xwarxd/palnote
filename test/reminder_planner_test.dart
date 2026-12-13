import 'package:flutter_test/flutter_test.dart';
import 'package:palnote/core/utils/date_utils.dart';
import 'package:palnote/data/models/recurrence.dart';
import 'package:palnote/services/reminder_planner.dart';

import 'helpers/test_env.dart';

void main() {
  // Monday 14 Dec 2026, 08:00.
  final now = DateTime(2026, 12, 14, 8);
  bool none(String _) => false;

  test('no reminder planned without a time or when disabled', () {
    expect(
      ReminderPlanner.plan(
        makeTask(start: null, reminder: true),
        now: now,
        isHandled: none,
      ),
      isEmpty,
    );
    expect(
      ReminderPlanner.plan(
        makeTask(start: 600, reminder: false),
        now: now,
        isHandled: none,
      ),
      isEmpty,
    );
  });

  test('one-off: schedules future reminders with the offset', () {
    final t = makeTask(id: 'a', start: 10 * 60, reminder: true, offset: 15);
    final plan = ReminderPlanner.plan(t, now: now, isHandled: none);
    expect(plan, hasLength(1));
    expect(plan.single.fireAt, DateTime(2026, 12, 14, 9, 45));
    expect(plan.single.repeat, ReminderRepeat.none);
    expect(plan.single.occurrenceKey, '2026-12-14');
    expect(plan.single.id, ReminderPlanner.baseId('a'));
  });

  test('one-off: nothing for past times or done tasks', () {
    final past = makeTask(start: 7 * 60, reminder: true);
    expect(ReminderPlanner.plan(past, now: now, isHandled: none), isEmpty);
    final done = makeTask(start: 10 * 60, reminder: true);
    expect(
      ReminderPlanner.plan(done, now: now, isHandled: (_) => true),
      isEmpty,
    );
  });

  test('daily: repeating reminder starting at the next open occurrence', () {
    final t = makeTask(
      start: 9 * 60,
      reminder: true,
      recurrence: const Recurrence(type: RepeatType.daily),
      date: DateTime(2026, 12, 1),
    );
    var plan = ReminderPlanner.plan(t, now: now, isHandled: none);
    expect(plan.single.fireAt, DateTime(2026, 12, 14, 9));
    expect(plan.single.repeat, ReminderRepeat.daily);

    // Today is done, so the first ring moves to tomorrow.
    plan = ReminderPlanner.plan(
      t,
      now: now,
      isHandled: (k) => k == '2026-12-14',
    );
    expect(plan.single.fireAt, DateTime(2026, 12, 15, 9));

    // After today's time has passed, it starts tomorrow too.
    plan = ReminderPlanner.plan(
      t,
      now: DateTime(2026, 12, 14, 10),
      isHandled: none,
    );
    expect(plan.single.fireAt, DateTime(2026, 12, 15, 9));
  });

  test('weekly: one repeating slot per weekday', () {
    final t = makeTask(
      id: 'w',
      start: 18 * 60,
      reminder: true,
      recurrence: const Recurrence(
        type: RepeatType.weekly,
        weekdays: {1, 3, 5},
      ),
      date: DateTime(2026, 12, 1),
    );
    final plan = ReminderPlanner.plan(t, now: now, isHandled: none);
    expect(plan, hasLength(3));
    expect(plan.map((p) => p.fireAt.weekday).toSet(), {1, 3, 5});
    expect(plan.every((p) => p.repeat == ReminderRepeat.weekly), isTrue);
    final base = ReminderPlanner.baseId('w');
    expect(plan.map((p) => p.id).toSet(), {base + 1, base + 3, base + 5});
    expect(plan.first.fireAt, DateTime(2026, 12, 14, 18));
  });

  test('weekly reminder crossing midnight rings the evening before', () {
    final t = makeTask(
      start: 10, // 00:10
      reminder: true,
      offset: 30,
      recurrence: const Recurrence(type: RepeatType.weekly, weekdays: {3}),
      date: DateTime(2026, 12, 1),
    );
    final plan = ReminderPlanner.plan(t, now: now, isHandled: none);
    expect(plan.single.fireAt, DateTime(2026, 12, 15, 23, 40));
    expect(plan.single.fireAt.weekday, DateTime.tuesday);
  });

  test('monthly on the 31st falls back to individual reminders', () {
    final t = makeTask(
      start: 9 * 60,
      reminder: true,
      recurrence: const Recurrence(type: RepeatType.monthly),
      date: DateTime(2026, 10, 31),
    );
    final plan = ReminderPlanner.plan(t, now: now, isHandled: none);
    expect(plan.length, ReminderPlanner.maxConcrete);
    expect(plan.every((p) => p.repeat == ReminderRepeat.none), isTrue);
    expect(plan[0].fireAt, DateTime(2026, 12, 31, 9));
    expect(plan[1].fireAt, DateTime(2027, 1, 31, 9));
    expect(plan[2].fireAt, DateTime(2027, 2, 28, 9));
    expect(plan.map((p) => p.id).toSet(), hasLength(plan.length));
  });

  test('monthly on a normal day uses a repeating reminder', () {
    final t = makeTask(
      start: 9 * 60,
      reminder: true,
      recurrence: const Recurrence(type: RepeatType.monthly),
      date: DateTime(2026, 11, 20),
    );
    final plan = ReminderPlanner.plan(t, now: now, isHandled: none);
    expect(plan.single.repeat, ReminderRepeat.monthly);
    expect(plan.single.fireAt, DateTime(2026, 12, 20, 9));
  });

  test('end date: individual reminders up to and including the end', () {
    final t = makeTask(
      start: 9 * 60,
      reminder: true,
      recurrence: Recurrence(
        type: RepeatType.daily,
        endDate: DateTime(2026, 12, 18),
      ),
      date: DateTime(2026, 12, 1),
    );
    final plan = ReminderPlanner.plan(
      t,
      now: now,
      isHandled: (k) => k == '2026-12-16',
    );
    expect(plan.map((p) => DateUtil.key(p.fireAt)).toList(), [
      '2026-12-14',
      '2026-12-15',
      '2026-12-17',
      '2026-12-18',
    ]);
    expect(plan.every((p) => p.occurrenceKey != null), isTrue);
  });

  test('ids stay inside the 32-bit range and slots do not collide', () {
    for (final id in ['a', 'b', 'some-long-uuid-0000-1111-2222', '']) {
      final ids = ReminderPlanner.idsFor(id).toList();
      expect(ids, hasLength(ReminderPlanner.slotsPerTask));
      expect(ids.every((i) => i >= 0 && i <= 0x7FFFFFFF), isTrue);
      expect(ids.contains(ReminderPlanner.snoozeId(id)), isTrue);
    }
  });

  group('ReminderPayload', () {
    test('round trip', () {
      const p = ReminderPayload(
        taskId: 't1',
        dateKey: '2026-12-14',
        offsetMinutes: 10,
      );
      final back = ReminderPayload.decode(p.encode())!;
      expect(back.taskId, 't1');
      expect(back.dateKey, '2026-12-14');
      expect(back.offsetMinutes, 10);
    });

    test('rejects garbage', () {
      expect(ReminderPayload.decode(null), isNull);
      expect(ReminderPayload.decode('not json'), isNull);
      expect(ReminderPayload.decode('{"t":"other"}'), isNull);
    });

    test('occurrence date for repeating reminders accounts for the offset', () {
      const p = ReminderPayload(taskId: 't', offsetMinutes: 30);
      // Fired at 23:40 for a 00:10 task: the occurrence is the next day.
      expect(
        p.occurrenceDate(DateTime(2026, 12, 15, 23, 40)),
        DateTime(2026, 12, 16),
      );
      const fixed = ReminderPayload(taskId: 't', dateKey: '2026-12-20');
      expect(
        fixed.occurrenceDate(DateTime(2026, 12, 15)),
        DateTime(2026, 12, 20),
      );
    });
  });

  test('notification body', () {
    final t = makeTask(
      start: 9 * 60 + 30,
      duration: 45,
      reminder: true,
      offset: 10,
    );
    expect(ReminderPlanner.bodyFor(t), 'Starts at 9:30 AM · 45m');
    final now0 = makeTask(start: 9 * 60, reminder: true);
    expect(ReminderPlanner.bodyFor(now0, use24h: true), 'Starts now (09:00)');
  });

  test('every other day uses individual notifications', () {
    final task = makeTask(
      date: DateTime(2026, 12, 14),
      start: 9 * 60,
      reminder: true,
      recurrence: const Recurrence(type: RepeatType.daily, interval: 2),
    );
    final plan = ReminderPlanner.plan(
      task,
      now: DateTime(2026, 12, 14, 8),
      isHandled: (_) => false,
    );
    expect(plan, hasLength(ReminderPlanner.maxConcrete));
    expect(plan.every((p) => p.repeat == ReminderRepeat.none), isTrue);
    expect(plan[0].fireAt, DateTime(2026, 12, 14, 9));
    expect(plan[1].fireAt, DateTime(2026, 12, 16, 9));
  });
}
