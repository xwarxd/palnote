import '../core/utils/date_utils.dart';
import '../data/models/category.dart';
import '../data/models/note.dart';
import '../data/models/recurrence.dart';
import '../data/models/task_item.dart';
import 'notes_controller.dart';
import 'planner_controller.dart';

/// A sample life plan in four parts: wellbeing, money, learning and fun, laid
/// out as repeating tasks, a pinned guide note and a goals checklist.
///
/// Everything it creates has an id starting with [prefix], so it can be
/// found again and removed in one go without touching anything else.
class LifePlan {
  LifePlan._(this.categories, this.tasks, this.notes);

  static const prefix = 'life-';
  // The ids keep their first names, so a plan that is already added still works.
  static const wellbeing = 'life-cat-looks';
  static const money = 'life-cat-money';
  static const learning = 'life-cat-stability';
  static const fun = 'life-cat-pleasure';
  static const guideNoteId = 'life-note-guide';
  static const goalsNoteId = 'life-note-goals';

  /// Days per walking phase, and the walk length in each phase.
  static const walkPhaseDays = 14;
  static const walkMinutes = [20, 30, 40, 50, 60];

  final List<TaskCategory> categories;
  final List<TaskItem> tasks;
  final List<Note> notes;

  static bool isLifeId(String? id) => id != null && id.startsWith(prefix);

  static bool installedIn(PlannerController planner) =>
      planner.categories.any((c) => c.id == wellbeing);

  /// Builds the plan starting on [today]. Category sort orders follow
  /// [firstSortOrder].
  static LifePlan build(DateTime today, {int firstSortOrder = 0, DateTime? now}) {
    final start = DateUtil.dateOnly(today);
    final stamp = now ?? DateTime.now();

    final cats = [
      TaskCategory(id: wellbeing, name: 'Wellbeing', colorValue: 0xFF14A3A3, iconKey: 'meditation', sortOrder: firstSortOrder),
      TaskCategory(id: money, name: 'Money', colorValue: 0xFF2EAD6B, iconKey: 'money', sortOrder: firstSortOrder + 1),
      TaskCategory(id: learning, name: 'Learning', colorValue: 0xFF3DA0EC, iconKey: 'book', sortOrder: firstSortOrder + 2),
      TaskCategory(id: fun, name: 'Fun', colorValue: 0xFF7C6CF2, iconKey: 'game', sortOrder: firstSortOrder + 3),
    ];

    TaskItem task(
      String id,
      String title, {
      int? at,
      int? minutes,
      required String category,
      Recurrence repeat = const Recurrence(type: RepeatType.daily),
      DateTime? from,
      List<String> steps = const [],
      String notes = '',
      bool remind = false,
      bool alarm = false,
      int priority = 0,
    }) => TaskItem(
      id: '$prefix$id',
      title: title,
      notes: notes,
      date: from ?? start,
      startMinutes: at,
      durationMinutes: minutes,
      categoryId: category,
      priority: priority,
      recurrence: repeat,
      reminderEnabled: remind && at != null,
      alarmStyle: alarm ? AlarmStyle.alarm : AlarmStyle.notification,
      subtasks: [for (final s in steps) Subtask(title: s)],
      createdAt: stamp,
      updatedAt: stamp,
    );

    Recurrence every(int days) => Recurrence(type: RepeatType.daily, interval: days);
    Recurrence weekly(Set<int> days, {int interval = 1}) =>
        Recurrence(type: RepeatType.weekly, weekdays: days, interval: interval);

    // Fortnightly tasks land on the coming Saturday, then every other one.
    final saturday = DateUtil.addDays(start, (DateTime.saturday - start.weekday) % 7);

    final tasks = <TaskItem>[
      // ---- Day frame
      task('wake', 'Up and out of bed', at: 9 * 60, minutes: 15, category: wellbeing,
          remind: true, alarm: true, priority: 2),
      task('stretch', 'Morning stretch', at: 9 * 60 + 15, minutes: 15, category: wellbeing,
          steps: ['Neck and shoulders', 'Back', 'Legs']),
      task('breakfast', 'Breakfast', at: 9 * 60 + 45, minutes: 20, category: wellbeing, remind: true),
      task('spending', 'Write down yesterday\'s spending', at: 10 * 60 + 10, minutes: 10, category: money),
      task('lunch', 'Lunch away from the desk', at: 13 * 60 + 30, minutes: 30, category: wellbeing),
      task('snack', 'Fruit and a glass of water', at: 16 * 60 + 30, minutes: 10, category: wellbeing),
      task('dinner', 'Dinner', at: 20 * 60, minutes: 30, category: wellbeing, remind: true),
      task('study', 'Learn something new', at: 20 * 60 + 30, minutes: 60, category: learning, remind: true,
          notes: 'A course, a language or a new skill.'),
      task('project', 'Side project', at: 21 * 60 + 30, minutes: 60, category: money, remind: true,
          steps: ['Pick one small step', 'Do it', 'Write down what comes next']),
      task('novel', 'Read a novel', at: 22 * 60 + 30, minutes: 45, category: fun),
      task('plan-tomorrow', 'Plan tomorrow', at: 23 * 60 + 30, minutes: 15, category: learning, remind: true),
      task('tidy', 'Tidy up and get ready for bed', at: 23 * 60 + 45, minutes: 10, category: wellbeing),
      task('bed', 'In bed', at: 23 * 60 + 55, minutes: 5, category: wellbeing, remind: true, priority: 2),

      // ---- Anytime habits
      task('water', 'Drink enough water', category: wellbeing),
      task('strength', 'Strength exercises', category: wellbeing, repeat: every(2)),
      task('plants', 'Water the plants', category: fun, repeat: every(3)),
      task('call', 'Call a friend or family', category: fun, repeat: weekly({DateTime.sunday})),
      task('language', 'Language practice', at: 17 * 60, minutes: 30, category: learning,
          repeat: weekly({DateTime.tuesday, DateTime.friday}),
          notes: 'Move to three days a week once it feels easy.'),
      task('recipe', 'Cook a new recipe', at: 11 * 60, minutes: 60, category: fun,
          repeat: weekly({DateTime.saturday})),
      task('declutter', 'Clear out one drawer', category: wellbeing, from: saturday,
          repeat: weekly({DateTime.saturday}, interval: 2)),
      task('day-trip', 'Go somewhere new', category: fun, from: saturday,
          repeat: weekly({DateTime.saturday}, interval: 2)),
      task('clean', 'Clean the house', at: 12 * 60, minutes: 30, category: wellbeing,
          repeat: weekly({DateTime.sunday})),
      task('games', 'Board games', category: fun,
          repeat: weekly({DateTime.saturday, DateTime.sunday})),
      task('movie', 'Movie night', category: fun,
          repeat: weekly({DateTime.wednesday, DateTime.sunday})),
      task('savings', 'Move money to savings', category: money,
          repeat: const Recurrence(type: RepeatType.monthly)),
    ];

    // ---- The walk grows by 10 minutes every two weeks, up to 60.
    for (var i = 0; i < walkMinutes.length; i++) {
      final m = walkMinutes[i];
      final from = DateUtil.addDays(start, i * walkPhaseDays);
      final last = i == walkMinutes.length - 1;
      tasks.add(task(
        'walk-$m',
        'Walk $m min and stretch',
        at: 18 * 60,
        minutes: m + 5,
        category: wellbeing,
        from: from,
        remind: true,
        repeat: Recurrence(
          type: RepeatType.daily,
          endDate: last ? null : DateUtil.addDays(from, walkPhaseDays - 1),
        ),
        steps: ['Walk $m min', 'Stretch 5 min'],
      ));
    }

    final notes = [
      Note(
        id: guideNoteId,
        title: 'Life plan',
        content: _guide,
        pinned: true,
        colorIndex: 1,
        tags: const ['life'],
        createdAt: stamp,
        updatedAt: stamp,
      ),
      Note(
        id: goalsNoteId,
        title: 'Goals',
        isChecklist: true,
        colorIndex: 2,
        tags: const ['life'],
        items: const [
          ChecklistItem(text: 'Save one month of expenses'),
          ChecklistItem(text: 'Finish an online course'),
          ChecklistItem(text: 'Hold a short chat in a new language'),
          ChecklistItem(text: 'Walk 60 minutes without a break'),
          ChecklistItem(text: 'Read six books'),
          ChecklistItem(text: 'Plan a weekend trip'),
        ],
        createdAt: stamp,
        updatedAt: stamp,
      ),
    ];

    return LifePlan._(cats, tasks, notes);
  }

  /// Adds the plan. Does nothing if it is already there.
  static Future<void> install(
    PlannerController planner,
    NotesController notes, {
    DateTime? today,
  }) async {
    if (installedIn(planner)) return;
    final order = planner.categories.isEmpty
        ? 0
        : planner.categories.map((c) => c.sortOrder).reduce((a, b) => a > b ? a : b) + 1;
    final plan = build(today ?? DateUtil.today(), firstSortOrder: order);
    for (final c in plan.categories) {
      await planner.saveCategory(c);
    }
    await planner.saveTasks(plan.tasks);
    for (final n in plan.notes) {
      if (notes.byId(n.id) == null) await notes.save(n, touch: false);
    }
  }

  /// Removes every task and category the plan added. Notes are kept, since
  /// they may have been written in since.
  static Future<void> remove(PlannerController planner) async {
    final ids = [for (final t in planner.tasks) if (isLifeId(t.id)) t.id];
    for (final id in ids) {
      await planner.deleteTask(id);
    }
    for (final c in [...planner.categories]) {
      if (isLifeId(c.id)) await planner.deleteCategory(c.id);
    }
  }

  static const _guide = '''This is a sample plan. Change it to fit your own days.

Wellbeing
Start the day with a stretch and a proper breakfast. Walk every day, starting at 20 minutes and adding 10 minutes every two weeks, up to 60. Do strength exercises every other day. Clean the house on Sunday. Be in bed by midnight.

Money
Write down what you spent the day before. Give your side project an hour each evening. Move some money to savings every month.

Learning
Spend an hour a day on a course or a new skill. Practice a language twice a week. Take 15 minutes each night to plan the next day.

Fun
Read a novel before bed. Watch a movie twice a week. Cook a new recipe on Saturday, and go somewhere new every other weekend.''';
}
