import 'package:flutter/foundation.dart';

import '../core/utils/date_utils.dart';
import '../data/models/journal_entry.dart';
import '../data/repositories/repositories.dart';

class JournalController extends ChangeNotifier {
  JournalController(this._repo);
  final JournalRepository _repo;

  List<JournalEntry> _entries = [];
  final Map<String, JournalEntry> _byDate = {};

  /// Newest first.
  List<JournalEntry> get entries => List.unmodifiable(_entries);

  Future<void> load() async {
    _entries = await _repo.all();
    _reindex();
    notifyListeners();
  }

  void _reindex() {
    _entries.sort((a, b) => b.date.compareTo(a.date));
    _byDate
      ..clear()
      ..addEntries(_entries.map((e) => MapEntry(e.dateKey, e)));
  }

  JournalEntry? entryFor(DateTime day) => _byDate[DateUtil.key(day)];

  Future<void> save(JournalEntry entry) async {
    final e = entry.copyWith(updatedAt: DateTime.now());
    await _repo.upsert(e);
    _entries.removeWhere((x) => x.id == e.id || x.dateKey == e.dateKey);
    _entries.add(e);
    _reindex();
    notifyListeners();
  }

  Future<JournalEntry?> delete(String id) async {
    final idx = _entries.indexWhere((e) => e.id == id);
    if (idx < 0) return null;
    final removed = _entries.removeAt(idx);
    await _repo.delete(id);
    _reindex();
    notifyListeners();
    return removed;
  }

  Future<void> restore(JournalEntry e) async {
    await _repo.upsert(e);
    _entries.removeWhere((x) => x.id == e.id || x.dateKey == e.dateKey);
    _entries.add(e);
    _reindex();
    notifyListeners();
  }

  List<JournalEntry> search(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return const [];
    return _entries
        .where(
          (e) =>
              e.title.toLowerCase().contains(q) ||
              e.content.toLowerCase().contains(q) ||
              e.gratitude.toLowerCase().contains(q),
        )
        .toList();
  }

  /// Consecutive days with an entry, ending today (or yesterday, so the
  /// streak is not lost before today's entry is written).
  int streak({DateTime? today}) {
    var day = DateUtil.dateOnly(today ?? DateTime.now());
    if (entryFor(day) == null) day = DateUtil.addDays(day, -1);
    var count = 0;
    while (entryFor(day) != null) {
      count++;
      day = DateUtil.addDays(day, -1);
    }
    return count;
  }

  /// Mood for each of the last [days] days (null where there is no entry),
  /// oldest first.
  List<int?> moodTrend({int days = 14, DateTime? today}) {
    final end = DateUtil.dateOnly(today ?? DateTime.now());
    return List.generate(days, (i) {
      final d = DateUtil.addDays(end, i - days + 1);
      return entryFor(d)?.mood;
    });
  }

  double? averageMood({int days = 30, DateTime? today}) {
    final values = moodTrend(days: days, today: today).whereType<int>();
    if (values.isEmpty) return null;
    return values.reduce((a, b) => a + b) / values.length;
  }
}
