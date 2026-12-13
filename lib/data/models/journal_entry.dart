import '../../core/utils/date_utils.dart';

/// One diary entry per day.
class JournalEntry {
  const JournalEntry({
    required this.id,
    required this.date,
    this.mood = 3,
    this.title = '',
    this.content = '',
    this.gratitude = '',
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final DateTime date;

  /// 1 (awful) to 5 (great).
  final int mood;
  final String title;
  final String content;

  /// "Three good things" style prompt.
  final String gratitude;
  final DateTime createdAt;
  final DateTime updatedAt;

  String get dateKey => DateUtil.key(date);

  static const List<String> moodEmoji = ['😞', '😕', '😐', '🙂', '😄'];
  static const List<String> moodLabels = [
    'Awful',
    'Low',
    'Okay',
    'Good',
    'Great',
  ];

  String get emoji => moodEmoji[(mood - 1).clamp(0, 4)];
  String get moodLabel => moodLabels[(mood - 1).clamp(0, 4)];

  JournalEntry copyWith({
    int? mood,
    String? title,
    String? content,
    String? gratitude,
    DateTime? updatedAt,
  }) => JournalEntry(
    id: id,
    date: date,
    mood: mood ?? this.mood,
    title: title ?? this.title,
    content: content ?? this.content,
    gratitude: gratitude ?? this.gratitude,
    createdAt: createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );

  Map<String, Object?> toRow() => {
    'id': id,
    'date': dateKey,
    'mood': mood,
    'title': title,
    'content': content,
    'gratitude': gratitude,
    'created_at': createdAt.millisecondsSinceEpoch,
    'updated_at': updatedAt.millisecondsSinceEpoch,
  };

  factory JournalEntry.fromRow(Map<String, Object?> row) => JournalEntry(
    id: row['id'] as String,
    date: DateUtil.parseKey(row['date'] as String),
    mood: ((row['mood'] as num?)?.toInt() ?? 3).clamp(1, 5),
    title: row['title'] as String? ?? '',
    content: row['content'] as String? ?? '',
    gratitude: row['gratitude'] as String? ?? '',
    createdAt: DateTime.fromMillisecondsSinceEpoch(
      (row['created_at'] as num?)?.toInt() ?? 0,
    ),
    updatedAt: DateTime.fromMillisecondsSinceEpoch(
      (row['updated_at'] as num?)?.toInt() ?? 0,
    ),
  );

  Map<String, Object?> toJson() => toRow();
  factory JournalEntry.fromJson(Map<String, Object?> json) =>
      JournalEntry.fromRow(json);
}
