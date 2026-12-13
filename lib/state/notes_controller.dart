import 'package:flutter/foundation.dart';

import '../data/models/note.dart';
import '../data/repositories/repositories.dart';

enum NoteFilter { active, archived }

class NotesController extends ChangeNotifier {
  NotesController(this._repo);
  final NoteRepository _repo;

  List<Note> _notes = [];
  String _query = '';
  NoteFilter _filter = NoteFilter.active;
  String? _tag;

  String get query => _query;
  NoteFilter get filter => _filter;
  String? get tag => _tag;
  List<Note> get all => List.unmodifiable(_notes);

  Future<void> load() async {
    _notes = await _repo.all();
    notifyListeners();
  }

  void setQuery(String q) {
    _query = q;
    notifyListeners();
  }

  void setFilter(NoteFilter f) {
    _filter = f;
    notifyListeners();
  }

  void setTag(String? t) {
    _tag = t;
    notifyListeners();
  }

  /// All tags in use, alphabetically.
  List<String> get tags {
    final set = <String>{};
    for (final n in _notes) {
      if (!n.archived) set.addAll(n.tags);
    }
    return set.toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
  }

  /// Notes matching the current filter, tag and search; pinned first, then
  /// most recently edited.
  List<Note> get visible {
    final q = _query.trim().toLowerCase();
    final list = _notes.where((n) {
      if ((_filter == NoteFilter.archived) != n.archived) return false;
      if (_tag != null && !n.tags.contains(_tag)) return false;
      if (q.isEmpty) return true;
      return n.title.toLowerCase().contains(q) ||
          n.plainText.toLowerCase().contains(q) ||
          n.tags.any((t) => t.toLowerCase().contains(q));
    }).toList();
    list.sort((a, b) {
      if (a.pinned != b.pinned) return a.pinned ? -1 : 1;
      return b.updatedAt.compareTo(a.updatedAt);
    });
    return list;
  }

  Note? byId(String id) {
    for (final n in _notes) {
      if (n.id == id) return n;
    }
    return null;
  }

  List<Note> search(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return const [];
    return _notes
        .where(
          (n) =>
              n.title.toLowerCase().contains(q) ||
              n.plainText.toLowerCase().contains(q),
        )
        .toList();
  }

  Future<void> save(Note note, {bool touch = true}) async {
    final n = touch ? note.copyWith(updatedAt: DateTime.now()) : note;
    await _repo.upsert(n);
    final i = _notes.indexWhere((x) => x.id == n.id);
    if (i >= 0) {
      _notes[i] = n;
    } else {
      _notes.insert(0, n);
    }
    notifyListeners();
  }

  Future<Note?> delete(String id) async {
    final note = byId(id);
    if (note == null) return null;
    await _repo.delete(id);
    _notes.removeWhere((n) => n.id == id);
    notifyListeners();
    return note;
  }

  Future<void> restore(Note note) => save(note, touch: false);

  Future<void> togglePin(Note n) =>
      save(n.copyWith(pinned: !n.pinned), touch: false);

  Future<void> setArchived(Note n, bool archived) =>
      save(n.copyWith(archived: archived, pinned: false), touch: false);
}
