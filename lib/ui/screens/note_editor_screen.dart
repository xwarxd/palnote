import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/theme/palette.dart';
import '../../core/utils/ids.dart';
import '../../data/models/note.dart';
import '../../services/share_helper.dart';
import '../../state/notes_controller.dart';
import '../widgets/common.dart';

/// Edits a note or checklist. Changes are saved when leaving the screen.
class NoteEditorScreen extends StatefulWidget {
  const NoteEditorScreen({super.key, this.note, this.checklist = false});

  final Note? note;
  final bool checklist;

  static Future<void> open(BuildContext context, {Note? note, bool checklist = false}) =>
      Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => NoteEditorScreen(note: note, checklist: checklist)),
      );

  @override
  State<NoteEditorScreen> createState() => _NoteEditorScreenState();
}

class _ItemField {
  _ItemField(String text, this.checked)
    : controller = TextEditingController(text: text),
      focus = FocusNode();
  final TextEditingController controller;
  final FocusNode focus;
  bool checked;

  void dispose() {
    controller.dispose();
    focus.dispose();
  }
}

class _NoteEditorScreenState extends State<NoteEditorScreen> {
  late final String _id;
  late final DateTime _createdAt;
  late final TextEditingController _title;
  late final TextEditingController _content;
  late int _color;
  late bool _pinned;
  late bool _archived;
  late bool _isChecklist;
  late List<String> _tags;
  final List<_ItemField> _items = [];
  bool _deleted = false;

  @override
  void initState() {
    super.initState();
    final n = widget.note;
    _id = n?.id ?? newId();
    _createdAt = n?.createdAt ?? DateTime.now();
    _title = TextEditingController(text: n?.title ?? '');
    _content = TextEditingController(text: n?.content ?? '');
    _color = n?.colorIndex ?? 0;
    _pinned = n?.pinned ?? false;
    _archived = n?.archived ?? false;
    _isChecklist = n?.isChecklist ?? widget.checklist;
    _tags = [...?n?.tags];
    for (final i in n?.items ?? const <ChecklistItem>[]) {
      _items.add(_ItemField(i.text, i.checked));
    }
    if (_isChecklist && _items.isEmpty) _items.add(_ItemField('', false));
  }

  @override
  void dispose() {
    _title.dispose();
    _content.dispose();
    for (final i in _items) {
      i.dispose();
    }
    super.dispose();
  }

  Note _current() => Note(
    id: _id,
    title: _title.text.trim(),
    content: _content.text,
    colorIndex: _color,
    pinned: _pinned,
    archived: _archived,
    isChecklist: _isChecklist,
    items: _items
        .where((i) => i.controller.text.trim().isNotEmpty)
        .map((i) => ChecklistItem(text: i.controller.text.trim(), checked: i.checked))
        .toList(),
    tags: _tags,
    createdAt: _createdAt,
    updatedAt: DateTime.now(),
  );

  bool _changed(Note now) {
    final old = widget.note;
    if (old == null) return true;
    return old.title != now.title ||
        old.content != now.content ||
        old.colorIndex != now.colorIndex ||
        old.pinned != now.pinned ||
        old.archived != now.archived ||
        old.isChecklist != now.isChecklist ||
        old.tags.join(',') != now.tags.join(',') ||
        old.items.length != now.items.length ||
        List.generate(old.items.length, (i) => i).any(
          (i) => old.items[i].text != now.items[i].text || old.items[i].checked != now.items[i].checked,
        );
  }

  Future<void> _persist() async {
    if (_deleted) return;
    final note = _current();
    final notes = context.read<NotesController>();
    if (note.isEmpty) {
      if (widget.note != null) await notes.delete(_id);
      return;
    }
    if (_changed(note)) await notes.save(note);
  }

  void _toggleChecklist() {
    setState(() {
      if (_isChecklist) {
        final lines = _items.map((i) => i.controller.text).where((t) => t.trim().isNotEmpty);
        final joined = lines.join('\n');
        _content.text = _content.text.trim().isEmpty ? joined : '${_content.text}\n$joined';
        for (final i in _items) {
          i.dispose();
        }
        _items.clear();
        _isChecklist = false;
      } else {
        for (final line in _content.text.split('\n')) {
          if (line.trim().isNotEmpty) _items.add(_ItemField(line.trim(), false));
        }
        if (_items.isEmpty) _items.add(_ItemField('', false));
        _content.clear();
        _isChecklist = true;
      }
    });
  }

  void _addItem({int? after}) {
    final field = _ItemField('', false);
    setState(() {
      if (after == null || after >= _items.length - 1) {
        _items.add(field);
      } else {
        _items.insert(after + 1, field);
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => field.focus.requestFocus());
  }

  Future<void> _editTags() async {
    final controller = TextEditingController(text: _tags.join(', '));
    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Tags'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: 'work, ideas, recipes',
            helperText: 'Separate tags with commas',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, controller.text), child: const Text('Save')),
        ],
      ),
    );
    controller.dispose();
    if (result == null) return;
    setState(() {
      _tags = result
          .split(',')
          .map((t) => t.trim().replaceAll('#', ''))
          .where((t) => t.isNotEmpty)
          .toSet()
          .toList();
    });
  }

  Future<void> _delete() async {
    final ok = await confirm(context, title: 'Delete note?', message: 'This note will be removed.');
    if (!ok || !mounted) return;
    final notes = context.read<NotesController>();
    final messenger = ScaffoldMessenger.of(context);
    _deleted = true;
    final removed = await notes.delete(_id);
    if (!mounted) return;
    Navigator.pop(context);
    if (removed != null) {
      messenger.showSnackBar(
        SnackBar(
          content: const Text('Note deleted'),
          action: SnackBarAction(label: 'Undo', onPressed: () => notes.restore(removed)),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final bg = _color == 0 ? scheme.surface : Palette.noteColor(_color, theme.brightness);

    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) _persist();
      },
      child: Scaffold(
        backgroundColor: bg,
        appBar: AppBar(
          backgroundColor: bg,
          actions: [
            IconButton(
              tooltip: _pinned ? 'Unpin' : 'Pin',
              icon: Icon(_pinned ? Icons.push_pin_rounded : Icons.push_pin_outlined),
              onPressed: () => setState(() => _pinned = !_pinned),
            ),
            IconButton(
              tooltip: _isChecklist ? 'Turn into text' : 'Turn into checklist',
              icon: Icon(_isChecklist ? Icons.notes_rounded : Icons.checklist_rounded),
              onPressed: _toggleChecklist,
            ),
            PopupMenuButton<String>(
              tooltip: 'More',
              onSelected: (v) async {
                switch (v) {
                  case 'tags':
                    await _editTags();
                  case 'archive':
                    setState(() => _archived = !_archived);
                    if (mounted) Navigator.pop(context);
                  case 'share':
                    final n = _current();
                    final body = n.isChecklist
                        ? n.items.map((i) => '${i.checked ? '[x]' : '[ ]'} ${i.text}').join('\n')
                        : n.content;
                    await ShareHelper.shareText(
                      n.title.isEmpty ? body : '${n.title}\n\n$body',
                      subject: n.title,
                    );
                  case 'delete':
                    await _delete();
                }
              },
              itemBuilder: (context) => [
                const PopupMenuItem(value: 'tags', child: Text('Edit tags')),
                PopupMenuItem(value: 'archive', child: Text(_archived ? 'Unarchive' : 'Archive')),
                const PopupMenuItem(value: 'share', child: Text('Share')),
                if (widget.note != null) const PopupMenuItem(value: 'delete', child: Text('Delete')),
              ],
            ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          children: [
            TextField(
              controller: _title,
              textCapitalization: TextCapitalization.sentences,
              style: theme.textTheme.headlineSmall,
              decoration: const InputDecoration(
                hintText: 'Title',
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                contentPadding: EdgeInsets.symmetric(vertical: 8),
              ),
            ),
            if (_tags.isNotEmpty)
              Wrap(
                spacing: 6,
                children: [
                  for (final t in _tags)
                    InputChip(
                      label: Text('#$t'),
                      onDeleted: () => setState(() => _tags.remove(t)),
                      visualDensity: VisualDensity.compact,
                    ),
                ],
              ),
            if (_isChecklist) ...[
              for (var i = 0; i < _items.length; i++)
                Row(
                  key: ObjectKey(_items[i]),
                  children: [
                    Checkbox(
                      value: _items[i].checked,
                      onChanged: (v) => setState(() => _items[i].checked = v ?? false),
                    ),
                    Expanded(
                      child: TextField(
                        controller: _items[i].controller,
                        focusNode: _items[i].focus,
                        textCapitalization: TextCapitalization.sentences,
                        textInputAction: TextInputAction.next,
                        onSubmitted: (_) => _addItem(after: i),
                        style: TextStyle(
                          decoration: _items[i].checked ? TextDecoration.lineThrough : null,
                          color: _items[i].checked ? scheme.onSurfaceVariant : null,
                        ),
                        decoration: const InputDecoration(
                          hintText: 'List item',
                          filled: false,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          isDense: true,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Remove item',
                      icon: const Icon(Icons.close_rounded, size: 18),
                      onPressed: () => setState(() => _items.removeAt(i).dispose()),
                    ),
                  ],
                ),
              TextButton.icon(
                onPressed: _addItem,
                icon: const Icon(Icons.add_rounded),
                label: const Text('Add item'),
              ),
            ] else
              TextField(
                controller: _content,
                autofocus: widget.note == null,
                maxLines: null,
                minLines: 12,
                keyboardType: TextInputType.multiline,
                textCapitalization: TextCapitalization.sentences,
                style: theme.textTheme.bodyLarge?.copyWith(height: 1.5),
                decoration: const InputDecoration(
                  hintText: 'Start writing...',
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                ),
              ),
          ],
        ),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Row(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: ColorChoice(
                      size: 28,
                      colors: Palette.noteLight
                          .asMap()
                          .keys
                          .map((i) => Palette.noteColor(i, theme.brightness))
                          .toList(),
                      selected: _color,
                      onSelected: (i) => setState(() => _color = i),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  widget.note == null
                      ? 'New'
                      : 'Edited ${DateFormat('d MMM, HH:mm').format(widget.note!.updatedAt)}',
                  style: theme.textTheme.labelSmall?.copyWith(color: scheme.onSurfaceVariant),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
