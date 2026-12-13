import '../../core/utils/date_utils.dart';
import 'task_item.dart';

enum OccurrenceStatus { done, skipped }

/// The state of one day's occurrence of a task (done, or skipped for a
/// repeating task). Occurrences with no record are simply pending.
class TaskOccurrence {
  const TaskOccurrence({
    required this.taskId,
    required this.dateKey,
    required this.status,
    required this.updatedAt,
  });

  final String taskId;
  final String dateKey;
  final OccurrenceStatus status;
  final DateTime updatedAt;

  String get mapKey => keyFor(taskId, dateKey);

  static String keyFor(String taskId, String dateKey) => '$taskId|$dateKey';

  Map<String, Object?> toRow() => {
    'task_id': taskId,
    'date': dateKey,
    'status': status.name,
    'updated_at': updatedAt.millisecondsSinceEpoch,
  };

  factory TaskOccurrence.fromRow(Map<String, Object?> row) => TaskOccurrence(
    taskId: row['task_id'] as String,
    dateKey: row['date'] as String,
    status: OccurrenceStatus.values.firstWhere(
      (s) => s.name == row['status'],
      orElse: () => OccurrenceStatus.done,
    ),
    updatedAt: DateTime.fromMillisecondsSinceEpoch(
      (row['updated_at'] as num?)?.toInt() ?? 0,
    ),
  );
}

/// Which subtasks of a repeating task are ticked on one day. One-off tasks
/// keep their ticks on the task itself.
class SubtaskChecks {
  const SubtaskChecks({
    required this.taskId,
    required this.dateKey,
    required this.checked,
  });

  final String taskId;
  final String dateKey;

  /// Indexes into the task's subtasks.
  final Set<int> checked;

  String get mapKey => TaskOccurrence.keyFor(taskId, dateKey);

  Map<String, Object?> toRow() => {
    'task_id': taskId,
    'date': dateKey,
    'checked': (checked.toList()..sort()).join(','),
  };

  factory SubtaskChecks.fromRow(Map<String, Object?> row) => SubtaskChecks(
    taskId: row['task_id'] as String,
    dateKey: row['date'] as String,
    checked: ((row['checked'] as String?) ?? '')
        .split(',')
        .map((e) => int.tryParse(e.trim()))
        .whereType<int>()
        .toSet(),
  );
}

/// A task as it appears on a particular day.
class TaskInstance {
  const TaskInstance({
    required this.task,
    required this.date,
    this.done = false,
  });

  final TaskItem task;
  final DateTime date;
  final bool done;

  String get dateKey => DateUtil.key(date);
  DateTime? get start => task.startOn(date);

  DateTime? get end {
    final s = start;
    if (s == null) return null;
    return s.add(Duration(minutes: task.durationMinutes ?? 0));
  }

  /// Ordering for a day: anytime tasks first, then by start time, then by
  /// priority (high first) and title.
  static int compare(TaskInstance a, TaskInstance b) {
    final sa = a.task.startMinutes;
    final sb = b.task.startMinutes;
    if (sa == null && sb != null) return -1;
    if (sa != null && sb == null) return 1;
    if (sa != null && sb != null && sa != sb) return sa.compareTo(sb);
    final p = b.task.priority.compareTo(a.task.priority);
    if (p != 0) return p;
    return a.task.title.toLowerCase().compareTo(b.task.title.toLowerCase());
  }
}
