import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:palnote/data/db/app_database.dart';

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:palnote/data/models/category.dart';
import 'package:palnote/data/models/journal_entry.dart';
import 'package:palnote/data/models/note.dart';
import 'package:palnote/data/models/occurrence.dart';
import 'package:palnote/data/models/recurrence.dart';
import 'package:palnote/data/models/routine.dart';
import 'package:palnote/data/models/task_item.dart';
import 'package:palnote/data/repositories/repositories.dart';
import 'package:palnote/services/backup_service.dart';
import 'package:palnote/services/settings_store.dart';

import 'helpers/test_env.dart';

void main() {
  late Repositories repos;
  final ts = DateTime(2026, 12, 1, 12);

  setUp(() async => repos = await openTestRepos());
  tearDown(() => repos.database.close());

  Note note(String id, {bool checklist = false}) => Note(
    id: id,
    title: 'Note $id',
    content: 'Body',
    colorIndex: 2,
    pinned: true,
    isChecklist: checklist,
    items: checklist
        ? const [
            ChecklistItem(text: 'one', checked: true),
            ChecklistItem(text: 'two'),
          ]
        : const [],
    tags: const ['work', 'ideas'],
    createdAt: ts,
    updatedAt: ts,
  );

  test('new database is seeded with default categories', () async {
    final cats = await repos.categories.all();
    expect(cats.map((c) => c.id), TaskCategory.defaults.map((c) => c.id));
  });

  test('task round trip with subtasks and recurrence', () async {
    final t =
        makeTask(
          id: 't1',
          title: 'Plan',
          start: 540,
          duration: 30,
          reminder: true,
          offset: 10,
          categoryId: 'cat-work',
          priority: 2,
          style: AlarmStyle.alarm,
          recurrence: Recurrence(
            type: RepeatType.weekly,
            weekdays: const {1, 5},
            endDate: DateTime(2027, 2, 1),
          ),
        ).copyWith(
          subtasks: const [
            Subtask(title: 'a', done: true),
            Subtask(title: 'b'),
          ],
          notes: 'n',
        );
    await repos.tasks.upsert(t);
    final back = (await repos.tasks.byId('t1'))!;
    expect(back.toRow(), t.toRow());
  });

  test('deleting a task removes its occurrences', () async {
    await repos.tasks.upsert(makeTask(id: 'x'));
    await repos.tasks.setOccurrence(
      TaskOccurrence(
        taskId: 'x',
        dateKey: '2026-12-14',
        status: OccurrenceStatus.done,
        updatedAt: ts,
      ),
    );
    await repos.tasks.delete('x');
    expect(await repos.tasks.occurrences(), isEmpty);
  });

  test('deleting a category un-assigns its tasks', () async {
    await repos.tasks.upsert(makeTask(id: 'x', categoryId: 'cat-work'));
    await repos.categories.delete('cat-work');
    expect((await repos.tasks.byId('x'))!.categoryId, isNull);
  });

  test('notes round trip', () async {
    await repos.notes.upsert(note('n1', checklist: true));
    final back = (await repos.notes.all()).single;
    expect(back.toRow(), note('n1', checklist: true).toRow());
    expect(back.plainText, 'one\ntwo');
  });

  test('journal keeps one entry per date', () async {
    final a = JournalEntry(
      id: 'a',
      date: DateTime(2026, 12, 14),
      mood: 4,
      content: 'first',
      createdAt: ts,
      updatedAt: ts,
    );
    final b = JournalEntry(
      id: 'b',
      date: DateTime(2026, 12, 14),
      mood: 2,
      content: 'second',
      createdAt: ts,
      updatedAt: ts,
    );
    await repos.journal.upsert(a);
    await repos.journal.upsert(b);
    final all = await repos.journal.all();
    expect(all, hasLength(1));
    expect(all.single.id, 'b');
  });

  test('routines round trip', () async {
    final r = Routine(
      id: 'r',
      name: 'Workday',
      weekdays: const {1, 2},
      items: const [
        RoutineItem(
          title: 'Deep work',
          startMinutes: 540,
          durationMinutes: 120,
        ),
      ],
      createdAt: ts,
      updatedAt: ts,
    );
    await repos.routines.upsert(r);
    final back = (await repos.routines.all()).single;
    expect(back.toRow(), r.toRow());
  });

  group('backup', () {
    Future<void> seed() async {
      await repos.tasks.upsert(
        makeTask(
          id: 't',
          title: 'Backup me',
          recurrence: const Recurrence(type: RepeatType.daily),
        ),
      );
      await repos.tasks.setOccurrence(
        TaskOccurrence(
          taskId: 't',
          dateKey: '2026-12-14',
          status: OccurrenceStatus.skipped,
          updatedAt: ts,
        ),
      );
      await repos.notes.upsert(note('n'));
      await repos.journal.upsert(
        JournalEntry(
          id: 'j',
          date: DateTime(2026, 12, 14),
          mood: 5,
          gratitude: 'sun',
          createdAt: ts,
          updatedAt: ts,
        ),
      );
      await repos.routines.upsert(
        Routine(id: 'r', name: 'R', createdAt: ts, updatedAt: ts),
      );
    }

    test('encode and decode keep everything', () async {
      await seed();
      final data = await BackupService(repos).snapshot(
        settings: const AppSettings(
          themeMode: ThemeMode.dark,
          accentIndex: 3,
          userName: 'Pal',
        ),
      );
      final decoded = BackupService.decode(BackupService.encode(data));
      expect(decoded.tasks.single.toRow(), data.tasks.single.toRow());
      expect(decoded.occurrences.single.status, OccurrenceStatus.skipped);
      expect(decoded.notes.single.toRow(), data.notes.single.toRow());
      expect(decoded.journal.single.gratitude, 'sun');
      expect(decoded.routines.single.name, 'R');
      expect(decoded.categories, hasLength(TaskCategory.defaults.length));
      expect(decoded.settings!.themeMode, ThemeMode.dark);
      expect(decoded.settings!.accentIndex, 3);
      expect(decoded.settings!.userName, 'Pal');
    });

    test('replace restores into an emptied database', () async {
      await seed();
      final json = BackupService.encode(await BackupService(repos).snapshot());
      await repos.notes.upsert(note('extra'));
      await BackupService(repos)
          .restore(BackupService.decode(json), replace: true);
      expect((await repos.notes.all()).map((n) => n.id), ['n']);
      expect(await repos.tasks.occurrences(), hasLength(1));
    });

    test('merge keeps existing data', () async {
      await seed();
      final json = BackupService.encode(await BackupService(repos).snapshot());
      await repos.notes.upsert(note('extra'));
      await BackupService(repos)
          .restore(BackupService.decode(json), replace: false);
      expect((await repos.notes.all()).map((n) => n.id).toSet(), {
        'n',
        'extra',
      });
    });

    test('rejects files that are not PalNote backups', () {
      expect(
        () => BackupService.decode('nope'),
        throwsA(isA<BackupFormatException>()),
      );
      expect(
        () => BackupService.decode('{"app":"Other"}'),
        throwsA(isA<BackupFormatException>()),
      );
      expect(
        () => BackupService.decode('{"app":"PalNote","version":99}'),
        throwsA(isA<BackupFormatException>()),
      );
    });
  });

  test('settings JSON is tolerant of missing and bad values', () {
    final s = AppSettings.fromJson({
      'snoozeMinutes': 999,
      'firstWeekday': 0,
      'themeMode': 'nope',
    });
    expect(s.snoozeMinutes, 120);
    expect(s.firstWeekday, 1);
    expect(s.themeMode, ThemeMode.system);
    final round = AppSettings.fromJson(
      const AppSettings(use24h: true, focusMinutes: 50).toJson(),
    );
    expect(round.use24h, isTrue);
    expect(round.focusMinutes, 50);
  });

  test('upgrading a version 1 database adds per-day subtask ticks', () async {
    sqfliteFfiInit();
    final dir = await Directory.systemTemp.createTemp('palnote');
    final path = '${dir.path}/upgrade.db';
    final v2 = await AppDatabase.open(
      path: path,
      factory: databaseFactoryFfiNoIsolate,
    );
    await v2.db.execute('DROP TABLE subtask_checks');
    await v2.db.setVersion(1);
    await v2.close();
    final reopened = await AppDatabase.open(
      path: path,
      factory: databaseFactoryFfiNoIsolate,
    );
    expect(await reopened.db.getVersion(), AppDatabase.schemaVersion);
    expect(await Repositories(reopened).tasks.subtaskChecks(), isEmpty);
    await reopened.close();
    await dir.delete(recursive: true);
  });
}
