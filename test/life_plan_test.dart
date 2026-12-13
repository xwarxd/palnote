import 'package:flutter_test/flutter_test.dart';
import 'package:palnote/core/utils/date_utils.dart';
import 'package:palnote/data/models/task_item.dart';
import 'package:palnote/data/repositories/repositories.dart';
import 'package:palnote/services/notification_service.dart';
import 'package:palnote/state/life_plan.dart';
import 'package:palnote/state/notes_controller.dart';
import 'package:palnote/state/planner_controller.dart';

import 'helpers/test_env.dart';

void main() {
  // A Monday.
  final start = DateTime(2026, 12, 14);
  final plan = LifePlan.build(start, now: DateTime(2026, 12, 14, 8));

  List<TaskItem> on(DateTime d) => plan.tasks.where((t) => t.occursOn(d)).toList();
  List<String> titles(DateTime d) => on(d).map((t) => t.title).toList();
  DateTime day(int n) => DateUtil.addDays(start, n);

  group('LifePlan.build', () {
    test('everything it makes is marked as part of the plan', () {
      expect(plan.categories.map((c) => c.name), ['Wellbeing', 'Money', 'Learning', 'Fun']);
      for (final t in plan.tasks) {
        expect(LifePlan.isLifeId(t.id), isTrue, reason: t.id);
        expect(plan.categories.map((c) => c.id), contains(t.categoryId));
      }
      expect(plan.tasks.map((t) => t.id).toSet(), hasLength(plan.tasks.length));
      expect(plan.notes.every((n) => LifePlan.isLifeId(n.id)), isTrue);
    });

    test('the walk grows by 10 minutes every two weeks, then stays at 60', () {
      String walkOn(int n) => titles(day(n)).singleWhere((t) => t.startsWith('Walk'));
      expect(walkOn(0), startsWith('Walk 20 min'));
      expect(walkOn(13), startsWith('Walk 20 min'));
      expect(walkOn(14), startsWith('Walk 30 min'));
      expect(walkOn(28), startsWith('Walk 40 min'));
      expect(walkOn(55), startsWith('Walk 50 min'));
      expect(walkOn(56), startsWith('Walk 60 min'));
      expect(walkOn(400), startsWith('Walk 60 min'));
      final walk = on(day(14)).singleWhere((t) => t.title.startsWith('Walk'));
      expect(walk.durationMinutes, 30 + 5);
      expect(walk.subtasks.map((s) => s.title), ['Walk 30 min', 'Stretch 5 min']);
    });

    test('alternate-day, every-3-day and fortnightly items land on the right days', () {
      expect(titles(day(0)), containsAll(['Strength exercises', 'Water the plants']));
      expect(titles(day(1)), isNot(contains('Strength exercises')));
      expect(titles(day(2)), contains('Strength exercises'));
      expect(titles(day(3)), contains('Water the plants'));
      expect(titles(day(2)), isNot(contains('Water the plants')));

      // Fortnightly: Saturday 19 Dec, then every other Saturday.
      expect(titles(day(5)), containsAll(['Clear out one drawer', 'Go somewhere new']));
      expect(titles(day(12)), isNot(contains('Clear out one drawer')));
      expect(titles(day(19)), contains('Clear out one drawer'));

      // Weekends only for board games; language practice twice a week.
      expect(titles(day(5)), contains('Board games'));
      expect(titles(day(6)), contains('Board games'));
      expect(titles(day(2)), isNot(contains('Board games')));
      final language = [for (var i = 0; i < 7; i++) if (titles(day(i)).contains('Language practice')) i];
      expect(language, hasLength(2));
      final movies = [for (var i = 0; i < 7; i++) if (titles(day(i)).contains('Movie night')) i];
      expect(movies, hasLength(2));
      expect(titles(day(6)), containsAll(['Clean the house', 'Call a friend or family']));
    });

    test('the day starts with the wake-up alarm and ends in bed by midnight', () {
      final wake = plan.tasks.firstWhere((t) => t.id == 'life-wake');
      expect(wake.startMinutes, 9 * 60);
      expect(wake.alarmStyle, AlarmStyle.alarm);
      expect(wake.hasReminder, isTrue);
      final bed = plan.tasks.firstWhere((t) => t.id == 'life-bed');
      expect(bed.endMinutes, 24 * 60);
      final timed = on(day(0)).where((t) => t.isTimed).toList();
      expect(timed.every((t) => t.endMinutes! <= 24 * 60), isTrue);
    });
  });

  group('install and remove', () {
    late Repositories repos;
    late PlannerController planner;
    late NotesController notes;

    setUp(() async {
      repos = await openTestRepos();
      planner = PlannerController(
        tasks: repos.tasks,
        categories: repos.categories,
        reminders: NoopReminderService(),
      );
      await planner.load();
      notes = NotesController(repos.notes);
      await notes.load();
    });
    tearDown(() => repos.database.close());

    test('adds the plan once and removes only its own tasks', () async {
      final before = planner.categories.length;
      await planner.saveTask(makeTask(id: 'mine', title: 'My own task', date: start));
      await LifePlan.install(planner, notes, today: start);
      expect(LifePlan.installedIn(planner), isTrue);
      expect(planner.categories, hasLength(before + 4));
      final count = planner.tasks.length;
      await LifePlan.install(planner, notes, today: start);
      expect(planner.tasks, hasLength(count));
      expect(notes.byId(LifePlan.guideNoteId)!.pinned, isTrue);
      expect(notes.byId(LifePlan.goalsNoteId)!.items, isNotEmpty);

      // New categories go after the existing ones.
      final first = planner.categoryById(LifePlan.wellbeing)!;
      expect(first.sortOrder, greaterThan(planner.categories.first.sortOrder));

      await LifePlan.remove(planner);
      expect(LifePlan.installedIn(planner), isFalse);
      expect(planner.tasks.map((t) => t.id), ['mine']);
      expect(planner.categories, hasLength(before));
      expect(notes.byId(LifePlan.guideNoteId), isNotNull);

      // It survives a reload from the database.
      await LifePlan.install(planner, notes, today: start);
      final reloaded = PlannerController(
        tasks: repos.tasks,
        categories: repos.categories,
        reminders: NoopReminderService(),
      );
      await reloaded.load();
      expect(LifePlan.installedIn(reloaded), isTrue);
      expect(reloaded.tasks, hasLength(count));
    });
  });
}
