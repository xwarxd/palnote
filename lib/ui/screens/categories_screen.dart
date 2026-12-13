import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_icons.dart';
import '../../core/theme/palette.dart';
import '../../core/utils/ids.dart';
import '../../data/models/category.dart';
import '../../state/planner_controller.dart';
import '../widgets/common.dart';

class CategoriesScreen extends StatelessWidget {
  const CategoriesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final planner = context.watch<PlannerController>();
    final categories = planner.categories;
    return Scaffold(
      appBar: AppBar(title: const Text('Categories')),
      body: categories.isEmpty
          ? const EmptyState(
              icon: Icons.label_outline_rounded,
              title: 'No categories',
              message:
                  'Categories colour-code your tasks, like Work or Health.',
            )
          : ReorderableListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 110),
              itemCount: categories.length,
              onReorderItem: planner.reorderCategories,
              itemBuilder: (context, i) {
                final c = categories[i];
                final count = planner.taskCountForCategory(c.id);
                return Padding(
                  key: ValueKey(c.id),
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Card(
                    child: ListTile(
                      leading: CircleAvatar(
                        backgroundColor: c.color.withValues(alpha: 0.15),
                        child: Icon(AppIcons.of(c.iconKey), color: c.color),
                      ),
                      title: Text(
                        c.name,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text('$count task${count == 1 ? '' : 's'}'),
                      trailing: const Icon(Icons.drag_handle_rounded),
                      onTap: () => _edit(context, c),
                    ),
                  ),
                );
              },
            ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'cat-fab',
        onPressed: () => _edit(context, null),
        icon: const Icon(Icons.add_rounded),
        label: const Text('New category'),
      ),
    );
  }

  Future<void> _edit(BuildContext context, TaskCategory? existing) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _CategorySheet(existing: existing),
    );
  }
}

class _CategorySheet extends StatefulWidget {
  const _CategorySheet({this.existing});
  final TaskCategory? existing;

  @override
  State<_CategorySheet> createState() => _CategorySheetState();
}

class _CategorySheetState extends State<_CategorySheet> {
  late final TextEditingController _name;
  late int _color;
  late String _icon;

  @override
  void initState() {
    super.initState();
    final c = widget.existing;
    _name = TextEditingController(text: c?.name ?? '');
    final idx = Palette.swatches.indexWhere(
      (s) => s.toARGB32() == c?.colorValue,
    );
    _color = idx < 0 ? 0 : idx;
    _icon = c?.iconKey ?? 'label';
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final planner = context.read<PlannerController>();
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // The fields scroll; the buttons below stay in view on small phones.
          Flexible(
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.existing == null ? 'New category' : 'Edit category',
                    style: theme.textTheme.titleLarge,
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _name,
                    autofocus: widget.existing == null,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(hintText: 'Name'),
                  ),
                  const SizedBox(height: 16),
                  ColorChoice(
                    colors: Palette.swatches,
                    selected: _color,
                    onSelected: (i) => setState(() => _color = i),
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final k in AppIcons.catalog.keys)
                        ChoiceChip(
                          label: Icon(AppIcons.of(k), size: 20),
                          selected: _icon == k,
                          onSelected: (_) => setState(() => _icon = k),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              if (widget.existing != null)
                TextButton.icon(
                  style: TextButton.styleFrom(
                    foregroundColor: theme.colorScheme.error,
                  ),
                  onPressed: () async {
                    final ok = await confirm(
                      context,
                      title: 'Delete category?',
                      message: 'Its tasks are kept, without a category.',
                    );
                    if (!ok) return;
                    await planner.deleteCategory(widget.existing!.id);
                    if (context.mounted) Navigator.pop(context);
                  },
                  icon: const Icon(Icons.delete_outline_rounded),
                  label: const Text('Delete'),
                ),
              const Spacer(),
              FilledButton(
                onPressed: () async {
                  final name = _name.text.trim();
                  if (name.isEmpty) return;
                  await planner.saveCategory(
                    TaskCategory(
                      id: widget.existing?.id ?? newId(),
                      name: name,
                      colorValue: Palette.swatches[_color].toARGB32(),
                      iconKey: _icon,
                      sortOrder:
                          widget.existing?.sortOrder ??
                          planner.categories.length,
                    ),
                  );
                  if (context.mounted) Navigator.pop(context);
                },
                child: const Text('Save'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
