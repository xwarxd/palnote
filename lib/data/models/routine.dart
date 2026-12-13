import 'dart:convert';

import '../../core/utils/date_utils.dart';
import '../../core/utils/ids.dart';
import 'recurrence.dart';
import 'task_item.dart';

/// One step of a routine (a reusable day plan).
class RoutineItem {
  const RoutineItem({
    required this.title,
    this.startMinutes,
    this.durationMinutes,
    this.categoryId,
    this.priority = 0,
    this.reminderEnabled = true,
    this.reminderOffsetMinutes = 0,
    this.alarmStyle = AlarmStyle.notification,
    this.notes = '',
  });

  final String title;
  final int? startMinutes;
  final int? durationMinutes;
  final String? categoryId;
  final int priority;
  final bool reminderEnabled;
  final int reminderOffsetMinutes;
  final AlarmStyle alarmStyle;
  final String notes;

  RoutineItem copyWith({
    String? title,
    int? startMinutes,
    bool clearStart = false,
    int? durationMinutes,
    bool clearDuration = false,
    String? categoryId,
    bool clearCategory = false,
    int? priority,
    bool? reminderEnabled,
    int? reminderOffsetMinutes,
    AlarmStyle? alarmStyle,
    String? notes,
  }) => RoutineItem(
    title: title ?? this.title,
    startMinutes: clearStart ? null : (startMinutes ?? this.startMinutes),
    durationMinutes:
        clearDuration ? null : (durationMinutes ?? this.durationMinutes),
    categoryId: clearCategory ? null : (categoryId ?? this.categoryId),
    priority: priority ?? this.priority,
    reminderEnabled: reminderEnabled ?? this.reminderEnabled,
    reminderOffsetMinutes: reminderOffsetMinutes ?? this.reminderOffsetMinutes,
    alarmStyle: alarmStyle ?? this.alarmStyle,
    notes: notes ?? this.notes,
  );

  /// A one-off task for [date] built from this item.
  TaskItem toTask(DateTime date, {DateTime? now}) {
    final ts = now ?? DateTime.now();
    return TaskItem(
      id: newId(),
      title: title,
      notes: notes,
      date: DateUtil.dateOnly(date),
      startMinutes: startMinutes,
      durationMinutes: durationMinutes,
      categoryId: categoryId,
      priority: priority,
      recurrence: const Recurrence(),
      reminderEnabled: reminderEnabled && startMinutes != null,
      reminderOffsetMinutes: reminderOffsetMinutes,
      alarmStyle: alarmStyle,
      createdAt: ts,
      updatedAt: ts,
    );
  }

  factory RoutineItem.fromTask(TaskItem t) => RoutineItem(
    title: t.title,
    startMinutes: t.startMinutes,
    durationMinutes: t.durationMinutes,
    categoryId: t.categoryId,
    priority: t.priority,
    reminderEnabled: t.reminderEnabled,
    reminderOffsetMinutes: t.reminderOffsetMinutes,
    alarmStyle: t.alarmStyle,
    notes: t.notes,
  );

  Map<String, Object?> toJson() => {
    'title': title,
    'startMinutes': startMinutes,
    'durationMinutes': durationMinutes,
    'categoryId': categoryId,
    'priority': priority,
    'reminderEnabled': reminderEnabled,
    'reminderOffsetMinutes': reminderOffsetMinutes,
    'alarmStyle': alarmStyle.name,
    'notes': notes,
  };

  factory RoutineItem.fromJson(Map<String, Object?> json) => RoutineItem(
    title: json['title'] as String? ?? '',
    startMinutes: (json['startMinutes'] as num?)?.toInt(),
    durationMinutes: (json['durationMinutes'] as num?)?.toInt(),
    categoryId: json['categoryId'] as String?,
    priority: (json['priority'] as num?)?.toInt() ?? 0,
    reminderEnabled: json['reminderEnabled'] as bool? ?? true,
    reminderOffsetMinutes: (json['reminderOffsetMinutes'] as num?)?.toInt() ?? 0,
    alarmStyle: AlarmStyle.values.firstWhere(
      (a) => a.name == json['alarmStyle'],
      orElse: () => AlarmStyle.notification,
    ),
    notes: json['notes'] as String? ?? '',
  );

  static int compare(RoutineItem a, RoutineItem b) {
    final sa = a.startMinutes;
    final sb = b.startMinutes;
    if (sa == null && sb == null) return 0;
    if (sa == null) return -1;
    if (sb == null) return 1;
    return sa.compareTo(sb);
  }
}

/// A named, reusable plan for a kind of day (e.g. "Workday", "Weekend").
/// Applying a routine to dates copies its items into those days.
class Routine {
  const Routine({
    required this.id,
    required this.name,
    this.description = '',
    this.colorValue = 0xFF3DA0EC,
    this.iconKey = 'sun',
    this.items = const [],
    this.weekdays = const {},
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String name;
  final String description;
  final int colorValue;
  final String iconKey;
  final List<RoutineItem> items;

  /// Weekdays this routine is suggested for (used when applying to a range).
  final Set<int> weekdays;
  final DateTime createdAt;
  final DateTime updatedAt;

  List<RoutineItem> get sortedItems =>
      [...items]..sort(RoutineItem.compare);

  Routine copyWith({
    String? name,
    String? description,
    int? colorValue,
    String? iconKey,
    List<RoutineItem>? items,
    Set<int>? weekdays,
    DateTime? updatedAt,
  }) => Routine(
    id: id,
    name: name ?? this.name,
    description: description ?? this.description,
    colorValue: colorValue ?? this.colorValue,
    iconKey: iconKey ?? this.iconKey,
    items: items ?? this.items,
    weekdays: weekdays ?? this.weekdays,
    createdAt: createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );

  Map<String, Object?> toRow() => {
    'id': id,
    'name': name,
    'description': description,
    'color': colorValue,
    'icon': iconKey,
    'items': jsonEncode(items.map((i) => i.toJson()).toList()),
    'weekdays': (weekdays.toList()..sort()).join(','),
    'created_at': createdAt.millisecondsSinceEpoch,
    'updated_at': updatedAt.millisecondsSinceEpoch,
  };

  factory Routine.fromRow(Map<String, Object?> row) {
    final rawItems = row['items'];
    final List<Object?> decoded = rawItems is String && rawItems.isNotEmpty
        ? jsonDecode(rawItems) as List
        : rawItems is List
        ? rawItems
        : const [];
    final rawDays = row['weekdays'];
    final Iterable<Object?> days = rawDays is List
        ? rawDays
        : (rawDays as String? ?? '').split(',').where((s) => s.isNotEmpty);
    return Routine(
      id: row['id'] as String,
      name: row['name'] as String? ?? '',
      description: row['description'] as String? ?? '',
      colorValue: (row['color'] as num?)?.toInt() ?? 0xFF3DA0EC,
      iconKey: row['icon'] as String? ?? 'sun',
      items: decoded
          .map((e) => RoutineItem.fromJson(Map<String, Object?>.from(e as Map)))
          .toList(),
      weekdays: days
          .map((d) => d is num ? d.toInt() : int.parse(d.toString()))
          .toSet(),
      createdAt: DateTime.fromMillisecondsSinceEpoch(
        (row['created_at'] as num?)?.toInt() ?? 0,
      ),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(
        (row['updated_at'] as num?)?.toInt() ?? 0,
      ),
    );
  }

  Map<String, Object?> toJson() {
    final row = toRow();
    row['items'] = items.map((i) => i.toJson()).toList();
    row['weekdays'] = weekdays.toList()..sort();
    return row;
  }

  factory Routine.fromJson(Map<String, Object?> json) => Routine.fromRow(json);
}
