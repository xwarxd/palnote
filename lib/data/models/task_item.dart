import 'dart:convert';

import '../../core/utils/date_utils.dart';
import 'recurrence.dart';

enum AlarmStyle {
  /// A regular notification with the default sound.
  notification,

  /// A loud, full-screen alarm that keeps ringing until handled.
  alarm,
}

class Subtask {
  const Subtask({required this.title, this.done = false});

  final String title;
  final bool done;

  Subtask copyWith({String? title, bool? done}) =>
      Subtask(title: title ?? this.title, done: done ?? this.done);

  Map<String, Object?> toJson() => {'title': title, 'done': done};

  factory Subtask.fromJson(Map<String, Object?> json) => Subtask(
    title: json['title'] as String? ?? '',
    done: json['done'] as bool? ?? false,
  );

  @override
  bool operator ==(Object other) =>
      other is Subtask && other.title == title && other.done == done;

  @override
  int get hashCode => Object.hash(title, done);
}

/// A planned task. One-off tasks happen on [date]; repeating tasks start on
/// [date] and follow [recurrence].
class TaskItem {
  const TaskItem({
    required this.id,
    required this.title,
    required this.date,
    this.notes = '',
    this.startMinutes,
    this.durationMinutes,
    this.categoryId,
    this.priority = 0,
    this.recurrence = const Recurrence(),
    this.reminderEnabled = false,
    this.reminderOffsetMinutes = 0,
    this.alarmStyle = AlarmStyle.notification,
    this.subtasks = const [],
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String title;
  final String notes;

  /// Start date (midnight, local time).
  final DateTime date;

  /// Minutes past midnight, or null for an "anytime" task.
  final int? startMinutes;
  final int? durationMinutes;
  final String? categoryId;

  /// 0 = low, 1 = medium, 2 = high.
  final int priority;
  final Recurrence recurrence;
  final bool reminderEnabled;

  /// How many minutes before the start time to remind.
  final int reminderOffsetMinutes;
  final AlarmStyle alarmStyle;
  final List<Subtask> subtasks;
  final DateTime createdAt;
  final DateTime updatedAt;

  bool get isTimed => startMinutes != null;
  bool get repeats => recurrence.repeats;
  bool get hasReminder => reminderEnabled && startMinutes != null;

  int? get endMinutes =>
      startMinutes == null ? null : startMinutes! + (durationMinutes ?? 0);

  bool occursOn(DateTime day) => recurrence.occursOn(date, day);

  /// When the reminder for the occurrence on [day] should fire.
  DateTime? reminderTimeOn(DateTime day) {
    if (!hasReminder) return null;
    return DateUtil.atMinutes(day, startMinutes! - reminderOffsetMinutes);
  }

  DateTime? startOn(DateTime day) =>
      startMinutes == null ? null : DateUtil.atMinutes(day, startMinutes!);

  TaskItem copyWith({
    String? id,
    String? title,
    String? notes,
    DateTime? date,
    int? startMinutes,
    bool clearStart = false,
    int? durationMinutes,
    bool clearDuration = false,
    String? categoryId,
    bool clearCategory = false,
    int? priority,
    Recurrence? recurrence,
    bool? reminderEnabled,
    int? reminderOffsetMinutes,
    AlarmStyle? alarmStyle,
    List<Subtask>? subtasks,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return TaskItem(
      id: id ?? this.id,
      title: title ?? this.title,
      notes: notes ?? this.notes,
      date: date ?? this.date,
      startMinutes: clearStart ? null : (startMinutes ?? this.startMinutes),
      durationMinutes:
          clearDuration ? null : (durationMinutes ?? this.durationMinutes),
      categoryId: clearCategory ? null : (categoryId ?? this.categoryId),
      priority: priority ?? this.priority,
      recurrence: recurrence ?? this.recurrence,
      reminderEnabled: reminderEnabled ?? this.reminderEnabled,
      reminderOffsetMinutes:
          reminderOffsetMinutes ?? this.reminderOffsetMinutes,
      alarmStyle: alarmStyle ?? this.alarmStyle,
      subtasks: subtasks ?? this.subtasks,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  /// Database row.
  Map<String, Object?> toRow() => {
    'id': id,
    'title': title,
    'notes': notes,
    'date': DateUtil.key(date),
    'start_minutes': startMinutes,
    'duration_minutes': durationMinutes,
    'category_id': categoryId,
    'priority': priority,
    'recurrence': jsonEncode(recurrence.toJson()),
    'reminder_enabled': reminderEnabled ? 1 : 0,
    'reminder_offset': reminderOffsetMinutes,
    'alarm_style': alarmStyle.name,
    'subtasks': jsonEncode(subtasks.map((s) => s.toJson()).toList()),
    'created_at': createdAt.millisecondsSinceEpoch,
    'updated_at': updatedAt.millisecondsSinceEpoch,
  };

  factory TaskItem.fromRow(Map<String, Object?> row) => TaskItem(
    id: row['id'] as String,
    title: row['title'] as String,
    notes: row['notes'] as String? ?? '',
    date: DateUtil.parseKey(row['date'] as String),
    startMinutes: (row['start_minutes'] as num?)?.toInt(),
    durationMinutes: (row['duration_minutes'] as num?)?.toInt(),
    categoryId: row['category_id'] as String?,
    priority: (row['priority'] as num?)?.toInt() ?? 0,
    recurrence: Recurrence.fromJson(
      _decodeMap(row['recurrence'] as String?),
    ),
    reminderEnabled: (row['reminder_enabled'] as num?) == 1,
    reminderOffsetMinutes: (row['reminder_offset'] as num?)?.toInt() ?? 0,
    alarmStyle: AlarmStyle.values.firstWhere(
      (a) => a.name == row['alarm_style'],
      orElse: () => AlarmStyle.notification,
    ),
    subtasks: _decodeList(row['subtasks'] as String?)
        .map((e) => Subtask.fromJson(Map<String, Object?>.from(e as Map)))
        .toList(),
    createdAt: DateTime.fromMillisecondsSinceEpoch(
      (row['created_at'] as num?)?.toInt() ?? 0,
    ),
    updatedAt: DateTime.fromMillisecondsSinceEpoch(
      (row['updated_at'] as num?)?.toInt() ?? 0,
    ),
  );

  /// Portable JSON for backups.
  Map<String, Object?> toJson() {
    final row = toRow();
    row['recurrence'] = recurrence.toJson();
    row['subtasks'] = subtasks.map((s) => s.toJson()).toList();
    return row;
  }

  factory TaskItem.fromJson(Map<String, Object?> json) {
    final row = Map<String, Object?>.from(json);
    if (row['recurrence'] is Map) {
      row['recurrence'] = jsonEncode(row['recurrence']);
    }
    if (row['subtasks'] is List) {
      row['subtasks'] = jsonEncode(row['subtasks']);
    }
    return TaskItem.fromRow(row);
  }

  static Map<String, Object?>? _decodeMap(String? s) {
    if (s == null || s.isEmpty) return null;
    final v = jsonDecode(s);
    return v is Map ? Map<String, Object?>.from(v) : null;
  }

  static List<Object?> _decodeList(String? s) {
    if (s == null || s.isEmpty) return const [];
    final v = jsonDecode(s);
    return v is List ? v : const [];
  }
}
