import '../../core/utils/date_utils.dart';

/// A stretch of time spent on something: one of the user's tasks, or
/// anything else they typed in. The running activity has no [end].
class Activity {
  const Activity({
    required this.id,
    required this.title,
    required this.start,
    this.end,
    this.taskId,
    this.dateKey,
    this.categoryId,
  });

  final String id;
  final String title;
  final DateTime start;
  final DateTime? end;

  /// The task this time counts towards, if any.
  final String? taskId;

  /// The day of the task occurrence it counts towards.
  final String? dateKey;
  final String? categoryId;

  bool get running => end == null;

  Duration elapsed(DateTime now) {
    final d = (end ?? now).difference(start);
    return d.isNegative ? Duration.zero : d;
  }

  /// The part of this activity that falls on [day].
  Duration overlapWith(DateTime day, DateTime now) {
    final from = DateUtil.dateOnly(day);
    final to = DateUtil.addDays(from, 1);
    final s = start.isAfter(from) ? start : from;
    final stop = end ?? now;
    final e = stop.isBefore(to) ? stop : to;
    return e.isAfter(s) ? e.difference(s) : Duration.zero;
  }

  Activity copyWith({DateTime? end, String? title}) => Activity(
    id: id,
    title: title ?? this.title,
    start: start,
    end: end ?? this.end,
    taskId: taskId,
    dateKey: dateKey,
    categoryId: categoryId,
  );

  Map<String, Object?> toRow() => {
    'id': id,
    'title': title,
    'start_ms': start.millisecondsSinceEpoch,
    'end_ms': end?.millisecondsSinceEpoch,
    'task_id': taskId,
    'date': dateKey,
    'category_id': categoryId,
  };

  factory Activity.fromRow(Map<String, Object?> row) => Activity(
    id: row['id'] as String,
    title: row['title'] as String? ?? '',
    start: DateTime.fromMillisecondsSinceEpoch((row['start_ms'] as num).toInt()),
    end: row['end_ms'] == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch((row['end_ms'] as num).toInt()),
    taskId: row['task_id'] as String?,
    dateKey: row['date'] as String?,
    categoryId: row['category_id'] as String?,
  );
}
