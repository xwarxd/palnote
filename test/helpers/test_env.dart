import 'package:palnote/core/utils/date_utils.dart';
import 'package:palnote/data/db/app_database.dart';
import 'package:palnote/data/models/recurrence.dart';
import 'package:palnote/data/models/task_item.dart';
import 'package:palnote/data/repositories/repositories.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// A fresh in-memory database. Uses the no-isolate ffi factory so it also
/// works inside widget tests' fake async zone.
Future<Repositories> openTestRepos() async {
  sqfliteFfiInit();
  final db = await AppDatabase.open(
    path: inMemoryDatabasePath,
    factory: databaseFactoryFfiNoIsolate,
  );
  return Repositories(db);
}

int _seq = 0;

TaskItem makeTask({
  String? id,
  String title = 'Task',
  DateTime? date,
  int? start,
  int? duration,
  Recurrence recurrence = const Recurrence(),
  bool reminder = false,
  int offset = 0,
  String? categoryId,
  int priority = 0,
  AlarmStyle style = AlarmStyle.notification,
}) {
  final now = DateTime(2026, 1, 1);
  return TaskItem(
    id: id ?? 'task-${_seq++}',
    title: title,
    date: DateUtil.dateOnly(date ?? DateTime(2026, 12, 14)),
    startMinutes: start,
    durationMinutes: duration,
    recurrence: recurrence,
    reminderEnabled: reminder,
    reminderOffsetMinutes: offset,
    categoryId: categoryId,
    priority: priority,
    alarmStyle: style,
    createdAt: now,
    updatedAt: now,
  );
}
