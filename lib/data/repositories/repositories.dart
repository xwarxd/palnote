import 'package:sqflite/sqflite.dart';

import '../db/app_database.dart';
import '../models/activity.dart';
import '../models/category.dart';
import '../models/journal_entry.dart';
import '../models/note.dart';
import '../models/occurrence.dart';
import '../models/routine.dart';
import '../models/task_item.dart';

/// Tasks and their per-day occurrence states.
class TaskRepository {
  TaskRepository(this._database);
  final AppDatabase _database;
  Database get _db => _database.db;

  Future<List<TaskItem>> all() async {
    final rows = await _db.query('tasks', orderBy: 'date, start_minutes');
    return rows.map(TaskItem.fromRow).toList();
  }

  Future<TaskItem?> byId(String id) async {
    final rows = await _db.query('tasks', where: 'id = ?', whereArgs: [id]);
    return rows.isEmpty ? null : TaskItem.fromRow(rows.first);
  }

  // Tasks are never written with INSERT OR REPLACE: that deletes the old
  // row first, and the foreign keys then delete the task's per-day history.
  // Insert-if-new plus update works on every SQLite version Android ships.

  Future<void> upsert(TaskItem task) async {
    final batch = _db.batch();
    _upsertInto(batch, task);
    await batch.commit(noResult: true);
  }

  static void _upsertInto(Batch batch, TaskItem t) {
    final row = t.toRow();
    batch.insert('tasks', row, conflictAlgorithm: ConflictAlgorithm.ignore);
    batch.update('tasks', row, where: 'id = ?', whereArgs: [t.id]);
  }

  Future<void> upsertAll(Iterable<TaskItem> tasks) async {
    final batch = _db.batch();
    for (final t in tasks) {
      _upsertInto(batch, t);
    }
    await batch.commit(noResult: true);
  }

  Future<void> delete(String id) async {
    await _db.transaction((txn) async {
      await txn.delete('occurrences', where: 'task_id = ?', whereArgs: [id]);
      await txn.delete('subtask_checks', where: 'task_id = ?', whereArgs: [id]);
      await txn.delete('tasks', where: 'id = ?', whereArgs: [id]);
    });
  }

  Future<List<TaskOccurrence>> occurrences() async {
    final rows = await _db.query('occurrences');
    return rows.map(TaskOccurrence.fromRow).toList();
  }

  Future<void> setOccurrence(TaskOccurrence occurrence) => _db.insert(
    'occurrences',
    occurrence.toRow(),
    conflictAlgorithm: ConflictAlgorithm.replace,
  );

  Future<void> setOccurrences(Iterable<TaskOccurrence> list) async {
    final batch = _db.batch();
    for (final o in list) {
      batch.insert(
        'occurrences',
        o.toRow(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    await batch.commit(noResult: true);
  }

  Future<void> clearOccurrence(String taskId, String dateKey) => _db.delete(
    'occurrences',
    where: 'task_id = ? AND date = ?',
    whereArgs: [taskId, dateKey],
  );

  Future<List<SubtaskChecks>> subtaskChecks() async {
    final rows = await _db.query('subtask_checks');
    return rows.map(SubtaskChecks.fromRow).toList();
  }

  /// Saves one day's ticks; an empty set removes the record.
  Future<void> setSubtaskChecks(SubtaskChecks checks) async {
    if (checks.checked.isEmpty) {
      await _db.delete(
        'subtask_checks',
        where: 'task_id = ? AND date = ?',
        whereArgs: [checks.taskId, checks.dateKey],
      );
      return;
    }
    await _db.insert(
      'subtask_checks',
      checks.toRow(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> setAllSubtaskChecks(Iterable<SubtaskChecks> list) async {
    final batch = _db.batch();
    for (final c in list) {
      if (c.checked.isEmpty) continue;
      batch.insert(
        'subtask_checks',
        c.toRow(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    await batch.commit(noResult: true);
  }
}

class CategoryRepository {
  CategoryRepository(this._database);
  final AppDatabase _database;
  Database get _db => _database.db;

  Future<List<TaskCategory>> all() async {
    final rows = await _db.query('categories', orderBy: 'sort_order, name');
    return rows.map(TaskCategory.fromRow).toList();
  }

  Future<void> upsert(TaskCategory c) => _db.insert(
    'categories',
    c.toRow(),
    conflictAlgorithm: ConflictAlgorithm.replace,
  );

  Future<void> upsertAll(Iterable<TaskCategory> list) async {
    final batch = _db.batch();
    for (final c in list) {
      batch.insert(
        'categories',
        c.toRow(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    await batch.commit(noResult: true);
  }

  /// Deletes a category; its tasks become uncategorised.
  Future<void> delete(String id) async {
    await _db.transaction((txn) async {
      await txn.update(
        'tasks',
        {'category_id': null},
        where: 'category_id = ?',
        whereArgs: [id],
      );
      await txn.delete('categories', where: 'id = ?', whereArgs: [id]);
    });
  }
}

class NoteRepository {
  NoteRepository(this._database);
  final AppDatabase _database;
  Database get _db => _database.db;

  Future<List<Note>> all() async {
    final rows = await _db.query('notes', orderBy: 'updated_at DESC');
    return rows.map(Note.fromRow).toList();
  }

  Future<void> upsert(Note note) => _db.insert(
    'notes',
    note.toRow(),
    conflictAlgorithm: ConflictAlgorithm.replace,
  );

  Future<void> upsertAll(Iterable<Note> list) async {
    final batch = _db.batch();
    for (final n in list) {
      batch.insert(
        'notes',
        n.toRow(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    await batch.commit(noResult: true);
  }

  Future<void> delete(String id) =>
      _db.delete('notes', where: 'id = ?', whereArgs: [id]);
}

class JournalRepository {
  JournalRepository(this._database);
  final AppDatabase _database;
  Database get _db => _database.db;

  Future<List<JournalEntry>> all() async {
    final rows = await _db.query('journal', orderBy: 'date DESC');
    return rows.map(JournalEntry.fromRow).toList();
  }

  /// Saves an entry. The date is unique, so an entry for an existing date
  /// replaces the old one.
  Future<void> upsert(JournalEntry e) async {
    await _db.transaction((txn) async {
      await txn.delete(
        'journal',
        where: 'date = ? AND id != ?',
        whereArgs: [e.dateKey, e.id],
      );
      await txn.insert(
        'journal',
        e.toRow(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    });
  }

  Future<void> upsertAll(Iterable<JournalEntry> list) async {
    for (final e in list) {
      await upsert(e);
    }
  }

  Future<void> delete(String id) =>
      _db.delete('journal', where: 'id = ?', whereArgs: [id]);
}

class RoutineRepository {
  RoutineRepository(this._database);
  final AppDatabase _database;
  Database get _db => _database.db;

  Future<List<Routine>> all() async {
    final rows = await _db.query('routines', orderBy: 'name');
    return rows.map(Routine.fromRow).toList();
  }

  Future<void> upsert(Routine r) => _db.insert(
    'routines',
    r.toRow(),
    conflictAlgorithm: ConflictAlgorithm.replace,
  );

  Future<void> upsertAll(Iterable<Routine> list) async {
    final batch = _db.batch();
    for (final r in list) {
      batch.insert(
        'routines',
        r.toRow(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    await batch.commit(noResult: true);
  }

  Future<void> delete(String id) =>
      _db.delete('routines', where: 'id = ?', whereArgs: [id]);
}

class ActivityRepository {
  ActivityRepository(this._database);
  final AppDatabase _database;
  Database get _db => _database.db;

  Future<List<Activity>> all() async {
    final rows = await _db.query('activities', orderBy: 'start_ms');
    return rows.map(Activity.fromRow).toList();
  }

  Future<void> upsert(Activity a) => _db.insert(
    'activities',
    a.toRow(),
    conflictAlgorithm: ConflictAlgorithm.replace,
  );

  Future<void> upsertAll(Iterable<Activity> list) async {
    final batch = _db.batch();
    for (final a in list) {
      batch.insert(
        'activities',
        a.toRow(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    await batch.commit(noResult: true);
  }

  /// Ends whatever is running at [at]. Used by notification actions.
  Future<void> endRunning(DateTime at) => _db.update(
    'activities',
    {'end_ms': at.millisecondsSinceEpoch},
    where: 'end_ms IS NULL',
  );

  /// Ends the running activity if it belongs to [taskId].
  Future<void> endRunningFor(String taskId, DateTime at) => _db.update(
    'activities',
    {'end_ms': at.millisecondsSinceEpoch},
    where: 'end_ms IS NULL AND task_id = ?',
    whereArgs: [taskId],
  );

  Future<void> delete(String id) =>
      _db.delete('activities', where: 'id = ?', whereArgs: [id]);
}

/// Bundles the repositories so they can be passed around together.
class Repositories {
  Repositories(this.database)
    : tasks = TaskRepository(database),
      activities = ActivityRepository(database),
      categories = CategoryRepository(database),
      notes = NoteRepository(database),
      journal = JournalRepository(database),
      routines = RoutineRepository(database);

  final AppDatabase database;
  final TaskRepository tasks;
  final ActivityRepository activities;
  final CategoryRepository categories;
  final NoteRepository notes;
  final JournalRepository journal;
  final RoutineRepository routines;
}
