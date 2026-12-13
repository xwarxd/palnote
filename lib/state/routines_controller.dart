import 'package:flutter/foundation.dart';

import '../core/utils/ids.dart';
import '../data/models/routine.dart';
import '../data/models/task_item.dart';
import '../data/repositories/repositories.dart';

class RoutinesController extends ChangeNotifier {
  RoutinesController(this._repo);
  final RoutineRepository _repo;

  List<Routine> _routines = [];
  List<Routine> get routines => List.unmodifiable(_routines);

  Future<void> load() async {
    _routines = await _repo.all();
    notifyListeners();
  }

  Routine? byId(String id) {
    for (final r in _routines) {
      if (r.id == id) return r;
    }
    return null;
  }

  Future<void> save(Routine r) async {
    final updated = r.copyWith(updatedAt: DateTime.now());
    await _repo.upsert(updated);
    final i = _routines.indexWhere((x) => x.id == r.id);
    if (i >= 0) {
      _routines[i] = updated;
    } else {
      _routines.add(updated);
    }
    _routines.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    notifyListeners();
  }

  Future<Routine?> delete(String id) async {
    final r = byId(id);
    if (r == null) return null;
    await _repo.delete(id);
    _routines.removeWhere((x) => x.id == id);
    notifyListeners();
    return r;
  }

  /// Saves the given tasks as a new routine (from "Save day as routine").
  Future<Routine> createFromTasks(String name, List<TaskItem> tasks) async {
    final now = DateTime.now();
    final r = Routine(
      id: newId(),
      name: name,
      items: tasks.map(RoutineItem.fromTask).toList(),
      createdAt: now,
      updatedAt: now,
    );
    await save(r);
    return r;
  }

  /// Two starter routines that show how routines work.
  Future<void> addSamples() async {
    final now = DateTime.now();
    RoutineItem item(
      String title,
      int h,
      int m,
      int dur,
      String? cat, {
      int priority = 0,
    }) => RoutineItem(
      title: title,
      startMinutes: h * 60 + m,
      durationMinutes: dur,
      categoryId: cat,
      priority: priority,
    );
    await save(
      Routine(
        id: newId(),
        name: 'Workday',
        description: 'A focused weekday plan',
        colorValue: 0xFF3DA0EC,
        iconKey: 'work',
        weekdays: const {1, 2, 3, 4, 5},
        items: [
          item('Wake up & stretch', 6, 30, 15, 'cat-health'),
          item('Plan the day', 8, 45, 15, 'cat-work', priority: 1),
          item('Deep work block', 9, 0, 120, 'cat-work', priority: 2),
          item('Lunch break', 13, 0, 45, 'cat-personal'),
          item('Emails & meetings', 14, 0, 90, 'cat-work'),
          item('Workout', 18, 30, 45, 'cat-health', priority: 1),
          item('Read', 21, 30, 30, 'cat-study'),
        ],
        createdAt: now,
        updatedAt: now,
      ),
    );
    await save(
      Routine(
        id: newId(),
        name: 'Weekend',
        description: 'Slow mornings, chores and fun',
        colorValue: 0xFF2EAD6B,
        iconKey: 'sun',
        weekdays: const {6, 7},
        items: [
          item('Slow breakfast', 9, 0, 45, 'cat-personal'),
          item('Groceries & errands', 11, 0, 60, 'cat-errands'),
          item('Clean the house', 14, 0, 60, 'cat-personal'),
          item('Call family', 17, 0, 30, 'cat-personal'),
          item('Plan next week', 20, 0, 20, 'cat-work', priority: 1),
        ],
        createdAt: now,
        updatedAt: now,
      ),
    );
  }
}
