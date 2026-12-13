import 'package:flutter_test/flutter_test.dart';
import 'package:palnote/core/utils/date_utils.dart';
import 'package:palnote/data/models/journal_entry.dart';
import 'package:palnote/data/models/note.dart';
import 'package:palnote/data/models/occurrence.dart';
import 'package:palnote/data/models/recurrence.dart';
import 'package:palnote/data/models/routine.dart';
import 'package:palnote/data/models/task_item.dart';
import 'package:palnote/data/repositories/repositories.dart';
import 'package:palnote/services/notification_service.dart';
import 'package:palnote/services/settings_store.dart';
import 'package:palnote/state/focus_controller.dart';
import 'package:palnote/state/journal_controller.dart';
import 'package:palnote/state/notes_controller.dart';
import 'package:palnote/state/planner_controller.dart';
import 'package:palnote/state/routines_controller.dart';
import 'package:palnote/ui/screens/insights_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/test_env.dart';

void main() {
  late Repositories repos;
  late NoopReminderService reminders;
  late PlannerController planner;
  final day = DateTime(2026, 12, 14);

  setUp(() async {
    repos = await openTestRepos();
    reminders = NoopReminderService();
    planner = PlannerController(
      tasks: repos.tasks,
      categories: repos.categories,
      reminders: reminders,
    );
    await planner.load();
  });
  tearDown(() => repos.database.close());

  group('PlannerController', () {
    test('save, list in order, and persist', () async {
      await planner.saveTask(makeTask(id: 'late', title: 'Late', start: 600));
      await planner.saveTask(makeTask(id: 'early', title: 'Early', start: 480));
      await planner.saveTask(makeTask(id: 'any', title: 'Anytime'));
      await planner.saveTask(
        makeTask(id: 'hi', title: 'High', start: 480, priority: 2),
      );
      expect(planner.instancesFor(day).map((i) => i.task.id), [
        'any',
        'hi',
        'early',
        'late',
      ]);
      expect(reminders.log, contains('sync:late'));

      final fresh = PlannerController(
        tasks: repos.tasks,
        categories: repos.categories,
        reminders: reminders,
      );
      await fresh.load();
      expect(fresh.tasks, hasLength(4));
    });

    test('editing a task keeps its done history', () async {
      await planner.saveTask(
        makeTask(
          id: 'h',
          recurrence: const Recurrence(type: RepeatType.daily),
        ),
      );
      await planner.toggleDone(planner.instancesFor(day).single);
      await planner.saveTask(planner.taskById('h')!.copyWith(title: 'Renamed'));
      final fresh = PlannerController(
        tasks: repos.tasks,
        categories: repos.categories,
        reminders: reminders,
      );
      await fresh.load();
      expect(fresh.isDone('h', DateUtil.key(day)), isTrue);
    });

    test('subtasks of a repeating task are ticked per day', () async {
      await planner.saveTask(
        makeTask(
          id: 's',
          recurrence: const Recurrence(type: RepeatType.daily),
        ).copyWith(
          subtasks: const [
            Subtask(title: 'Brush'),
            Subtask(title: 'Face wash'),
          ],
        ),
      );
      final t = planner.taskById('s')!;
      await planner.toggleSubtask(t, 1, day: day);
      expect(planner.subtaskDone(t, 1, day), isTrue);
      expect(planner.subtaskDone(t, 1, DateUtil.addDays(day, 1)), isFalse);
      expect(planner.subtasksDoneOn(t, day), 1);
      final fresh = PlannerController(
        tasks: repos.tasks,
        categories: repos.categories,
        reminders: reminders,
      );
      await fresh.load();
      expect(fresh.subtaskDone(t, 1, day), isTrue);
      await planner.toggleSubtask(t, 1, day: day);
      expect(planner.subtaskDone(t, 1, day), isFalse);
    });

    test('toggling done is per occurrence for repeating tasks', () async {
      await planner.saveTask(
        makeTask(
          id: 'd',
          recurrence: const Recurrence(type: RepeatType.daily),
        ),
      );
      final today = planner.instancesFor(day).single;
      await planner.toggleDone(today);
      expect(planner.instancesFor(day).single.done, isTrue);
      expect(
        planner.instancesFor(DateUtil.addDays(day, 1)).single.done,
        isFalse,
      );
      expect(planner.progressFor(day).complete, isTrue);
      await planner.toggleDone(planner.instancesFor(day).single);
      expect(planner.instancesFor(day).single.done, isFalse);
    });

    test('skip hides one occurrence and can be undone', () async {
      final t = makeTask(
        id: 'd',
        recurrence: const Recurrence(type: RepeatType.daily),
      );
      await planner.saveTask(t);
      await planner.skipOccurrence(t, day);
      expect(planner.instancesFor(day), isEmpty);
      expect(planner.instancesFor(DateUtil.addDays(day, 1)), hasLength(1));
      await planner.unskipOccurrence(t, day);
      expect(planner.instancesFor(day), hasLength(1));
    });

    test('moving a repeating occurrence makes a one-off copy', () async {
      await planner.saveTask(
        makeTask(
          id: 'r',
          title: 'Run',
          recurrence: const Recurrence(type: RepeatType.daily),
        ),
      );
      final inst = planner.instancesFor(day).single;
      final target = DateUtil.addDays(day, 1);
      await planner.moveOccurrence(inst, target);
      expect(planner.instancesFor(day), isEmpty);
      final tomorrow = planner.instancesFor(target);
      expect(tomorrow, hasLength(2));
      expect(tomorrow.where((i) => !i.task.repeats).single.task.title, 'Run');
    });

    test('moving a one-off task changes its date', () async {
      await planner.saveTask(makeTask(id: 'o'));
      await planner.moveOccurrence(
        planner.instancesFor(day).single,
        DateUtil.addDays(day, 2),
      );
      expect(planner.instancesFor(day), isEmpty);
      expect(planner.taskById('o')!.date, DateUtil.addDays(day, 2));
    });

    test('delete and undo restore task and its history', () async {
      await planner.saveTask(makeTask(id: 'x'));
      await planner.setDone(planner.taskById('x')!, day, true);
      final deleted = await planner.deleteTask('x');
      expect(planner.tasks, isEmpty);
      expect(reminders.log, contains('cancel:x'));
      await planner.restoreTask(deleted!);
      expect(planner.instancesFor(day).single.done, isTrue);
    });

    test('overdue lists unfinished past one-off tasks', () async {
      await planner.saveTask(makeTask(id: 'old', date: DateTime(2026, 12, 10)));
      await planner.saveTask(
        makeTask(id: 'doneOld', date: DateTime(2026, 12, 11)),
      );
      await planner.setDone(
        planner.taskById('doneOld')!,
        DateTime(2026, 12, 11),
        true,
      );
      await planner.saveTask(
        makeTask(id: 'ancient', date: DateTime(2026, 1, 1)),
      );
      await planner.saveTask(
        makeTask(
          id: 'rep',
          date: DateTime(2026, 12, 1),
          recurrence: const Recurrence(type: RepeatType.daily),
        ),
      );
      final list = planner.overdue(today: day);
      expect(list.map((i) => i.task.id), ['old']);
    });

    test('up next picks the next unfinished timed task', () async {
      await planner.saveTask(
        makeTask(id: 'a', start: 9 * 60, duration: 60, date: day),
      );
      await planner.saveTask(makeTask(id: 'b', start: 11 * 60, date: day));
      expect(planner.upNext(now: DateTime(2026, 12, 14, 9, 30))!.task.id, 'a');
      expect(planner.upNext(now: DateTime(2026, 12, 14, 10, 30))!.task.id, 'b');
      expect(planner.upNext(now: DateTime(2026, 12, 14, 12)), isNull);
    });

    test('copy day copies only one-off tasks', () async {
      await planner.saveTask(makeTask(id: 'a', title: 'A', start: 600));
      await planner.saveTask(
        makeTask(
          id: 'r',
          recurrence: const Recurrence(type: RepeatType.daily),
        ),
      );
      final n = await planner.copyDay(day, DateTime(2026, 12, 20));
      expect(n, 1);
      final copied = planner.instancesFor(DateTime(2026, 12, 20));
      expect(copied.where((i) => i.task.title == 'A'), hasLength(1));
    });

    test('apply routine to several days without duplicates', () async {
      final routine = Routine(
        id: 'r',
        name: 'Workday',
        items: const [
          RoutineItem(
            title: 'Deep work',
            startMinutes: 540,
            durationMinutes: 120,
          ),
          RoutineItem(title: 'Gym', startMinutes: 1080, reminderEnabled: true),
        ],
        createdAt: day,
        updatedAt: day,
      );
      final dates = [day, DateUtil.addDays(day, 1)];
      expect(await planner.applyRoutine(routine, dates), 4);
      expect(await planner.applyRoutine(routine, dates), 0);
      final gym = planner
          .instancesFor(day)
          .firstWhere((i) => i.task.title == 'Gym');
      expect(gym.task.hasReminder, isTrue);
    });

    test('subtasks toggle and search', () async {
      await planner.saveTask(
        makeTask(id: 's', title: 'Pack').copyWith(subtasks: const []),
      );
      final t = planner.taskById('s')!;
      await planner.saveTask(t.copyWith(notes: 'passport and charger'));
      expect(planner.search('charger').single.id, 's');
      expect(planner.search(''), isEmpty);
    });

    test('categories: add, reorder, delete', () async {
      final initial = planner.categories.map((c) => c.id).toList();
      await planner.reorderCategories(0, 2);
      expect(planner.categories[2].id, initial[0]);
      await planner.saveTask(makeTask(id: 'c', categoryId: initial[1]));
      await planner.deleteCategory(initial[1]);
      expect(planner.categoryById(initial[1]), isNull);
      expect(planner.taskById('c')!.categoryId, isNull);
    });

    test('reload picks up changes made directly in storage', () async {
      await planner.saveTask(makeTask(id: 'bg'));
      await repos.tasks.setOccurrence(
        TaskOccurrence(
          taskId: 'bg',
          dateKey: DateUtil.key(day),
          status: OccurrenceStatus.done,
          updatedAt: day,
        ),
      );
      expect(planner.instancesFor(day).single.done, isFalse);
      await planner.reload();
      expect(planner.instancesFor(day).single.done, isTrue);
      expect(reminders.log.last, startsWith('syncAll'));
    });

    test('insights figures', () async {
      await planner.saveTask(
        makeTask(
          id: 'r',
          date: DateTime(2026, 12, 1),
          categoryId: 'cat-health',
          recurrence: const Recurrence(type: RepeatType.daily),
        ),
      );
      final t = planner.taskById('r')!;
      for (var i = 0; i < 3; i++) {
        await planner.setDone(t, DateUtil.addDays(day, -i), true);
      }
      final data = InsightsData.compute(planner, days: 7, today: day);
      expect(data.totalSum, 7);
      expect(data.doneSum, 3);
      expect(data.streak, 3);
      expect(data.byCategory['cat-health'], 3);
    });
  });

  group('NotesController', () {
    test('filters, pins first, search, archive and delete', () async {
      final notes = NotesController(repos.notes);
      await notes.load();
      Note n(String id, {bool pinned = false, List<String> tags = const []}) =>
          Note(
            id: id,
            title: id,
            content: 'content $id',
            pinned: pinned,
            tags: tags,
            createdAt: day,
            updatedAt: day,
          );
      await notes.save(n('a', tags: ['work']));
      await notes.save(n('b', pinned: true));
      await notes.save(n('c'));
      expect(notes.visible.first.id, 'b');
      notes.setTag('work');
      expect(notes.visible.map((x) => x.id), ['a']);
      notes.setTag(null);
      notes.setQuery('content c');
      expect(notes.visible.map((x) => x.id), ['c']);
      notes.setQuery('');
      await notes.setArchived(notes.byId('c')!, true);
      expect(notes.visible.map((x) => x.id), isNot(contains('c')));
      notes.setFilter(NoteFilter.archived);
      expect(notes.visible.map((x) => x.id), ['c']);
      final removed = await notes.delete('a');
      expect(notes.byId('a'), isNull);
      await notes.restore(removed!);
      expect(notes.byId('a'), isNotNull);
      expect(notes.tags, ['work']);
    });
  });

  group('JournalController', () {
    test('streak, trend and average', () async {
      final journal = JournalController(repos.journal);
      await journal.load();
      for (var i = 1; i <= 3; i++) {
        await journal.save(
          JournalEntry(
            id: 'e$i',
            date: DateUtil.addDays(day, -i),
            mood: i + 2,
            createdAt: day,
            updatedAt: day,
          ),
        );
      }
      // No entry today yet: the streak still counts from yesterday.
      expect(journal.streak(today: day), 3);
      await journal.save(
        JournalEntry(
          id: 'today',
          date: day,
          mood: 5,
          createdAt: day,
          updatedAt: day,
        ),
      );
      expect(journal.streak(today: day), 4);
      final trend = journal.moodTrend(days: 5, today: day);
      expect(trend, [null, 5, 4, 3, 5]);
      expect(journal.averageMood(days: 5, today: day), closeTo(4.25, 0.001));
      expect(journal.entries.first.id, 'today');
    });
  });

  group('RoutinesController', () {
    test('samples and create from tasks', () async {
      final routines = RoutinesController(repos.routines);
      await routines.load();
      await routines.addSamples();
      expect(routines.routines.map((r) => r.name), ['Weekend', 'Workday']);
      final r = await routines.createFromTasks('Mine', [
        makeTask(title: 'One', start: 600),
      ]);
      expect(routines.byId(r.id)!.items.single.title, 'One');
      await routines.delete(r.id);
      expect(routines.byId(r.id), isNull);
    });
  });

  group('FocusController', () {
    test('counts finished focus sessions and switches to breaks', () async {
      SharedPreferences.setMockInitialValues({});
      final store = SettingsStore(await SharedPreferences.getInstance());
      var clock = DateTime(2026, 12, 14, 9);
      final focus = FocusController(
        reminders: reminders,
        store: store,
        settings: () => const AppSettings(
          focusMinutes: 25,
          shortBreakMinutes: 5,
          longBreakMinutes: 15,
        ),
        clock: () => clock,
      );
      expect(focus.remaining, const Duration(minutes: 25));
      focus.start();
      expect(reminders.log, contains('focus'));
      clock = clock.add(const Duration(minutes: 10));
      focus.tick();
      expect(focus.remaining, const Duration(minutes: 15));
      focus.pause();
      clock = clock.add(const Duration(hours: 1));
      expect(focus.remaining, const Duration(minutes: 15));
      focus.start();
      clock = clock.add(const Duration(minutes: 16));
      focus.tick();
      expect(focus.phase, FocusPhase.shortBreak);
      expect(focus.sessionsToday, 1);
      expect(focus.minutesToday, 25);
      focus.skip();
      expect(focus.phase, FocusPhase.focus);
      // Skipped focus sessions are not counted.
      focus.skip();
      expect(focus.sessionsToday, 1);
      focus.dispose();
    });
  });
}
