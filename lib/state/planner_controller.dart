import 'package:flutter/foundation.dart';

import '../core/utils/date_utils.dart';
import '../core/utils/ids.dart';
import '../data/models/category.dart';
import '../data/models/occurrence.dart';
import '../data/models/recurrence.dart';
import '../data/models/routine.dart';
import '../data/models/task_item.dart';
import '../data/repositories/repositories.dart';
import '../services/notification_service.dart';

/// Everything removed by a delete, so it can be undone.
class DeletedTask {
  const DeletedTask(this.task, this.occurrences, [this.checks = const []]);
  final TaskItem task;
  final List<TaskOccurrence> occurrences;
  final List<SubtaskChecks> checks;
}

/// What [PlannerController.shiftLater] changed.
class ShiftUndo {
  final List<TaskItem> retimed = [];
  final List<TaskInstance> skipped = [];
  final List<String> created = [];
  bool get isEmpty => retimed.isEmpty && created.isEmpty;
}

/// Day completion figures used by the header, calendar and insights.
class DayProgress {
  const DayProgress(this.done, this.total);
  final int done;
  final int total;
  double get ratio => total == 0 ? 0 : done / total;
  bool get complete => total > 0 && done == total;
}

/// Owns tasks, categories and their per-day state, and keeps reminders in
/// step with every change.
class PlannerController extends ChangeNotifier {
  PlannerController({
    required TaskRepository tasks,
    required CategoryRepository categories,
    required this._reminders,
  }) : _tasksRepo = tasks,
       _categoriesRepo = categories;

  final TaskRepository _tasksRepo;
  final CategoryRepository _categoriesRepo;
  final ReminderService _reminders;

  List<TaskItem> _tasks = [];
  List<TaskCategory> _categories = [];
  final Map<String, TaskOccurrence> _occurrences = {};
  final Map<String, SubtaskChecks> _checks = {};
  DateTime _selectedDate = DateUtil.today();
  bool _loaded = false;

  List<TaskItem> get tasks => List.unmodifiable(_tasks);
  List<TaskCategory> get categories => List.unmodifiable(_categories);
  DateTime get selectedDate => _selectedDate;
  bool get loaded => _loaded;

  Future<void> load() async {
    _tasks = await _tasksRepo.all();
    _categories = await _categoriesRepo.all();
    _occurrences
      ..clear()
      ..addEntries(
        (await _tasksRepo.occurrences()).map((o) => MapEntry(o.mapKey, o)),
      );
    _checks
      ..clear()
      ..addEntries(
        (await _tasksRepo.subtaskChecks()).map((c) => MapEntry(c.mapKey, c)),
      );
    _loaded = true;
    notifyListeners();
  }

  /// Re-reads storage (after a restore, or when a notification action
  /// changed data in the background) and re-syncs reminders.
  Future<void> reload({bool resync = true}) async {
    await load();
    if (resync) await syncAllReminders();
  }

  Future<void> syncAllReminders() =>
      _reminders.syncAll(_tasks, (taskId, key) => isHandled(taskId, key));

  void selectDate(DateTime d) {
    final day = DateUtil.dateOnly(d);
    if (DateUtil.isSameDay(day, _selectedDate)) return;
    _selectedDate = day;
    notifyListeners();
  }

  // ---- Lookups -------------------------------------------------------------

  TaskItem? taskById(String id) {
    for (final t in _tasks) {
      if (t.id == id) return t;
    }
    return null;
  }

  TaskCategory? categoryById(String? id) {
    if (id == null) return null;
    for (final c in _categories) {
      if (c.id == id) return c;
    }
    return null;
  }

  OccurrenceStatus? statusOf(String taskId, String dateKey) =>
      _occurrences[TaskOccurrence.keyFor(taskId, dateKey)]?.status;

  bool isDone(String taskId, String dateKey) =>
      statusOf(taskId, dateKey) == OccurrenceStatus.done;

  bool isHandled(String taskId, String dateKey) =>
      statusOf(taskId, dateKey) != null;

  /// Whether subtask [index] of [task] is ticked on [day]. Repeating tasks
  /// keep separate ticks for each day; one-off tasks keep them on the task.
  bool subtaskDone(TaskItem task, int index, DateTime day) {
    if (index < 0 || index >= task.subtasks.length) return false;
    if (!task.repeats) return task.subtasks[index].done;
    final c = _checks[TaskOccurrence.keyFor(task.id, DateUtil.key(day))];
    return c?.checked.contains(index) ?? false;
  }

  int subtasksDoneOn(TaskItem task, DateTime day) {
    var n = 0;
    for (var i = 0; i < task.subtasks.length; i++) {
      if (subtaskDone(task, i, day)) n++;
    }
    return n;
  }

  /// Tasks on [day], in display order. Skipped occurrences are left out.
  List<TaskInstance> instancesFor(DateTime day, {String? categoryId}) {
    final key = DateUtil.key(day);
    final list = <TaskInstance>[];
    for (final t in _tasks) {
      if (categoryId != null && t.categoryId != categoryId) continue;
      if (!t.occursOn(day)) continue;
      final status = statusOf(t.id, key);
      if (status == OccurrenceStatus.skipped) continue;
      list.add(
        TaskInstance(
          task: t,
          date: DateUtil.dateOnly(day),
          done: status == OccurrenceStatus.done,
        ),
      );
    }
    list.sort(TaskInstance.compare);
    return list;
  }

  DayProgress progressFor(DateTime day) {
    final list = instancesFor(day);
    return DayProgress(list.where((i) => i.done).length, list.length);
  }

  /// One-off tasks from the last [lookbackDays] days that were not done.
  List<TaskInstance> overdue({DateTime? today, int lookbackDays = 30}) {
    final t0 = DateUtil.dateOnly(today ?? DateTime.now());
    final from = DateUtil.addDays(t0, -lookbackDays);
    final list = <TaskInstance>[];
    for (final t in _tasks) {
      if (t.repeats) continue;
      if (!t.date.isBefore(t0) || t.date.isBefore(from)) continue;
      if (isHandled(t.id, DateUtil.key(t.date))) continue;
      list.add(TaskInstance(task: t, date: t.date));
    }
    list.sort((a, b) {
      final c = a.date.compareTo(b.date);
      return c != 0 ? c : TaskInstance.compare(a, b);
    });
    return list;
  }

  /// The next timed, not-done task from [now] today.
  TaskInstance? upNext({DateTime? now}) {
    final n = now ?? DateTime.now();
    for (final i in instancesFor(n)) {
      if (i.done || i.task.startMinutes == null) continue;
      final end = i.end!;
      final relevantEnd = i.task.durationMinutes == null
          ? i.start!.add(const Duration(minutes: 1))
          : end;
      if (relevantEnd.isAfter(n)) return i;
    }
    return null;
  }

  List<TaskItem> search(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return const [];
    return _tasks
        .where(
          (t) =>
              t.title.toLowerCase().contains(q) ||
              t.notes.toLowerCase().contains(q) ||
              t.subtasks.any((s) => s.title.toLowerCase().contains(q)),
        )
        .toList()
      ..sort((a, b) => b.date.compareTo(a.date));
  }

  // ---- Task changes --------------------------------------------------------

  Future<void> saveTask(TaskItem task) async {
    final updated = task.copyWith(updatedAt: DateTime.now());
    await _tasksRepo.upsert(updated);
    final i = _tasks.indexWhere((t) => t.id == updated.id);
    if (i >= 0) {
      _tasks[i] = updated;
    } else {
      _tasks.add(updated);
    }
    notifyListeners();
    await _sync(updated);
  }

  Future<void> saveTasks(List<TaskItem> list) async {
    if (list.isEmpty) return;
    await _tasksRepo.upsertAll(list);
    for (final t in list) {
      final i = _tasks.indexWhere((x) => x.id == t.id);
      if (i >= 0) {
        _tasks[i] = t;
      } else {
        _tasks.add(t);
      }
    }
    notifyListeners();
    for (final t in list) {
      await _sync(t);
    }
  }

  Future<DeletedTask?> deleteTask(String id) async {
    final task = taskById(id);
    if (task == null) return null;
    final occ = _occurrences.values.where((o) => o.taskId == id).toList();
    final checks = _checks.values.where((c) => c.taskId == id).toList();
    await _tasksRepo.delete(id);
    _tasks.removeWhere((t) => t.id == id);
    _occurrences.removeWhere((_, o) => o.taskId == id);
    _checks.removeWhere((_, c) => c.taskId == id);
    notifyListeners();
    await _reminders.cancelTask(id);
    return DeletedTask(task, occ, checks);
  }

  Future<void> restoreTask(DeletedTask deleted) async {
    await _tasksRepo.upsert(deleted.task);
    await _tasksRepo.setOccurrences(deleted.occurrences);
    await _tasksRepo.setAllSubtaskChecks(deleted.checks);
    _tasks.add(deleted.task);
    for (final o in deleted.occurrences) {
      _occurrences[o.mapKey] = o;
    }
    for (final c in deleted.checks) {
      _checks[c.mapKey] = c;
    }
    notifyListeners();
    await _sync(deleted.task);
  }

  Future<void> setDone(TaskItem task, DateTime day, bool done) async {
    final key = DateUtil.key(day);
    if (done) {
      final occ = TaskOccurrence(
        taskId: task.id,
        dateKey: key,
        status: OccurrenceStatus.done,
        updatedAt: DateTime.now(),
      );
      await _tasksRepo.setOccurrence(occ);
      _occurrences[occ.mapKey] = occ;
    } else {
      await _tasksRepo.clearOccurrence(task.id, key);
      _occurrences.remove(TaskOccurrence.keyFor(task.id, key));
    }
    notifyListeners();
    await _sync(task);
  }

  Future<void> toggleDone(TaskInstance i) => setDone(i.task, i.date, !i.done);

  /// Hides one occurrence of a repeating task.
  Future<void> skipOccurrence(TaskItem task, DateTime day) async {
    final occ = TaskOccurrence(
      taskId: task.id,
      dateKey: DateUtil.key(day),
      status: OccurrenceStatus.skipped,
      updatedAt: DateTime.now(),
    );
    await _tasksRepo.setOccurrence(occ);
    _occurrences[occ.mapKey] = occ;
    notifyListeners();
    await _sync(task);
  }

  Future<void> unskipOccurrence(TaskItem task, DateTime day) =>
      setDone(task, day, false);

  /// Moves an occurrence to another day. One-off tasks are moved; for a
  /// repeating task the occurrence is skipped and a one-off copy is made.
  Future<void> moveOccurrence(TaskInstance i, DateTime to) async {
    final day = DateUtil.dateOnly(to);
    if (!i.task.repeats) {
      await saveTask(i.task.copyWith(date: day));
      return;
    }
    await skipOccurrence(i.task, i.date);
    final now = DateTime.now();
    await saveTask(
      i.task.copyWith(
        id: newId(),
        date: day,
        recurrence: const Recurrence(),
        subtasks: i.task.subtasks.map((s) => s.copyWith(done: false)).toList(),
        createdAt: now,
      ),
    );
  }

  Future<TaskItem> duplicateTask(TaskItem task, {DateTime? onDate}) async {
    final now = DateTime.now();
    final copy = task.copyWith(
      id: newId(),
      date: onDate ?? task.date,
      title: onDate == null ? '${task.title} (copy)' : task.title,
      createdAt: now,
      updatedAt: now,
    );
    await saveTask(copy);
    return copy;
  }

  /// Ticks or unticks a subtask. For a repeating task pass the [day] of the
  /// occurrence; the tick then applies to that day only.
  Future<void> toggleSubtask(TaskItem task, int index, {DateTime? day}) async {
    if (index < 0 || index >= task.subtasks.length) return;
    if (task.repeats && day != null) {
      final key = DateUtil.key(day);
      final mapKey = TaskOccurrence.keyFor(task.id, key);
      final checked = {...?_checks[mapKey]?.checked};
      if (!checked.remove(index)) checked.add(index);
      final record = SubtaskChecks(taskId: task.id, dateKey: key, checked: checked);
      await _tasksRepo.setSubtaskChecks(record);
      if (checked.isEmpty) {
        _checks.remove(mapKey);
      } else {
        _checks[mapKey] = record;
      }
      notifyListeners();
      return;
    }
    final subs = [...task.subtasks];
    subs[index] = subs[index].copyWith(done: !subs[index].done);
    await saveTask(task.copyWith(subtasks: subs));
  }

  /// Moves [list] (occurrences on one day) [minutes] later. One-off tasks
  /// are retimed; a repeating task gets a one-off copy for that day and the
  /// usual occurrence is skipped. Returns what is needed to undo it.
  Future<ShiftUndo> shiftLater(List<TaskInstance> list, int minutes) async {
    final undo = ShiftUndo();
    final now = DateTime.now();
    for (final i in list) {
      final start = i.task.startMinutes;
      if (start == null || start + minutes >= 24 * 60) continue;
      if (!i.task.repeats) {
        undo.retimed.add(i.task);
        await saveTask(i.task.copyWith(startMinutes: start + minutes));
        continue;
      }
      await skipOccurrence(i.task, i.date);
      undo.skipped.add(i);
      final copy = i.task.copyWith(
        id: newId(),
        date: i.date,
        startMinutes: start + minutes,
        recurrence: const Recurrence(),
        subtasks: i.task.subtasks.map((s) => s.copyWith(done: false)).toList(),
        createdAt: now,
      );
      undo.created.add(copy.id);
      await saveTask(copy);
    }
    return undo;
  }

  Future<void> undoShift(ShiftUndo undo) async {
    for (final id in undo.created) {
      await deleteTask(id);
    }
    for (final i in undo.skipped) {
      await unskipOccurrence(i.task, i.date);
    }
    for (final t in undo.retimed) {
      await saveTask(t);
    }
  }

  /// Copies the one-off tasks of [from] onto [to]. Returns how many.
  Future<int> copyDay(DateTime from, DateTime to) async {
    final now = DateTime.now();
    final copies = instancesFor(from)
        .where((i) => !i.task.repeats)
        .map(
          (i) => i.task.copyWith(
            id: newId(),
            date: DateUtil.dateOnly(to),
            subtasks: i.task.subtasks
                .map((s) => s.copyWith(done: false))
                .toList(),
            createdAt: now,
            updatedAt: now,
          ),
        )
        .toList();
    await saveTasks(copies);
    return copies.length;
  }

  /// Adds a routine's items to each of [dates]. Items already on a day (same
  /// title and start time) are not added twice. Returns tasks created.
  Future<int> applyRoutine(Routine routine, Iterable<DateTime> dates) async {
    final now = DateTime.now();
    final created = <TaskItem>[];
    for (final date in dates) {
      final existing = instancesFor(date);
      for (final item in routine.items) {
        final dup = existing.any(
          (e) =>
              e.task.title.trim().toLowerCase() ==
                  item.title.trim().toLowerCase() &&
              e.task.startMinutes == item.startMinutes,
        );
        if (dup || item.title.trim().isEmpty) continue;
        created.add(item.toTask(date, now: now));
      }
    }
    await saveTasks(created);
    return created.length;
  }

  Future<void> _sync(TaskItem task) =>
      _reminders.syncTask(task, (key) => isHandled(task.id, key));

  Future<void> snooze(TaskItem task, DateTime occurrence, int minutes) =>
      _reminders.snooze(task, occurrence, minutes);

  // ---- Categories ----------------------------------------------------------

  Future<void> saveCategory(TaskCategory c) async {
    await _categoriesRepo.upsert(c);
    final i = _categories.indexWhere((x) => x.id == c.id);
    if (i >= 0) {
      _categories[i] = c;
    } else {
      _categories.add(c);
    }
    _categories.sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    notifyListeners();
  }

  Future<void> deleteCategory(String id) async {
    await _categoriesRepo.delete(id);
    _categories.removeWhere((c) => c.id == id);
    _tasks = [
      for (final t in _tasks)
        t.categoryId == id ? t.copyWith(clearCategory: true) : t,
    ];
    notifyListeners();
  }

  /// Moves a category; [newIndex] is its index after removal from
  /// [oldIndex] (as ReorderableListView.onReorderItem reports it).
  Future<void> reorderCategories(int oldIndex, int newIndex) async {
    final list = [..._categories];
    final item = list.removeAt(oldIndex);
    list.insert(newIndex.clamp(0, list.length), item);
    _categories = [
      for (var i = 0; i < list.length; i++) list[i].copyWith(sortOrder: i),
    ];
    notifyListeners();
    await _categoriesRepo.upsertAll(_categories);
  }

  int taskCountForCategory(String id) =>
      _tasks.where((t) => t.categoryId == id).length;
}
