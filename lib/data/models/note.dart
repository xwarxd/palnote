import 'dart:convert';

class ChecklistItem {
  const ChecklistItem({required this.text, this.checked = false});

  final String text;
  final bool checked;

  ChecklistItem copyWith({String? text, bool? checked}) =>
      ChecklistItem(text: text ?? this.text, checked: checked ?? this.checked);

  Map<String, Object?> toJson() => {'text': text, 'checked': checked};

  factory ChecklistItem.fromJson(Map<String, Object?> json) => ChecklistItem(
    text: json['text'] as String? ?? '',
    checked: json['checked'] as bool? ?? false,
  );
}

/// A free-form note, or a checklist when [isChecklist] is set.
class Note {
  const Note({
    required this.id,
    this.title = '',
    this.content = '',
    this.colorIndex = 0,
    this.pinned = false,
    this.archived = false,
    this.isChecklist = false,
    this.items = const [],
    this.tags = const [],
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String title;
  final String content;
  final int colorIndex;
  final bool pinned;
  final bool archived;
  final bool isChecklist;
  final List<ChecklistItem> items;
  final List<String> tags;
  final DateTime createdAt;
  final DateTime updatedAt;

  bool get isEmpty =>
      title.trim().isEmpty &&
      content.trim().isEmpty &&
      items.every((i) => i.text.trim().isEmpty);

  /// Text used for search and previews.
  String get plainText => isChecklist
      ? items.map((i) => i.text).join('\n')
      : content;

  Note copyWith({
    String? title,
    String? content,
    int? colorIndex,
    bool? pinned,
    bool? archived,
    bool? isChecklist,
    List<ChecklistItem>? items,
    List<String>? tags,
    DateTime? updatedAt,
  }) => Note(
    id: id,
    title: title ?? this.title,
    content: content ?? this.content,
    colorIndex: colorIndex ?? this.colorIndex,
    pinned: pinned ?? this.pinned,
    archived: archived ?? this.archived,
    isChecklist: isChecklist ?? this.isChecklist,
    items: items ?? this.items,
    tags: tags ?? this.tags,
    createdAt: createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );

  Map<String, Object?> toRow() => {
    'id': id,
    'title': title,
    'content': content,
    'color': colorIndex,
    'pinned': pinned ? 1 : 0,
    'archived': archived ? 1 : 0,
    'is_checklist': isChecklist ? 1 : 0,
    'items': jsonEncode(items.map((i) => i.toJson()).toList()),
    'tags': tags.join(','),
    'created_at': createdAt.millisecondsSinceEpoch,
    'updated_at': updatedAt.millisecondsSinceEpoch,
  };

  factory Note.fromRow(Map<String, Object?> row) {
    final itemsRaw = row['items'];
    final List<Object?> decoded = itemsRaw is String && itemsRaw.isNotEmpty
        ? (jsonDecode(itemsRaw) as List)
        : itemsRaw is List
        ? itemsRaw
        : const [];
    final tagsRaw = row['tags'];
    return Note(
      id: row['id'] as String,
      title: row['title'] as String? ?? '',
      content: row['content'] as String? ?? '',
      colorIndex: (row['color'] as num?)?.toInt() ?? 0,
      pinned: (row['pinned'] as num?) == 1,
      archived: (row['archived'] as num?) == 1,
      isChecklist: (row['is_checklist'] as num?) == 1,
      items: decoded
          .map((e) => ChecklistItem.fromJson(Map<String, Object?>.from(e as Map)))
          .toList(),
      tags: tagsRaw is List
          ? tagsRaw.cast<String>()
          : (tagsRaw as String? ?? '')
                .split(',')
                .map((t) => t.trim())
                .where((t) => t.isNotEmpty)
                .toList(),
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
    row['tags'] = tags;
    return row;
  }

  factory Note.fromJson(Map<String, Object?> json) => Note.fromRow(json);
}
