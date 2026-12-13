import 'package:flutter/painting.dart';

class TaskCategory {
  const TaskCategory({
    required this.id,
    required this.name,
    required this.colorValue,
    this.iconKey = 'label',
    this.sortOrder = 0,
  });

  final String id;
  final String name;
  final int colorValue;
  final String iconKey;
  final int sortOrder;

  Color get color => Color(colorValue);

  TaskCategory copyWith({
    String? name,
    int? colorValue,
    String? iconKey,
    int? sortOrder,
  }) => TaskCategory(
    id: id,
    name: name ?? this.name,
    colorValue: colorValue ?? this.colorValue,
    iconKey: iconKey ?? this.iconKey,
    sortOrder: sortOrder ?? this.sortOrder,
  );

  Map<String, Object?> toRow() => {
    'id': id,
    'name': name,
    'color': colorValue,
    'icon': iconKey,
    'sort_order': sortOrder,
  };

  factory TaskCategory.fromRow(Map<String, Object?> row) => TaskCategory(
    id: row['id'] as String,
    name: row['name'] as String,
    colorValue: (row['color'] as num).toInt(),
    iconKey: row['icon'] as String? ?? 'label',
    sortOrder: (row['sort_order'] as num?)?.toInt() ?? 0,
  );

  Map<String, Object?> toJson() => toRow();
  factory TaskCategory.fromJson(Map<String, Object?> json) =>
      TaskCategory.fromRow(json);

  /// Categories created on first launch.
  static const List<TaskCategory> defaults = [
    TaskCategory(
      id: 'cat-work',
      name: 'Work',
      colorValue: 0xFF3DA0EC,
      iconKey: 'work',
      sortOrder: 0,
    ),
    TaskCategory(
      id: 'cat-personal',
      name: 'Personal',
      colorValue: 0xFF7C6CF2,
      iconKey: 'person',
      sortOrder: 1,
    ),
    TaskCategory(
      id: 'cat-health',
      name: 'Health',
      colorValue: 0xFF2EAD6B,
      iconKey: 'fitness',
      sortOrder: 2,
    ),
    TaskCategory(
      id: 'cat-study',
      name: 'Study',
      colorValue: 0xFFE59A12,
      iconKey: 'study',
      sortOrder: 3,
    ),
    TaskCategory(
      id: 'cat-errands',
      name: 'Errands',
      colorValue: 0xFFE0567A,
      iconKey: 'cart',
      sortOrder: 4,
    ),
  ];
}
