import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../models/category.dart';

/// Opens PalNote's SQLite database and owns its schema.
class AppDatabase {
  AppDatabase._(this.db);

  final Database db;

  static const int schemaVersion = 2;
  static const String fileName = 'palnote.db';

  /// Opens (and creates if needed) the database.
  ///
  /// Tests pass a [factory] (for example the ffi factory) and an in-memory
  /// [path].
  static Future<AppDatabase> open({
    String? path,
    DatabaseFactory? factory,
  }) async {
    final f = factory ?? databaseFactory;
    final dbPath = path ?? p.join(await f.getDatabasesPath(), fileName);
    final db = await f.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: schemaVersion,
        onConfigure: (db) async {
          await db.execute('PRAGMA foreign_keys = ON');
        },
        onCreate: (db, version) async {
          await _createSchema(db);
          await _seed(db);
        },
        onUpgrade: (db, from, to) async {
          if (from < 2) await _createVersion2(db);
        },
      ),
    );
    return AppDatabase._(db);
  }

  static Future<void> _createSchema(Database db) async {
    final batch = db.batch();
    batch.execute('''
      CREATE TABLE categories (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        color INTEGER NOT NULL,
        icon TEXT NOT NULL,
        sort_order INTEGER NOT NULL DEFAULT 0
      )''');
    batch.execute('''
      CREATE TABLE tasks (
        id TEXT PRIMARY KEY,
        title TEXT NOT NULL,
        notes TEXT NOT NULL DEFAULT '',
        date TEXT NOT NULL,
        start_minutes INTEGER,
        duration_minutes INTEGER,
        category_id TEXT,
        priority INTEGER NOT NULL DEFAULT 0,
        recurrence TEXT NOT NULL,
        reminder_enabled INTEGER NOT NULL DEFAULT 0,
        reminder_offset INTEGER NOT NULL DEFAULT 0,
        alarm_style TEXT NOT NULL DEFAULT 'notification',
        subtasks TEXT NOT NULL DEFAULT '[]',
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL
      )''');
    batch.execute('CREATE INDEX idx_tasks_date ON tasks(date)');
    batch.execute('''
      CREATE TABLE occurrences (
        task_id TEXT NOT NULL REFERENCES tasks(id) ON DELETE CASCADE,
        date TEXT NOT NULL,
        status TEXT NOT NULL,
        updated_at INTEGER NOT NULL,
        PRIMARY KEY (task_id, date)
      )''');
    batch.execute('''
      CREATE TABLE notes (
        id TEXT PRIMARY KEY,
        title TEXT NOT NULL DEFAULT '',
        content TEXT NOT NULL DEFAULT '',
        color INTEGER NOT NULL DEFAULT 0,
        pinned INTEGER NOT NULL DEFAULT 0,
        archived INTEGER NOT NULL DEFAULT 0,
        is_checklist INTEGER NOT NULL DEFAULT 0,
        items TEXT NOT NULL DEFAULT '[]',
        tags TEXT NOT NULL DEFAULT '',
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL
      )''');
    batch.execute('''
      CREATE TABLE journal (
        id TEXT PRIMARY KEY,
        date TEXT NOT NULL UNIQUE,
        mood INTEGER NOT NULL DEFAULT 3,
        title TEXT NOT NULL DEFAULT '',
        content TEXT NOT NULL DEFAULT '',
        gratitude TEXT NOT NULL DEFAULT '',
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL
      )''');
    batch.execute('''
      CREATE TABLE routines (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        description TEXT NOT NULL DEFAULT '',
        color INTEGER NOT NULL,
        icon TEXT NOT NULL,
        items TEXT NOT NULL DEFAULT '[]',
        weekdays TEXT NOT NULL DEFAULT '',
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL
      )''');
    await batch.commit(noResult: true);
    await _createVersion2(db);
  }

  /// Version 2: per-day subtask ticks and the activity log.
  static Future<void> _createVersion2(Database db) async {
    // Which subtasks of a repeating task are ticked on each day.
    await db.execute('''
      CREATE TABLE IF NOT EXISTS subtask_checks (
        task_id TEXT NOT NULL REFERENCES tasks(id) ON DELETE CASCADE,
        date TEXT NOT NULL,
        checked TEXT NOT NULL,
        PRIMARY KEY (task_id, date)
      )''');
    // What the user was doing and when. Kept when a task is deleted.
    await db.execute('''
      CREATE TABLE IF NOT EXISTS activities (
        id TEXT PRIMARY KEY,
        title TEXT NOT NULL,
        start_ms INTEGER NOT NULL,
        end_ms INTEGER,
        task_id TEXT,
        date TEXT,
        category_id TEXT
      )''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_activities_start ON activities(start_ms)',
    );
  }

  static Future<void> _seed(Database db) async {
    final batch = db.batch();
    for (final c in TaskCategory.defaults) {
      batch.insert('categories', c.toRow());
    }
    await batch.commit(noResult: true);
  }

  /// Removes every record (used by "Erase all data" and replace-imports).
  Future<void> clearAll() async {
    await db.transaction((txn) async {
      await txn.delete('activities');
      await txn.delete('subtask_checks');
      await txn.delete('occurrences');
      await txn.delete('tasks');
      await txn.delete('notes');
      await txn.delete('journal');
      await txn.delete('routines');
      await txn.delete('categories');
    });
  }

  Future<void> close() => db.close();
}
