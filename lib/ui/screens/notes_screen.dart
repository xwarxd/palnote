import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/theme/palette.dart';
import '../../data/models/note.dart';
import '../../state/notes_controller.dart';
import '../widgets/common.dart';
import 'note_editor_screen.dart';

class NotesScreen extends StatefulWidget {
  const NotesScreen({super.key});

  @override
  State<NotesScreen> createState() => _NotesScreenState();
}

class _NotesScreenState extends State<NotesScreen> {
  final _search = TextEditingController();
  bool _grid = true;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final notes = context.watch<NotesController>();
    final list = notes.visible;
    final tags = notes.tags;
    final archived = notes.filter == NoteFilter.archived;

    return Scaffold(
      appBar: AppBar(
        title: Text(archived ? 'Archive' : 'Notes'),
        actions: [
          IconButton(
            tooltip: _grid ? 'List view' : 'Grid view',
            icon: Icon(_grid ? Icons.view_agenda_outlined : Icons.grid_view_rounded),
            onPressed: () => setState(() => _grid = !_grid),
          ),
          IconButton(
            tooltip: archived ? 'Show notes' : 'Show archive',
            icon: Icon(archived ? Icons.sticky_note_2_outlined : Icons.archive_outlined),
            onPressed: () => notes.setFilter(archived ? NoteFilter.active : NoteFilter.archived),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: TextField(
              controller: _search,
              onChanged: notes.setQuery,
              decoration: InputDecoration(
                hintText: 'Search notes',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: notes.query.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Clear',
                        icon: const Icon(Icons.clear_rounded),
                        onPressed: () {
                          _search.clear();
                          notes.setQuery('');
                        },
                      ),
              ),
            ),
          ),
          if (tags.isNotEmpty && !archived)
            SizedBox(
              height: 44,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: [
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: const Text('All'),
                      selected: notes.tag == null,
                      onSelected: (_) => notes.setTag(null),
                    ),
                  ),
                  for (final t in tags)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text('#$t'),
                        selected: notes.tag == t,
                        onSelected: (sel) => notes.setTag(sel ? t : null),
                      ),
                    ),
                ],
              ),
            ),
          Expanded(
            child: list.isEmpty
                ? EmptyState(
                    icon: archived ? Icons.archive_outlined : Icons.sticky_note_2_outlined,
                    title: archived
                        ? 'Archive is empty'
                        : (notes.query.isEmpty ? 'No notes yet' : 'No matching notes'),
                    message: archived
                        ? 'Archived notes are kept here, out of the way.'
                        : 'Capture ideas, lists and anything worth remembering.',
                  )
                : _grid
                ? _MasonryGrid(notes: list)
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 110),
                    itemCount: list.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, i) => NoteCard(note: list[i]),
                  ),
          ),
        ],
      ),
      floatingActionButton: archived
          ? null
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                FloatingActionButton.small(
                  heroTag: 'notes-checklist',
                  tooltip: 'New checklist',
                  onPressed: () => NoteEditorScreen.open(context, checklist: true),
                  child: const Icon(Icons.checklist_rounded),
                ),
                const SizedBox(height: 12),
                FloatingActionButton.extended(
                  heroTag: 'notes-fab',
                  onPressed: () => NoteEditorScreen.open(context),
                  icon: const Icon(Icons.edit_rounded),
                  label: const Text('New note'),
                ),
              ],
            ),
    );
  }
}

/// Two columns that stack cards of different heights.
class _MasonryGrid extends StatelessWidget {
  const _MasonryGrid({required this.notes});
  final List<Note> notes;

  @override
  Widget build(BuildContext context) {
    final left = <Note>[];
    final right = <Note>[];
    var lh = 0.0;
    var rh = 0.0;
    for (final n in notes) {
      final h = 80.0 + (n.plainText.length.clamp(0, 240)) / 3 + (n.title.isEmpty ? 0 : 20);
      if (lh <= rh) {
        left.add(n);
        lh += h;
      } else {
        right.add(n);
        rh += h;
      }
    }
    Widget column(List<Note> list) => Column(
      children: [
        for (final n in list)
          Padding(padding: const EdgeInsets.only(bottom: 10), child: NoteCard(note: n)),
      ],
    );
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 110),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: column(left)),
          const SizedBox(width: 10),
          Expanded(child: column(right)),
        ],
      ),
    );
  }
}

class NoteCard extends StatelessWidget {
  const NoteCard({super.key, required this.note});
  final Note note;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final bg = Palette.noteColor(note.colorIndex, theme.brightness);
    final checked = note.items.where((i) => i.checked).length;
    return Card(
      color: note.colorIndex == 0 ? null : bg,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => NoteEditorScreen.open(context, note: note),
        onLongPress: () => _actions(context),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      note.title.isEmpty ? 'Untitled' : note.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: note.title.isEmpty ? scheme.onSurfaceVariant : null,
                      ),
                    ),
                  ),
                  if (note.pinned) Icon(Icons.push_pin_rounded, size: 16, color: scheme.primary),
                ],
              ),
              const SizedBox(height: 6),
              if (note.isChecklist) ...[
                for (final item in note.items.take(5))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 2),
                    child: Row(
                      children: [
                        Icon(
                          item.checked ? Icons.check_box_rounded : Icons.check_box_outline_blank_rounded,
                          size: 16,
                          color: scheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            item.text,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              decoration: item.checked ? TextDecoration.lineThrough : null,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                if (note.items.length > 5)
                  Text(
                    '+${note.items.length - 5} more',
                    style: theme.textTheme.labelSmall?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                if (note.items.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  LinearProgressIndicator(
                    value: checked / note.items.length,
                    borderRadius: BorderRadius.circular(4),
                    minHeight: 4,
                  ),
                ],
              ] else if (note.content.isNotEmpty)
                Text(
                  note.content,
                  maxLines: 8,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(height: 1.4),
                ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  for (final t in note.tags.take(3))
                    Text(
                      '#$t',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  Text(
                    DateFormat('d MMM').format(note.updatedAt),
                    style: theme.textTheme.labelSmall?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _actions(BuildContext context) async {
    final notes = context.read<NotesController>();
    await showModalBottomSheet<void>(
      context: context,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: Icon(note.pinned ? Icons.push_pin_outlined : Icons.push_pin_rounded),
              title: Text(note.pinned ? 'Unpin' : 'Pin to top'),
              onTap: () {
                Navigator.pop(sheet);
                notes.togglePin(note);
              },
            ),
            ListTile(
              leading: Icon(note.archived ? Icons.unarchive_outlined : Icons.archive_outlined),
              title: Text(note.archived ? 'Restore from archive' : 'Archive'),
              onTap: () {
                Navigator.pop(sheet);
                notes.setArchived(note, !note.archived);
              },
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline_rounded),
              title: const Text('Delete'),
              onTap: () async {
                Navigator.pop(sheet);
                final removed = await notes.delete(note.id);
                if (removed != null && context.mounted) {
                  showSnack(context, 'Note deleted', actionLabel: 'Undo', onAction: () => notes.restore(removed));
                }
              },
            ),
          ],
        ),
      ),
    );
  }
}
