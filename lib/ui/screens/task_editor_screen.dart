import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_icons.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/date_utils.dart';
import '../../core/utils/ids.dart';
import '../../data/models/recurrence.dart';
import '../../data/models/task_item.dart';
import '../../services/notification_service.dart';
import '../../state/planner_controller.dart';
import '../../state/settings_controller.dart';
import '../widgets/common.dart';

const List<int> kDurationChoices = [15, 30, 45, 60, 90, 120];
const List<int> kReminderOffsets = [0, 5, 10, 15, 30, 60, 120, 1440];

String reminderOffsetLabel(int m) {
  if (m == 0) return 'At start time';
  if (m == 1440) return '1 day before';
  if (m >= 60 && m % 60 == 0) return '${m ~/ 60}h before';
  return '$m min before';
}

/// Creates or edits a task.
class TaskEditorScreen extends StatefulWidget {
  const TaskEditorScreen({super.key, this.task, this.initialDate, this.draft});

  /// The task being edited; null to create one.
  final TaskItem? task;
  final DateTime? initialDate;

  /// Prefilled values for a new task (from quick add).
  final TaskItem? draft;

  static Future<void> open(
    BuildContext context, {
    TaskItem? task,
    DateTime? date,
    TaskItem? draft,
  }) => Navigator.of(context).push(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) =>
          TaskEditorScreen(task: task, initialDate: date, draft: draft),
    ),
  );

  @override
  State<TaskEditorScreen> createState() => _TaskEditorScreenState();
}

class _TaskEditorScreenState extends State<TaskEditorScreen> {
  late final TextEditingController _title;
  late final TextEditingController _notes;
  final TextEditingController _subtaskInput = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  late DateTime _date;
  int? _start;
  int? _duration;
  String? _categoryId;
  int _priority = 0;
  late Recurrence _recurrence;
  bool _reminder = false;
  int _offset = 10;
  AlarmStyle _style = AlarmStyle.notification;
  List<Subtask> _subtasks = [];

  bool get _isNew => widget.task == null;

  @override
  void initState() {
    super.initState();
    final settings = context.read<SettingsController>().value;
    final source = widget.task ?? widget.draft;
    _title = TextEditingController(text: source?.title ?? '');
    _notes = TextEditingController(text: source?.notes ?? '');
    _date = DateUtil.dateOnly(
      source?.date ?? widget.initialDate ?? DateTime.now(),
    );
    _start = source?.startMinutes;
    _duration = source?.durationMinutes;
    _categoryId = source?.categoryId;
    _priority = source?.priority ?? 0;
    _recurrence = source?.recurrence ?? const Recurrence();
    _reminder = source?.reminderEnabled ?? false;
    _offset = source?.reminderOffsetMinutes ?? settings.defaultReminderOffset;
    _style = source?.alarmStyle ?? settings.defaultAlarmStyle;
    _subtasks = [...?source?.subtasks];
    if (widget.task == null && widget.draft?.startMinutes != null) {
      _reminder = true;
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _notes.dispose();
    _subtaskInput.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final planner = context.read<PlannerController>();
    final now = DateTime.now();
    final pendingSubtask = _subtaskInput.text.trim();
    final subtasks = [
      ..._subtasks,
      if (pendingSubtask.isNotEmpty) Subtask(title: pendingSubtask),
    ];
    final base = widget.task;
    final task = TaskItem(
      id: base?.id ?? newId(),
      title: _title.text.trim(),
      notes: _notes.text.trim(),
      date: _date,
      startMinutes: _start,
      durationMinutes: _start == null ? null : _duration,
      categoryId: _categoryId,
      priority: _priority,
      recurrence: _recurrence,
      reminderEnabled: _reminder && _start != null,
      reminderOffsetMinutes: _offset,
      alarmStyle: _style,
      subtasks: subtasks,
      createdAt: base?.createdAt ?? now,
      updatedAt: now,
    );
    await planner.saveTask(task);
    if (!mounted) return;
    if (task.hasReminder) {
      final reminders = context.read<ReminderService>();
      final perms = await reminders.permissions();
      if (!perms.notifications) await reminders.requestPermissions();
    }
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _pickStart() async {
    final use24h = context.read<SettingsController>().value.use24h;
    final m = await pickTime(context, initialMinutes: _start, use24h: use24h);
    if (m != null) {
      setState(() {
        final wasAnytime = _start == null;
        _start = m;
        if (wasAnytime && _isNew) _reminder = true;
      });
    }
  }

  Future<void> _pickDate() async {
    final d = await pickDate(context, initial: _date);
    if (d != null) setState(() => _date = DateUtil.dateOnly(d));
  }

  Future<void> _customDuration() async {
    final controller = TextEditingController(text: _duration?.toString() ?? '');
    final value = await showDialog<int>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Duration'),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(suffixText: 'minutes'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(context, int.tryParse(controller.text.trim())),
            child: const Text('Set'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (value != null && value > 0 && value <= 24 * 60) {
      setState(() => _duration = value);
    }
  }

  void _setRepeat(RepeatType type) {
    setState(() {
      _recurrence = _recurrence.copyWith(
        type: type,
        weekdays: type == RepeatType.weekly
            ? (_recurrence.weekdays.isEmpty ? {_date.weekday} : _recurrence.weekdays)
            : const {},
        clearEndDate: type == RepeatType.none,
        interval: 1,
      );
    });
  }

  Future<void> _delete() async {
    final ok = await confirm(
      context,
      title: 'Delete task?',
      message: widget.task!.repeats
          ? 'This removes every occurrence of this repeating task.'
          : 'This task will be removed.',
    );
    if (!ok || !mounted) return;
    final planner = context.read<PlannerController>();
    final messenger = ScaffoldMessenger.of(context);
    final deleted = await planner.deleteTask(widget.task!.id);
    if (!mounted) return;
    Navigator.of(context).pop();
    if (deleted != null) {
      messenger.showSnackBar(
        SnackBar(
          content: const Text('Task deleted'),
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () => planner.restoreTask(deleted),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final settings = context.watch<SettingsController>().value;
    final categories = context.watch<PlannerController>().categories;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.close_rounded),
          tooltip: 'Close',
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(_isNew ? 'New task' : 'Edit task'),
        actions: [
          if (!_isNew)
            IconButton(
              tooltip: 'Delete',
              icon: const Icon(Icons.delete_outline_rounded),
              onPressed: _delete,
            ),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton(onPressed: _save, child: const Text('Save')),
          ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
          children: [
            TextFormField(
              controller: _title,
              autofocus: _isNew && widget.draft == null,
              textCapitalization: TextCapitalization.sentences,
              style: theme.textTheme.titleLarge,
              decoration: const InputDecoration(hintText: 'What do you need to do?'),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'Give the task a title' : null,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _notes,
              minLines: 2,
              maxLines: 6,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                hintText: 'Notes',
                prefixIcon: Icon(Icons.notes_rounded),
              ),
            ),
            const SectionHeader('When', padding: EdgeInsets.fromLTRB(4, 20, 4, 8)),
            SoftCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.event_rounded),
                    title: const Text('Date'),
                    trailing: Text(
                      DateUtil.relativeLabel(_date),
                      style: TextStyle(color: scheme.primary, fontWeight: FontWeight.w600),
                    ),
                    onTap: _pickDate,
                  ),
                  const Divider(indent: 16, endIndent: 16),
                  ListTile(
                    leading: const Icon(Icons.schedule_rounded),
                    title: const Text('Time'),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _start == null
                              ? 'Anytime'
                              : DateUtil.formatMinutes(_start!, use24h: settings.use24h),
                          style: TextStyle(color: scheme.primary, fontWeight: FontWeight.w600),
                        ),
                        if (_start != null)
                          IconButton(
                            tooltip: 'Make it an anytime task',
                            icon: const Icon(Icons.clear_rounded, size: 20),
                            onPressed: () => setState(() {
                              _start = null;
                              _reminder = false;
                            }),
                          ),
                      ],
                    ),
                    onTap: _pickStart,
                  ),
                  if (_start != null) ...[
                    const Divider(indent: 16, endIndent: 16),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Duration', style: theme.textTheme.labelLarge),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              ChoiceChip(
                                label: const Text('None'),
                                selected: _duration == null,
                                onSelected: (_) => setState(() => _duration = null),
                              ),
                              for (final d in kDurationChoices)
                                ChoiceChip(
                                  label: Text(DateUtil.formatDuration(d)),
                                  selected: _duration == d,
                                  onSelected: (_) => setState(() => _duration = d),
                                ),
                              ChoiceChip(
                                label: Text(
                                  _duration != null && !kDurationChoices.contains(_duration)
                                      ? DateUtil.formatDuration(_duration!)
                                      : 'Custom',
                                ),
                                selected: _duration != null &&
                                    !kDurationChoices.contains(_duration),
                                onSelected: (_) => _customDuration(),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SectionHeader('Repeat', padding: EdgeInsets.fromLTRB(4, 20, 4, 8)),
            SoftCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final t in RepeatType.values)
                        ChoiceChip(
                          label: Text(switch (t) {
                            RepeatType.none => 'Once',
                            RepeatType.daily => 'Daily',
                            RepeatType.weekly => 'Weekly',
                            RepeatType.monthly => 'Monthly',
                            RepeatType.yearly => 'Yearly',
                          }),
                          selected: _recurrence.type == t,
                          onSelected: (_) => _setRepeat(t),
                        ),
                    ],
                  ),
                  if (_recurrence.type == RepeatType.daily ||
                      _recurrence.type == RepeatType.weekly) ...[
                    const SizedBox(height: 10),
                    _IntervalStepper(
                      value: _recurrence.step,
                      unit: _recurrence.type == RepeatType.daily ? 'day' : 'week',
                      onChanged: (v) => setState(
                        () => _recurrence = _recurrence.copyWith(interval: v),
                      ),
                    ),
                  ],
                  if (_recurrence.type == RepeatType.weekly) ...[
                    const SizedBox(height: 14),
                    WeekdayPicker(
                      selected: _recurrence.effectiveWeekdays(_date),
                      firstWeekday: settings.firstWeekday,
                      onChanged: (days) {
                        if (days.isEmpty) return;
                        setState(() => _recurrence = _recurrence.copyWith(weekdays: days));
                      },
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: [
                        ActionChip(
                          label: const Text('Weekdays'),
                          onPressed: () => setState(
                            () => _recurrence = _recurrence.copyWith(weekdays: {1, 2, 3, 4, 5}),
                          ),
                        ),
                        ActionChip(
                          label: const Text('Weekends'),
                          onPressed: () => setState(
                            () => _recurrence = _recurrence.copyWith(weekdays: {6, 7}),
                          ),
                        ),
                      ],
                    ),
                  ],
                  if (_recurrence.repeats) ...[
                    const SizedBox(height: 8),
                    Text(
                      _recurrence.describe(_date),
                      style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.event_busy_rounded),
                      title: const Text('Ends'),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            _recurrence.endDate == null
                                ? 'Never'
                                : DateUtil.relativeLabel(_recurrence.endDate!),
                            style: TextStyle(color: scheme.primary, fontWeight: FontWeight.w600),
                          ),
                          if (_recurrence.endDate != null)
                            IconButton(
                              tooltip: 'Repeat forever',
                              icon: const Icon(Icons.clear_rounded, size: 20),
                              onPressed: () => setState(
                                () => _recurrence = _recurrence.copyWith(clearEndDate: true),
                              ),
                            ),
                        ],
                      ),
                      onTap: () async {
                        final d = await pickDate(
                          context,
                          initial: _recurrence.endDate ?? DateUtil.addDays(_date, 30),
                          first: _date,
                        );
                        if (d != null) {
                          setState(() => _recurrence = _recurrence.copyWith(endDate: d));
                        }
                      },
                    ),
                  ],
                ],
              ),
            ),
            const SectionHeader('Reminder', padding: EdgeInsets.fromLTRB(4, 20, 4, 8)),
            SoftCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  SwitchListTile(
                    secondary: const Icon(Icons.notifications_active_outlined),
                    title: const Text('Remind me'),
                    subtitle: Text(
                      _start == null
                          ? 'Set a time to get a reminder'
                          : (_reminder ? reminderOffsetLabel(_offset) : 'Off'),
                    ),
                    value: _reminder && _start != null,
                    onChanged: (v) async {
                      if (_start == null) {
                        await _pickStart();
                        if (_start == null) return;
                      }
                      setState(() => _reminder = v);
                    },
                  ),
                  if (_reminder && _start != null) ...[
                    const Divider(indent: 16, endIndent: 16),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final o in kReminderOffsets)
                                ChoiceChip(
                                  label: Text(reminderOffsetLabel(o)),
                                  selected: _offset == o,
                                  onSelected: (_) => setState(() => _offset = o),
                                ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          SegmentedButton<AlarmStyle>(
                            segments: const [
                              ButtonSegment(
                                value: AlarmStyle.notification,
                                icon: Icon(Icons.notifications_none_rounded),
                                label: Text('Notification'),
                              ),
                              ButtonSegment(
                                value: AlarmStyle.alarm,
                                icon: Icon(Icons.alarm_rounded),
                                label: Text('Alarm'),
                              ),
                            ],
                            selected: {_style},
                            onSelectionChanged: (s) {
                              setState(() => _style = s.first);
                              if (s.first == AlarmStyle.alarm) {
                                context.read<ReminderService>().requestFullScreenPermission();
                              }
                            },
                          ),
                          const SizedBox(height: 8),
                          Text(
                            _style == AlarmStyle.alarm
                                ? 'Rings loudly with your alarm sound and opens a full screen, even on the lock screen.'
                                : 'A normal notification with Mark done and Snooze buttons.',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SectionHeader('Details', padding: EdgeInsets.fromLTRB(4, 20, 4, 8)),
            SoftCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Priority', style: theme.textTheme.labelLarge),
                  const SizedBox(height: 8),
                  SegmentedButton<int>(
                    showSelectedIcon: false,
                    segments: [
                      for (final p in const [0, 1, 2])
                        ButtonSegment(
                          value: p,
                          icon: Icon(Icons.flag_rounded, color: AppTheme.priorityColor(p)),
                          label: Text(const ['Low', 'Medium', 'High'][p]),
                        ),
                    ],
                    selected: {_priority},
                    onSelectionChanged: (s) => setState(() => _priority = s.first),
                  ),
                  const SizedBox(height: 16),
                  Text('Category', style: theme.textTheme.labelLarge),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      ChoiceChip(
                        label: const Text('None'),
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
                ],
              ),
            ),
            const SectionHeader('Checklist', padding: EdgeInsets.fromLTRB(4, 20, 4, 8)),
            SoftCard(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
              child: Column(
                children: [
                  ReorderableListView(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    buildDefaultDragHandles: false,
                    onReorderItem: (a, b) => setState(() {
                      final item = _subtasks.removeAt(a);
                      _subtasks.insert(b.clamp(0, _subtasks.length), item);
                    }),
                    children: [
                      for (var i = 0; i < _subtasks.length; i++)
                        ListTile(
                          key: ValueKey('sub-$i-${_subtasks[i].title}'),
                          contentPadding: const EdgeInsets.only(left: 4),
                          leading: Checkbox(
                            value: _subtasks[i].done,
                            onChanged: (v) => setState(
                              () => _subtasks[i] = _subtasks[i].copyWith(done: v ?? false),
                            ),
                          ),
                          title: Text(_subtasks[i].title),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                tooltip: 'Remove',
                                icon: const Icon(Icons.close_rounded, size: 20),
                                onPressed: () => setState(() => _subtasks.removeAt(i)),
                              ),
                              ReorderableDragStartListener(
                                index: i,
                                child: const Padding(
                                  padding: EdgeInsets.all(8),
                                  child: Icon(Icons.drag_handle_rounded),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                  TextField(
                    controller: _subtaskInput,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: InputDecoration(
                      hintText: 'Add a step',
                      prefixIcon: const Icon(Icons.add_rounded),
                      fillColor: Colors.transparent,
                      suffixIcon: IconButton(
                        tooltip: 'Add step',
                        icon: const Icon(Icons.keyboard_return_rounded),
                        onPressed: _addSubtask,
                      ),
                    ),
                    onSubmitted: (_) => _addSubtask(),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _addSubtask() {
    final text = _subtaskInput.text.trim();
    if (text.isEmpty) return;
    setState(() {
      _subtasks.add(Subtask(title: text));
      _subtaskInput.clear();
    });
  }
}

/// "Every [-] 2 [+] days" control for daily and weekly repeats.
class _IntervalStepper extends StatelessWidget {
  const _IntervalStepper({
    required this.value,
    required this.unit,
    required this.onChanged,
  });

  final int value;
  final String unit;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Text('Every', style: theme.textTheme.bodyLarge),
        const SizedBox(width: 4),
        IconButton(
          tooltip: 'Fewer ${unit}s',
          icon: const Icon(Icons.remove_circle_outline_rounded),
          onPressed: value > 1 ? () => onChanged(value - 1) : null,
        ),
        SizedBox(
          width: 28,
          child: Text(
            '$value',
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
        ),
        IconButton(
          tooltip: 'More ${unit}s',
          icon: const Icon(Icons.add_circle_outline_rounded),
          onPressed: value < 30 ? () => onChanged(value + 1) : null,
        ),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            value == 1 ? unit : '${unit}s',
            style: theme.textTheme.bodyLarge,
          ),
        ),
      ],
    );
  }
}
