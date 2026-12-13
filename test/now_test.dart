import 'package:flutter_test/flutter_test.dart';
import 'package:palnote/core/utils/date_utils.dart';
import 'package:palnote/data/models/occurrence.dart';
import 'package:palnote/data/models/recurrence.dart';
import 'package:palnote/data/repositories/repositories.dart';
import 'package:palnote/services/check_in_planner.dart';
import 'package:palnote/services/notification_service.dart';
import 'package:palnote/services/settings_store.dart';
import 'package:palnote/state/now_controller.dart';
import 'package:palnote/state/planner_controller.dart';

import 'helpers/test_env.dart';

void main() {
  late Repositories repos;
  late NoopReminderService reminders;
  late PlannerController planner;
  late NowController now;
  late DateTime clock;
  var settings = const AppSettings();
  final day = DateTime(2026, 12, 14);

  setUp(() async {
    repos = await openTestRepos();
    reminders = NoopReminderService();
    planner = PlannerController(tasks: repos.tasks, categories: repos.categories, reminders: reminders);
    await planner.load();
    clock = DateTime(2026, 12, 14, 21);
    settings = const AppSettings();
    now = NowController(
      activities: repos.activities,
      planner: planner,
      reminders: reminders,
      settings: () => settings,
      clock: () => clock,
    );
    await now.load();
  });
  tearDown(() async {
    now.dispose();
    await repos.database.close();
  });

  TaskInstance inst(String id) => planner.instancesFor(day).firstWhere((i) => i.task.id == id);

  group('NowController', () {
    test('time spent counts against the plan and finishes the task', () async {
      await planner.saveTask(makeTask(id: 'code', date: day, start: 21 * 60, duration: 60, recurrence: const Recurrence(type: RepeatType.daily)));
      await now.start(instance: inst('code'));
      expect(reminders.log, contains('timeUp:code'));
      clock = clock.add(const Duration(minutes: 25));
      expect(now.remaining(inst('code')), const Duration(minutes: 35));

      // Switching to something else keeps the 25 minutes.
      await now.start(title: 'Chess');
      expect(now.current!.title, 'Chess');
      expect(planner.isDone('code', DateUtil.key(day)), isFalse);
      clock = clock.add(const Duration(minutes: 10));

      // Back to coding for the remaining 35 minutes: done on stop.
      await now.start(instance: inst('code'));
      clock = clock.add(const Duration(minutes: 35));
      final result = await now.stop();
      expect(result!.completed, isTrue);
      expect(planner.isDone('code', DateUtil.key(day)), isTrue);
      expect(now.current, isNull);
      // 60 minutes on the task ("Task") beats 10 on chess.
      expect(now.totalsOn(day).first.key, 'Task');
      expect(now.recentOther(), ['Chess']);
    });

    test('marking the task done elsewhere ends the activity', () async {
      await planner.saveTask(makeTask(id: 'walk', date: day, start: 21 * 60, duration: 30));
      await now.start(instance: inst('walk'));
      await planner.setDone(planner.taskById('walk')!, day, true);
      await Future<void>.delayed(Duration.zero);
      expect(now.current, isNull);
    });

    test('finish marks done even with time left', () async {
      await planner.saveTask(makeTask(id: 'read', date: day, start: 21 * 60, duration: 60));
      await now.start(instance: inst('read'));
      clock = clock.add(const Duration(minutes: 5));
      final r = await now.finish();
      expect(r!.completed, isTrue);
      expect(planner.isDone('read', DateUtil.key(day)), isTrue);
    });

    test('persists across restarts', () async {
      await now.start(title: 'Browsing');
      final again = NowController(activities: repos.activities, planner: planner, reminders: reminders, settings: () => settings, clock: () => clock);
      await again.load();
      expect(again.current!.title, 'Browsing');
      again.dispose();
    });

    test('suggests shifting what clashes with an overrun', () async {
      await planner.saveTasks([
        makeTask(id: 'code', date: day, start: 20 * 60 + 30, duration: 60),
        makeTask(id: 'money', date: day, start: 21 * 60 + 30, duration: 60, recurrence: const Recurrence(type: RepeatType.daily)),
        makeTask(id: 'book', date: day, start: 22 * 60 + 30, duration: 20),
      ]);
      // Started coding late, at 21:00, so it runs to 22:00.
      await now.start(instance: inst('code'));
      final s = now.suggestShift()!;
      expect(s.minutes, 30);
      expect(s.instances.map((i) => i.task.id), ['money', 'book']);

      final undo = await planner.shiftLater(s.instances, s.minutes);
      final ids = planner.instancesFor(day).map((i) => '${i.task.title}@${i.task.startMinutes}').toList();
      expect(ids, contains('Task@${22 * 60}'));
      expect(planner.taskById('book')!.startMinutes, 23 * 60);
      expect(planner.statusOf('money', DateUtil.key(day)), OccurrenceStatus.skipped);

      await planner.undoShift(undo);
      expect(planner.taskById('book')!.startMinutes, 22 * 60 + 30);
      expect(planner.statusOf('money', DateUtil.key(day)), isNull);
      expect(planner.instancesFor(day), hasLength(3));
    });

    test('no suggestion when on time', () async {
      await planner.saveTasks([
        makeTask(id: 'code', date: day, start: 21 * 60, duration: 60),
        makeTask(id: 'money', date: day, start: 22 * 60, duration: 60),
      ]);
      await now.start(instance: inst('code'));
      expect(now.suggestShift(), isNull);
    });
  });

  group('CheckInPlanner', () {
    test('hourly from waking to bed, skipping while busy', () async {
      settings = const AppSettings(wakeMinutes: 9 * 60, bedMinutes: 0, checkInEvery: 60);
      await planner.saveTask(makeTask(id: 'code', date: day, start: 21 * 60, duration: 60));
      final slots = CheckInPlanner.plan(
        now: DateTime(2026, 12, 14, 20, 30),
        settings: settings,
        plannedAt: (at) => planner.instancesFor(at).where((i) => i.start != null && !at.isBefore(i.start!) && at.isBefore(i.end!)).firstOrNull,
      );
      // Today: 21, 22, 23. Tomorrow 10..23 = 14.
      expect(slots.first.at, DateTime(2026, 12, 14, 21));
      expect(slots.first.planned!.task.id, 'code');
      expect(slots[1].planned, isNull);
      expect(slots.where((s) => DateUtil.isSameDay(s.at, day)), hasLength(3));
      expect(slots, hasLength(3 + 14));
      expect(slots.map((s) => s.id).toSet(), hasLength(slots.length));

      final busy = CheckInPlanner.plan(
        now: DateTime(2026, 12, 14, 20, 30),
        settings: settings,
        plannedAt: (_) => null,
        busyUntil: DateTime(2026, 12, 14, 22, 30),
        runningTitle: 'Chess',
      );
      expect(busy.first.at, DateTime(2026, 12, 14, 23));
      expect(busy.first.stillOn, 'Chess');
      expect(busy.last.stillOn, isNull);
    });

    test('a night owl day past midnight and disabling', () {
      const owl = AppSettings(wakeMinutes: 10 * 60, bedMinutes: 2 * 60, checkInEvery: 120);
      final slots = CheckInPlanner.plan(now: DateTime(2026, 12, 15, 0, 30), settings: owl, plannedAt: (_) => null, days: 1);
      // Yesterday's day ends at 2:00 with its last prompt at 0:00, so the
      // next one is two hours after waking today.
      expect(slots.first.at, DateTime(2026, 12, 15, 12));
      expect(CheckInPlanner.plan(now: DateTime(2026, 12, 15), settings: owl.copyWith(checkInEnabled: false), plannedAt: (_) => null), isEmpty);
    });
  });
}
