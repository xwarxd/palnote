import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/utils/date_utils.dart';
import '../../data/models/occurrence.dart';
import '../../state/journal_controller.dart';
import '../../state/notes_controller.dart';
import '../../state/planner_controller.dart';
import '../widgets/common.dart';
import 'journal_screen.dart';
import 'note_editor_screen.dart';
import 'task_details_sheet.dart';

/// Searches tasks, notes and journal entries at once.
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _controller = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final planner = context.watch<PlannerController>();
    final notes = context.watch<NotesController>();
    final journal = context.watch<JournalController>();
    final theme = Theme.of(context);
    final tasks = planner.search(_query);
    final noteHits = notes.search(_query);
    final entries = journal.search(_query);
    final nothing = tasks.isEmpty && noteHits.isEmpty && entries.isEmpty;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: TextField(
          controller: _controller,
          autofocus: true,
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            hintText: 'Search tasks, notes and journal',
            fillColor: Colors.transparent,
            suffixIcon: _query.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Clear',
                    icon: const Icon(Icons.clear_rounded),
                    onPressed: () {
                      _controller.clear();
                      setState(() => _query = '');
                    },
                  ),
          ),
          onChanged: (v) => setState(() => _query = v),
        ),
      ),
      body: _query.trim().isEmpty
          ? const EmptyState(
              icon: Icons.search_rounded,
              title: 'Search everything',
              message: 'Find tasks, notes and journal entries by any word.',
            )
          : nothing
          ? EmptyState(
              icon: Icons.search_off_rounded,
              title: 'No results',
              message: 'Nothing matches "${_query.trim()}".',
            )
          : ListView(
              padding: const EdgeInsets.only(bottom: 24),
              children: [
                if (tasks.isNotEmpty) ...[
                  SectionHeader('Tasks · ${tasks.length}'),
                  for (final t in tasks.take(50))
                    ListTile(
                      leading: Icon(
                        t.repeats ? Icons.repeat_rounded : Icons.check_circle_outline_rounded,
                        color: theme.colorScheme.primary,
                      ),
                      title: Text(t.title),
                      subtitle: Text(
                        t.repeats
                            ? t.recurrence.describe(t.date)
                            : DateUtil.relativeLabel(t.date),
                      ),
                      onTap: () {
                        final day = t.repeats
                            ? (t.recurrence.nextOccurrence(t.date, DateUtil.today()) ?? t.date)
                            : t.date;
                        TaskDetailsSheet.show(
                          context,
                          TaskInstance(
                            task: t,
                            date: day,
                            done: planner.isDone(t.id, DateUtil.key(day)),
                          ),
                        );
                      },
                    ),
                ],
                if (noteHits.isNotEmpty) ...[
                  SectionHeader('Notes · ${noteHits.length}'),
                  for (final n in noteHits.take(50))
                    ListTile(
                      leading: Icon(
                        n.isChecklist ? Icons.checklist_rounded : Icons.sticky_note_2_outlined,
                        color: theme.colorScheme.primary,
                      ),
                      title: Text(n.title.isEmpty ? 'Untitled note' : n.title),
                      subtitle: Text(
                        n.plainText.replaceAll('\n', ' '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onTap: () => NoteEditorScreen.open(context, note: n),
                    ),
                ],
                if (entries.isNotEmpty) ...[
                  SectionHeader('Journal · ${entries.length}'),
                  for (final e in entries.take(50))
                    ListTile(
                      leading: Text(e.emoji, style: const TextStyle(fontSize: 24)),
                      title: Text(e.title.isEmpty ? DateUtil.relativeLabel(e.date) : e.title),
                      subtitle: Text(
                        e.content.replaceAll('\n', ' '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onTap: () => JournalEditorScreen.open(context, e.date),
                    ),
                ],
              ],
            ),
    );
  }
}
