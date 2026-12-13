import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_icons.dart';
import '../../core/theme/palette.dart';
import '../../core/utils/date_utils.dart';
import '../../core/utils/ids.dart';
import '../../data/models/routine.dart';
import '../../data/models/task_item.dart';
import '../../state/planner_controller.dart';
import '../../state/routines_controller.dart';
import '../../state/settings_controller.dart';
import '../widgets/common.dart';
import 'apply_routine_sheet.dart';
import 'task_editor_screen.dart';

/// Reusable day plans ("Workday", "Weekend", "Exam week" ...).
class RoutinesScreen extends StatelessWidget {
  const RoutinesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<RoutinesController>();
    final routines = controller.routines;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Routines')),
      body: routines.isEmpty
          ? EmptyState(
              icon: Icons.view_agenda_outlined,
              title: 'Plan different kinds of days',
              message:
                  'A routine is a ready-made plan, like "Workday" or "Weekend". Apply it to any day, or to every Monday to Friday, in one tap.',
              action: Wrap(
                spacing: 8,
                children: [
                  OutlinedButton(
                    onPressed: controller.addSamples,
                    child: const Text('Add examples'),
                  ),
                  FilledButton(
                    onPressed: () => RoutineEditorScreen.open(context),
                    child: const Text('Create routine'),
                  ),
                ],
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 110),
              itemCount: routines.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (context, i) {
                final r = routines[i];
                final color = Color(r.colorValue);
                final sorted = r.sortedItems;
                return SoftCard(
                  onTap: () => RoutineEditorScreen.open(context, routine: r),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          CircleAvatar(
                            backgroundColor: color.withValues(alpha: 0.15),
                            child: Icon(AppIcons.of(r.iconKey), color: color),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(r.name, style: theme.textTheme.titleMedium),
                                Text(
                                  [
                                    '${r.items.length} tasks',
                                    if (r.weekdays.isNotEmpty)
                                      (r.weekdays.toList()..sort())
                                          .map(DateUtil.weekdayShort)
                                          .join(', '),
                                  ].join(' · '),
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          FilledButton.tonal(
                            onPressed: () => ApplyRoutineSheet.show(
                              context,
                              initialDate: context.read<PlannerController>().selectedDate,
                              routine: r,
                            ),
                            child: const Text('Apply'),
                          ),
                        ],
                      ),
                      if (r.description.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(r.description, style: theme.textTheme.bodyMedium),
                      ],
                      if (sorted.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final item in sorted.take(6))
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(
                                  color: color.withValues(alpha: 0.10),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  item.startMinutes == null
                                      ? item.title
                                      : '${DateUtil.formatMinutes(item.startMinutes!, use24h: context.read<SettingsController>().value.use24h)}  ${item.title}',
                                  style: theme.textTheme.labelSmall,
                                ),
                              ),
                            if (sorted.length > 6)
                              Text('+${sorted.length - 6}', style: theme.textTheme.labelSmall),
                          ],
                        ),
                      ],
                    ],
                  ),
                );
              },
            ),
      floatingActionButton: routines.isEmpty
          ? null
          : FloatingActionButton.extended(
              heroTag: 'routines-fab',
              onPressed: () => RoutineEditorScreen.open(context),
              icon: const Icon(Icons.add_rounded),
              label: const Text('New routine'),
            ),
    );
  }
}

class RoutineEditorScreen extends StatefulWidget {
  const RoutineEditorScreen({super.key, this.routine});
  final Routine? routine;

  static Future<void> open(BuildContext context, {Routine? routine}) => Navigator.of(context).push(
    MaterialPageRoute(builder: (_) => RoutineEditorScreen(routine: routine)),
  );

  @override
  State<RoutineEditorScreen> createState() => _RoutineEditorScreenState();
}

class _RoutineEditorScreenState extends State<RoutineEditorScreen> {
  late final TextEditingController _name;
  late final TextEditingController _description;
  late int _colorIndex;
  late String _iconKey;
  late Set<int> _weekdays;
  late List<RoutineItem> _items;

  static const _iconChoices = [
    'sun', 'work', 'home', 'study', 'fitness', 'meditation', 'travel', 'family', 'sleep', 'star',
  ];

  @override
  void initState() {
    super.initState();
    final r = widget.routine;
    _name = TextEditingController(text: r?.name ?? '');
    _description = TextEditingController(text: r?.description ?? '');
    final idx = Palette.swatches.indexWhere((c) => c.toARGB32() == r?.colorValue);
    _colorIndex = idx < 0 ? 0 : idx;
    _iconKey = r?.iconKey ?? 'sun';
    _weekdays = {...?r?.weekdays};
    _items = [...?r?.items];
  }

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty) {
      showSnack(context, 'Give the routine a name');
      return;
    }
    final now = DateTime.now();
    final r = Routine(
      id: widget.routine?.id ?? newId(),
      name: name,
      description: _description.text.trim(),
      colorValue: Palette.swatches[_colorIndex].toARGB32(),
      iconKey: _iconKey,
      weekdays: _weekdays,
      items: [..._items]..sort(RoutineItem.compare),
      createdAt: widget.routine?.createdAt ?? now,
      updatedAt: now,
    );
    await context.read<RoutinesController>().save(r);
    if (mounted) Navigator.pop(context);
  }

  Future<void> _editItem([int? index]) async {
    final result = await showModalBottomSheet<RoutineItem>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _RoutineItemSheet(item: index == null ? null : _items[index]),
    );
    if (result == null) return;
    setState(() {
      if (index == null) {
        _items.add(result);
      } else {
        _items[index] = result;
      }
      _items.sort(RoutineItem.compare);
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final settings = context.watch<SettingsController>().value;
    final planner = context.watch<PlannerController>();

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.routine == null ? 'New routine' : 'Edit routine'),
        actions: [
          if (widget.routine != null)
            IconButton(
              tooltip: 'Delete routine',
              icon: const Icon(Icons.delete_outline_rounded),
              onPressed: () async {
                final ok = await confirm(
                  context,
                  title: 'Delete routine?',
                  message: 'Tasks already added from it stay in your plan.',
                );
                if (!ok || !context.mounted) return;
                await context.read<RoutinesController>().delete(widget.routine!.id);
                if (context.mounted) Navigator.pop(context);
              },
            ),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton(onPressed: _save, child: const Text('Save')),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          TextField(
            controller: _name,
            textCapitalization: TextCapitalization.words,
            style: theme.textTheme.titleLarge,
            decoration: const InputDecoration(hintText: 'Routine name, e.g. Workday'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _description,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(hintText: 'Description (optional)'),
          ),
          const SectionHeader('Look', padding: EdgeInsets.fromLTRB(4, 20, 4, 8)),
          SoftCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ColorChoice(
                  colors: Palette.swatches,
                  selected: _colorIndex,
                  onSelected: (i) => setState(() => _colorIndex = i),
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final k in _iconChoices)
                      ChoiceChip(
                        label: Icon(AppIcons.of(k), size: 20),
                        selected: _iconKey == k,
                        onSelected: (_) => setState(() => _iconKey = k),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SectionHeader('Usual days', padding: EdgeInsets.fromLTRB(4, 20, 4, 8)),
          SoftCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                WeekdayPicker(
                  selected: _weekdays,
                  firstWeekday: settings.firstWeekday,
                  onChanged: (d) => setState(() => _weekdays = d),
                ),
                const SizedBox(height: 8),
                Text(
                  'Pre-selected when you apply this routine to several days.',
                  style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                ),
              ],
            ),
          ),
          SectionHeader(
            'Tasks · ${_items.length}',
            padding: const EdgeInsets.fromLTRB(4, 20, 0, 8),
            trailing: TextButton.icon(
              onPressed: () => _editItem(),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Add'),
            ),
          ),
          if (_items.isEmpty)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                'Add the tasks that make up this kind of day.',
                style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
              ),
            ),
          for (var i = 0; i < _items.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Card(
                child: ListTile(
                  leading: SizedBox(
                    width: 64,
                    child: Text(
                      _items[i].startMinutes == null
                          ? 'Anytime'
                          : DateUtil.formatMinutes(_items[i].startMinutes!, use24h: settings.use24h),
                      style: theme.textTheme.labelLarge?.copyWith(color: scheme.primary),
                    ),
                  ),
                  title: Text(_items[i].title),
                  subtitle: Text(
                    [
                      if (_items[i].durationMinutes != null) DateUtil.formatDuration(_items[i].durationMinutes!),
                      ?planner.categoryById(_items[i].categoryId)?.name,
                      if (_items[i].reminderEnabled && _items[i].startMinutes != null)
                        _items[i].alarmStyle == AlarmStyle.alarm ? 'Alarm' : 'Reminder',
                    ].join(' · '),
                  ),
                  trailing: IconButton(
                    tooltip: 'Remove',
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => setState(() => _items.removeAt(i)),
                  ),
                  onTap: () => _editItem(i),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _RoutineItemSheet extends StatefulWidget {
  const _RoutineItemSheet({this.item});
  final RoutineItem? item;

  @override
  State<_RoutineItemSheet> createState() => _RoutineItemSheetState();
}

class _RoutineItemSheetState extends State<_RoutineItemSheet> {
  late final TextEditingController _title;
  int? _start;
  int? _duration;
  String? _categoryId;
  bool _reminder = true;
  AlarmStyle _style = AlarmStyle.notification;

  @override
  void initState() {
    super.initState();
    final i = widget.item;
    _title = TextEditingController(text: i?.title ?? '');
    _start = i?.startMinutes;
    _duration = i?.durationMinutes;
    _categoryId = i?.categoryId;
    _reminder = i?.reminderEnabled ?? true;
    _style = i?.alarmStyle ?? AlarmStyle.notification;
  }

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final settings = context.watch<SettingsController>().value;
    final categories = context.watch<PlannerController>().categories;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.of(context).viewInsets.bottom + 20),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.item == null ? 'Add task' : 'Edit task', style: theme.textTheme.titleLarge),
            const SizedBox(height: 12),
            TextField(
              controller: _title,
              autofocus: widget.item == null,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(hintText: 'Task'),
            ),
            const SizedBox(height: 8),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.schedule_rounded),
              title: Text(
                _start == null ? 'Anytime' : DateUtil.formatMinutes(_start!, use24h: settings.use24h),
              ),
              trailing: _start == null
                  ? null
                  : IconButton(
                      tooltip: 'Anytime',
                      icon: const Icon(Icons.clear_rounded),
                      onPressed: () => setState(() => _start = null),
                    ),
              onTap: () async {
                final m = await pickTime(context, initialMinutes: _start, use24h: settings.use24h);
                if (m != null) setState(() => _start = m);
              },
            ),
            if (_start != null) ...[
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ChoiceChip(
                    label: const Text('No duration'),
                    selected: _duration == null,
                    onSelected: (_) => setState(() => _duration = null),
                  ),
                  for (final d in kDurationChoices)
                    ChoiceChip(
                      label: Text(DateUtil.formatDuration(d)),
                      selected: _duration == d,
                      onSelected: (_) => setState(() => _duration = d),
                    ),
                ],
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Remind me'),
                value: _reminder,
                onChanged: (v) => setState(() => _reminder = v),
              ),
              if (_reminder)
                SegmentedButton<AlarmStyle>(
                  segments: const [
                    ButtonSegment(value: AlarmStyle.notification, label: Text('Notification')),
                    ButtonSegment(value: AlarmStyle.alarm, label: Text('Alarm')),
                  ],
                  selected: {_style},
                  onSelectionChanged: (s) => setState(() => _style = s.first),
                ),
            ],
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ChoiceChip(
                  label: const Text('No category'),
                  selected: _categoryId == null,
                  onSelected: (_) => setState(() => _categoryId = null),
                ),
                for (final c in categories)
                  ChoiceChip(
                    avatar: Icon(AppIcons.of(c.iconKey), size: 18, color: c.color),
                    label: Text(c.name),
                    selected: _categoryId == c.id,
                    onSelected: (_) => setState(() => _categoryId = c.id),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () {
                  final title = _title.text.trim();
                  if (title.isEmpty) return;
                  Navigator.pop(
                    context,
                    RoutineItem(
                      title: title,
                      startMinutes: _start,
                      durationMinutes: _start == null ? null : _duration,
                      categoryId: _categoryId,
                      priority: widget.item?.priority ?? 0,
                      reminderEnabled: _reminder,
                      reminderOffsetMinutes: widget.item?.reminderOffsetMinutes ?? 0,
                      alarmStyle: _style,
                      notes: widget.item?.notes ?? '',
                    ),
                  );
                },
                child: const Text('Done'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
