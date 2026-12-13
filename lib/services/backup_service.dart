import 'dart:convert';

import '../data/models/activity.dart';
import '../data/models/category.dart';
import '../data/models/journal_entry.dart';
import '../data/models/note.dart';
import '../data/models/occurrence.dart';
import '../data/models/routine.dart';
import '../data/models/task_item.dart';
import '../data/repositories/repositories.dart';
import 'settings_store.dart';

class BackupFormatException implements Exception {
  BackupFormatException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Everything PalNote stores, as one snapshot.
class BackupData {
  const BackupData({
    required this.categories,
    required this.tasks,
    required this.occurrences,
    required this.notes,
    required this.journal,
    required this.routines,
    this.subtaskChecks = const [],
    this.activities = const [],
    this.settings,
    this.exportedAt,
  });

  final List<TaskCategory> categories;
  final List<TaskItem> tasks;
  final List<TaskOccurrence> occurrences;
  final List<Note> notes;
  final List<JournalEntry> journal;
  final List<Routine> routines;
  final List<SubtaskChecks> subtaskChecks;
  final List<Activity> activities;
  final AppSettings? settings;
  final DateTime? exportedAt;

  int get itemCount =>
      tasks.length + notes.length + journal.length + routines.length;
}

/// Exports and imports PalNote backups as JSON files.
class BackupService {
  BackupService(this._repos);
  final Repositories _repos;

  static const String appId = 'PalNote';
  static const int formatVersion = 1;

  Future<BackupData> snapshot({AppSettings? settings}) async => BackupData(
    categories: await _repos.categories.all(),
    tasks: await _repos.tasks.all(),
    occurrences: await _repos.tasks.occurrences(),
    notes: await _repos.notes.all(),
    journal: await _repos.journal.all(),
    routines: await _repos.routines.all(),
    subtaskChecks: await _repos.tasks.subtaskChecks(),
    activities: await _repos.activities.all(),
    settings: settings,
    exportedAt: DateTime.now(),
  );

  static String encode(BackupData data) {
    final map = {
      'app': appId,
      'version': formatVersion,
      'exportedAt': (data.exportedAt ?? DateTime.now()).toIso8601String(),
      'categories': data.categories.map((c) => c.toJson()).toList(),
      'tasks': data.tasks.map((t) => t.toJson()).toList(),
      'occurrences': data.occurrences.map((o) => o.toRow()).toList(),
      'notes': data.notes.map((n) => n.toJson()).toList(),
      'journal': data.journal.map((j) => j.toJson()).toList(),
      'routines': data.routines.map((r) => r.toJson()).toList(),
      'subtaskChecks': data.subtaskChecks.map((c) => c.toRow()).toList(),
      'activities': data.activities.map((a) => a.toRow()).toList(),
      if (data.settings != null) 'settings': data.settings!.toJson(),
    };
    return const JsonEncoder.withIndent('  ').convert(map);
  }

  static BackupData decode(String source) {
    final Object? raw;
    try {
      raw = jsonDecode(source);
    } on FormatException {
      throw BackupFormatException('This file is not a PalNote backup.');
    }
    if (raw is! Map || raw['app'] != appId) {
      throw BackupFormatException('This file is not a PalNote backup.');
    }
    final Map<Object?, Object?> root = raw;
    final version = (root['version'] as num?)?.toInt() ?? 0;
    if (version > formatVersion) {
      throw BackupFormatException(
        'This backup was made by a newer version of PalNote.',
      );
    }
    List<Map<String, Object?>> list(String key) => ((root[key] as List?) ?? [])
        .whereType<Map>()
        .map((m) => Map<String, Object?>.from(m))
        .toList();
    try {
      return BackupData(
        categories: list('categories').map(TaskCategory.fromJson).toList(),
        tasks: list('tasks').map(TaskItem.fromJson).toList(),
        occurrences: list('occurrences').map(TaskOccurrence.fromRow).toList(),
        notes: list('notes').map(Note.fromJson).toList(),
        journal: list('journal').map(JournalEntry.fromJson).toList(),
        routines: list('routines').map(Routine.fromJson).toList(),
        subtaskChecks: list('subtaskChecks').map(SubtaskChecks.fromRow).toList(),
        activities: list('activities').map(Activity.fromRow).toList(),
        settings: root['settings'] is Map
            ? AppSettings.fromJson(
                Map<String, Object?>.from(root['settings'] as Map),
              )
            : null,
        exportedAt: DateTime.tryParse(root['exportedAt'] as String? ?? ''),
      );
    } catch (e) {
      throw BackupFormatException('The backup file is damaged ($e).');
    }
  }

  /// Writes [data] into the database. With [replace], existing data is
  /// erased first; otherwise records are merged by id (the backup wins).
  Future<void> restore(BackupData data, {required bool replace}) async {
    if (replace) await _repos.database.clearAll();
    await _repos.categories.upsertAll(data.categories);
    await _repos.tasks.upsertAll(data.tasks);
    final taskIds = {for (final t in data.tasks) t.id};
    final existingIds = replace
        ? taskIds
        : {for (final t in await _repos.tasks.all()) t.id};
    await _repos.tasks.setOccurrences(
      data.occurrences.where((o) => existingIds.contains(o.taskId)),
    );
    await _repos.tasks.setAllSubtaskChecks(
      data.subtaskChecks.where((c) => existingIds.contains(c.taskId)),
    );
    await _repos.activities.upsertAll(data.activities);
    await _repos.notes.upsertAll(data.notes);
    await _repos.journal.upsertAll(data.journal);
    await _repos.routines.upsertAll(data.routines);
  }
}
