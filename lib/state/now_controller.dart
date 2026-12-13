import 'package:flutter/foundation.dart';

import '../core/utils/date_utils.dart';
import '../core/utils/ids.dart';
import '../data/models/activity.dart';
import '../data/models/occurrence.dart';
import '../data/repositories/repositories.dart';
import '../services/check_in_planner.dart';
import '../services/notification_service.dart';
import '../services/settings_store.dart';
import 'planner_controller.dart';

/// Tasks that would collide with the current activity, and how far to push
/// them so they start once it is finished.
class ShiftSuggestion {
  const ShiftSuggestion(this.minutes, this.instances);
  final int minutes;
  final List<TaskInstance> instances;
}

/// What happened when an activity ended.
class StopResult {
  const StopResult(this.activity, {this.completed = false});
  final Activity activity;

  /// The task's planned time was used up, so it was marked done.
  final bool completed;
}

/// Tracks what the user is doing right now. Time spent on a task counts
/// against its planned duration; once that is used up the task is done.
class NowController extends ChangeNotifier {
  NowController({
    required ActivityRepository activities,
    required this._planner,
    required this._reminders,
    required this._settings,
    DateTime Function()? clock,
  }) : _repo = activities,
       _clock = clock ?? DateTime.now {
    _planner.addListener(_onPlannerChanged);
  }

  final ActivityRepository _repo;
  final PlannerController _planner;
  final ReminderService _reminders;
  final AppSettings Function() _settings;
  final DateTime Function() _clock;

  List<Activity> _all = [];
  bool _loaded = false;

  bool get loaded => _loaded;
  Activity? get current {
    for (final a in _all.reversed) {
      if (a.running) return a;
    }
    return null;
  }

  Future<void> load() async {
    _all = await _repo.all();
    // Only one activity can run; older stray ones are closed.
    final running = _all.where((a) => a.running).toList();
    for (final a in running.take(running.length > 1 ? running.length - 1 : 0)) {
      await _save(a.copyWith(end: a.start));
    }
    _loaded = true;
    notifyListeners();
  }

  @override
  void dispose() {
    _planner.removeListener(_onPlannerChanged);
    super.dispose();
  }

  /// Activities that overlap [day], oldest first.
  List<Activity> on(DateTime day) {
    final now = _clock();
    return _all.where((a) => a.overlapWith(day, now) > Duration.zero).toList();
  }

  /// Time logged against the occurrence of [taskId] on [dateKey].
  Duration logged(String taskId, String dateKey) {
    final now = _clock();
    var total = Duration.zero;
    for (final a in _all) {
      if (a.taskId == taskId && a.dateKey == dateKey) total += a.elapsed(now);
    }
    return total;
  }

  /// Planned time not yet used, or null when the task has no duration.
  Duration? remaining(TaskInstance i) {
    final planned = i.task.durationMinutes;
    if (planned == null || planned <= 0) return null;
    return Duration(minutes: planned) - logged(i.task.id, i.dateKey);
  }

  bool isCurrent(TaskInstance i) {
    final c = current;
    return c != null && c.taskId == i.task.id && c.dateKey == i.dateKey;
  }

  /// Starts working on [instance], or on something not in the plan when
  /// only [title] is given. Whatever was running is ended first.
  Future<void> start({TaskInstance? instance, String? title, String? categoryId}) async {
    assert(instance != null || (title != null && title.trim().isNotEmpty));
    if (instance != null && isCurrent(instance)) return;
    await _endCurrent();
    final now = _clock();
    final activity = Activity(
      id: newId(),
      title: instance?.task.title ?? title!.trim(),
      start: now,
      taskId: instance?.task.id,
      dateKey: instance?.dateKey ?? DateUtil.key(now),
      categoryId: instance?.task.categoryId ?? categoryId,
    );
    _all.add(activity);
    await _repo.upsert(activity);
    notifyListeners();
    await _reminders.cancelTimeUp();
    if (instance != null) {
      final left = remaining(instance);
      if (left != null && left > Duration.zero) {
        await _reminders.scheduleTimeUp(instance.task, instance.date, now.add(left));
      }
    }
    await syncCheckIns();
  }

  /// Ends the current activity. If that uses up the task's planned time,
  /// the task is marked done.
  Future<StopResult?> stop() async {
    final result = await _endCurrent();
    await _reminders.cancelTimeUp();
    await syncCheckIns();
    return result;
  }

  /// Ends the current activity and marks its task done.
  Future<StopResult?> finish() async {
    final c = current;
    final result = await _endCurrent(forceDone: true);
    await _reminders.cancelTimeUp();
    await syncCheckIns();
    return result ?? (c == null ? null : StopResult(c));
  }

  Future<void> delete(Activity a) async {
    _all.removeWhere((x) => x.id == a.id);
    await _repo.delete(a.id);
    notifyListeners();
    if (a.running) {
      await _reminders.cancelTimeUp();
      await syncCheckIns();
    }
  }

  Future<StopResult?> _endCurrent({bool forceDone = false}) async {
    final c = current;
    if (c == null) return null;
    final ended = c.copyWith(end: _clock());
    await _save(ended);
    notifyListeners();
    final task = c.taskId == null ? null : _planner.taskById(c.taskId!);
    if (task == null || c.dateKey == null) return StopResult(ended);
    final day = DateUtil.parseKey(c.dateKey!);
    if (_planner.isDone(task.id, c.dateKey!)) return StopResult(ended);
    final left = remaining(TaskInstance(task: task, date: day));
    // A minute of slack so stopping right on time still counts.
    final usedUp = left != null && left <= const Duration(minutes: 1);
    if (forceDone || usedUp) {
      await _planner.setDone(task, day, true);
      return StopResult(ended, completed: true);
    }
    return StopResult(ended);
  }

  Future<void> _save(Activity a) async {
    final i = _all.indexWhere((x) => x.id == a.id);
    if (i >= 0) _all[i] = a;
    await _repo.upsert(a);
  }

  /// A task marked done elsewhere stops being the current activity.
  void _onPlannerChanged() {
    final c = current;
    if (c == null || c.taskId == null || c.dateKey == null) return;
    final task = _planner.taskById(c.taskId!);
    if (task == null || _planner.isDone(c.taskId!, c.dateKey!)) {
      _save(c.copyWith(end: _clock())).then((_) {
        notifyListeners();
        _reminders.cancelTimeUp();
        syncCheckIns();
      });
    }
  }

  /// Timed tasks today that would clash with the current activity.
  ShiftSuggestion? suggestShift() {
    final now = _clock();
    final c = current;
    var freeAt = now;
    String? currentKey;
    if (c != null && c.taskId != null && c.dateKey != null) {
      final task = _planner.taskById(c.taskId!);
      if (task != null) {
        currentKey = TaskOccurrence.keyFor(task.id, c.dateKey!);
        final left = remaining(TaskInstance(task: task, date: DateUtil.parseKey(c.dateKey!)));
        if (left != null && left > Duration.zero) freeAt = now.add(left);
      }
    }
    final candidates = _planner.instancesFor(now).where((i) {
      if (i.done || i.start == null) return false;
      if (TaskOccurrence.keyFor(i.task.id, i.dateKey) == currentKey) return false;
      if (logged(i.task.id, i.dateKey) > Duration.zero) return false;
      // Long-missed tasks are left alone; only recent and upcoming ones move.
      return !i.start!.isBefore(now.subtract(const Duration(minutes: 90)));
    }).toList();
    final clashing = candidates.where((i) => i.start!.isBefore(freeAt)).toList();
    if (clashing.isEmpty) return null;
    final first = clashing.first.start!;
    var minutes = freeAt.difference(first).inMinutes;
    minutes = ((minutes + 4) ~/ 5) * 5;
    if (minutes < 10) return null;
    return ShiftSuggestion(
      minutes,
      candidates.where((i) => !i.start!.isBefore(first)).toList(),
    );
  }

  /// Reschedules the check-in prompts around the current plan.
  Future<void> syncCheckIns() async {
    final settings = _settings();
    final now = _clock();
    final c = current;
    DateTime? busyUntil;
    if (c != null && c.taskId != null && c.dateKey != null) {
      final task = _planner.taskById(c.taskId!);
      if (task != null) {
        final left = remaining(TaskInstance(task: task, date: DateUtil.parseKey(c.dateKey!)));
        if (left != null && left > Duration.zero) busyUntil = now.add(left);
      }
    }
    final slots = CheckInPlanner.plan(
      now: now,
      settings: settings,
      busyUntil: busyUntil,
      runningTitle: c?.title,
      plannedAt: (at) {
        for (final i in _planner.instancesFor(at)) {
          if (i.done || i.start == null) continue;
          final end = i.end!.isAfter(i.start!) ? i.end! : i.start!.add(const Duration(minutes: 15));
          if (!at.isBefore(i.start!) && at.isBefore(end)) return i;
        }
        return null;
      },
    );
    await _reminders.syncCheckIns(slots, use24h: settings.use24h);
  }

  /// Recently used free-form activities, most recent first, for quick picks.
  List<String> recentOther({int limit = 6}) {
    final seen = <String>{};
    final out = <String>[];
    for (final a in _all.reversed) {
      if (a.taskId != null) continue;
      if (seen.add(a.title.toLowerCase())) out.add(a.title);
      if (out.length == limit) break;
    }
    return out;
  }

  /// Total minutes per title on [day], largest first.
  List<MapEntry<String, Duration>> totalsOn(DateTime day) {
    final now = _clock();
    final map = <String, Duration>{};
    for (final a in on(day)) {
      map[a.title] = (map[a.title] ?? Duration.zero) + a.overlapWith(day, now);
    }
    return map.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
  }
}
