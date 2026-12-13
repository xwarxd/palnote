import 'package:sqflite/sqflite.dart';

import '../db/app_database.dart';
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

  Future<void> upsert(TaskItem task) => _db.insert(
    'tasks',
    task.toRow(),
    conflictAlgorithm: ConflictAlgorithm.replace,
  );

  Future<void> upsertAll(Iterable<TaskItem> tasks) async {
    final batch = _db.batch();
    for (final t in tasks) {
      batch.insert(
        'tasks',
        t.toRow(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    await batch.commit(noResult: true);
  }

  Future<void> delete(String id) async {
    await _db.transaction((txn) async {
      await txn.delete('occurrences', where: 'task_id = ?', whereArgs: [id]);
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

/// Bundles the repositories so they can be passed around together.
class Repositories {
  Repositories(this.database)
    : tasks = TaskRepository(database),
      categories = CategoryRepository(database),
      notes = NoteRepository(database),
      journal = JournalRepository(database),
      routines = RoutineRepository(database);

  final AppDatabase database;
  final TaskRepository tasks;
  final CategoryRepository categories;
  final NoteRepository notes;
  final JournalRepository journal;
  final RoutineRepository routines;
}
