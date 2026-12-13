import 'dart:convert';

import '../core/utils/date_utils.dart';
import '../core/utils/ids.dart';
import '../data/models/recurrence.dart';
import '../data/models/task_item.dart';

/// How a planned reminder repeats once delivered.
enum ReminderRepeat { none, daily, weekly, monthly, yearly }

/// One notification to schedule. Produced by [ReminderPlanner], consumed by
/// the notification service. Kept free of plugin types so it can be tested.
class PlannedReminder {
  const PlannedReminder({
    required this.id,
    required this.fireAt,
    required this.repeat,
    required this.taskId,
    this.occurrenceKey,
  });

  final int id;
  final DateTime fireAt;
  final ReminderRepeat repeat;
  final String taskId;

  /// Date key of the occurrence, for one-shot reminders. Repeating reminders
  /// leave it null; the handler works out the date when it fires.
  final String? occurrenceKey;

  @override
  String toString() =>
      'PlannedReminder($id, $fireAt, $repeat, $taskId, $occurrenceKey)';
}

/// Payload stored in every task notification.
class ReminderPayload {
  const ReminderPayload({
    required this.taskId,
    this.dateKey,
    this.offsetMinutes = 0,
    this.checkIn = false,
  });

  /// A check-in prompt. [taskId] is then the planned task, or empty.
  const ReminderPayload.checkIn({this.taskId = '', this.dateKey})
    : offsetMinutes = 0,
      checkIn = true;

  final String taskId;
  final String? dateKey;
  final int offsetMinutes;
  final bool checkIn;

  bool get hasTask => taskId.isNotEmpty;

  String encode() => jsonEncode({
    't': checkIn ? 'checkin' : 'task',
    'id': taskId,
    'd': dateKey,
    'o': offsetMinutes,
  });

  static ReminderPayload? decode(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      final map = jsonDecode(raw);
      if (map is! Map) return null;
      if (map['t'] == 'checkin') {
        return ReminderPayload.checkIn(
          taskId: map['id'] as String? ?? '',
          dateKey: map['d'] as String?,
        );
      }
      if (map['t'] != 'task' || map['id'] is! String) return null;
      return ReminderPayload(
        taskId: map['id'] as String,
        dateKey: map['d'] as String?,
        offsetMinutes: (map['o'] as num?)?.toInt() ?? 0,
      );
    } catch (_) {
      return null;
    }
  }

  /// The day of the occurrence this notification is about, given when it
  /// was received.
  DateTime occurrenceDate(DateTime receivedAt) {
    if (dateKey != null) return DateUtil.parseKey(dateKey!);
    return DateUtil.dateOnly(receivedAt.add(Duration(minutes: offsetMinutes)));
  }
}

/// Works out which notifications a task needs.
///
/// Repeating tasks without an end date use the platform's repeating
/// notifications (so they keep ringing even if the app is not opened). The
/// first delivery is moved past occurrences that are already done or
/// skipped. Cases a simple repeat cannot express (an end date, an interval
/// such as every other day, the 29th to
/// 31st of a month, a reminder that crosses midnight) get up to
/// [maxConcrete] individual notifications instead; these are topped up each
/// time the app syncs.
abstract final class ReminderPlanner {
  static const int slotsPerTask = 32;
  static const int snoozeSlot = 31;
  static const int maxConcrete = 30;

  /// Fixed ids for app-level notifications.
  static const int focusId = 7;
  static const int dailyReviewId = 8;

  /// "Planned time is up" for the activity in progress.
  static const int timeUpId = 9;

  static int baseId(String taskId) =>
      (stableHash(taskId) & 0x3FFFFFF) * slotsPerTask;

  static int snoozeId(String taskId) => baseId(taskId) + snoozeSlot;

  /// All ids a task may use, so they can be cancelled.
  static Iterable<int> idsFor(String taskId) {
    final base = baseId(taskId);
    return List.generate(slotsPerTask, (i) => base + i);
  }

  static List<PlannedReminder> plan(
    TaskItem task, {
    required DateTime now,
    required bool Function(String dateKey) isHandled,
  }) {
    if (!task.hasReminder) return const [];
    final base = baseId(task.id);
    final today = DateUtil.dateOnly(now);
    final rec = task.recurrence;

    bool usable(DateTime day) {
      final fire = task.reminderTimeOn(day)!;
      return fire.isAfter(now) && !isHandled(DateUtil.key(day));
    }

    if (!rec.repeats) {
      if (!usable(task.date)) return const [];
      return [
        PlannedReminder(
          id: base,
          fireAt: task.reminderTimeOn(task.date)!,
          repeat: ReminderRepeat.none,
          taskId: task.id,
          occurrenceKey: DateUtil.key(task.date),
        ),
      ];
    }

    if (_canUseRepeating(task)) {
      switch (rec.type) {
        case RepeatType.daily:
          final next = _nextUsable(task, today, usable, maxDays: 30);
          if (next == null) return const [];
          return [_repeating(task, base, next, ReminderRepeat.daily)];
        case RepeatType.weekly:
          final result = <PlannedReminder>[];
          for (final weekday in rec.effectiveWeekdays(task.date)) {
            final next = _nextUsable(
              task,
              today,
              (d) => d.weekday == weekday && usable(d),
              maxDays: 60,
            );
            if (next != null) {
              result.add(
                _repeating(task, base + weekday, next, ReminderRepeat.weekly),
              );
            }
          }
          result.sort((a, b) => a.fireAt.compareTo(b.fireAt));
          return result;
        case RepeatType.monthly:
          final next = _nextUsable(task, today, usable, maxDays: 800);
          if (next == null) return const [];
          return [_repeating(task, base, next, ReminderRepeat.monthly)];
        case RepeatType.yearly:
          final next = _nextUsable(task, today, usable, maxDays: 3000);
          if (next == null) return const [];
          return [_repeating(task, base, next, ReminderRepeat.yearly)];
        case RepeatType.none:
          break;
      }
    }

    // Individual notifications for the next occurrences.
    final result = <PlannedReminder>[];
    var day = today.isBefore(task.date) ? task.date : today;
    for (var i = 0; i < 3660 && result.length < maxConcrete; i++) {
      final next = rec.nextOccurrence(task.date, day, maxDays: 3660);
      if (next == null) break;
      if (usable(next)) {
        result.add(
          PlannedReminder(
            id: base + result.length,
            fireAt: task.reminderTimeOn(next)!,
            repeat: ReminderRepeat.none,
            taskId: task.id,
            occurrenceKey: DateUtil.key(next),
          ),
        );
      }
      day = DateUtil.addDays(next, 1);
    }
    return result;
  }

  static bool _canUseRepeating(TaskItem task) {
    final rec = task.recurrence;
    if (rec.endDate != null) return false;
    // "Every 2 days" and the like have no platform repeat.
    if (rec.step > 1) return false;
    final start = task.startMinutes!;
    final fireMinutes = start - task.reminderOffsetMinutes;
    final crossesMidnight = fireMinutes < 0;
    switch (rec.type) {
      case RepeatType.daily:
      case RepeatType.weekly:
        // A day-of-week repeat still works when the reminder falls on the
        // previous evening: the weekday is taken from the fire time.
        return true;
      case RepeatType.monthly:
        return task.date.day <= 28 && !crossesMidnight;
      case RepeatType.yearly:
        final isLeapDay = task.date.month == 2 && task.date.day == 29;
        return !isLeapDay && !crossesMidnight;
      case RepeatType.none:
        return false;
    }
  }

  static DateTime? _nextUsable(
    TaskItem task,
    DateTime from,
    bool Function(DateTime day) ok, {
    required int maxDays,
  }) {
    final start = from.isBefore(task.date) ? task.date : from;
    for (var i = 0; i <= maxDays; i++) {
      final day = DateUtil.addDays(start, i);
      if (task.occursOn(day) && ok(day)) return day;
    }
    return null;
  }

  static PlannedReminder _repeating(
    TaskItem task,
    int id,
    DateTime day,
    ReminderRepeat repeat,
  ) => PlannedReminder(
    id: id,
    fireAt: task.reminderTimeOn(day)!,
    repeat: repeat,
    taskId: task.id,
  );

  /// Notification body, e.g. "Starts at 9:30 AM · 45m".
  static String bodyFor(TaskItem task, {bool use24h = false}) {
    final parts = <String>[];
    if (task.startMinutes != null) {
      final time = DateUtil.formatMinutes(task.startMinutes!, use24h: use24h);
      parts.add(
        task.reminderOffsetMinutes == 0 ? 'Starts now ($time)' : 'Starts at $time',
      );
    }
    if (task.durationMinutes != null && task.durationMinutes! > 0) {
      parts.add(DateUtil.formatDuration(task.durationMinutes!));
    }
    final summary = parts.join(' · ');
    final note = task.notes.trim();
    if (note.isEmpty) return summary;
    final firstLine = note.split('\n').first;
    return summary.isEmpty ? firstLine : '$summary\n$firstLine';
  }
}
