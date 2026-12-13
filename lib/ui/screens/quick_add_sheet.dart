import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/utils/date_utils.dart';
import '../../core/utils/ids.dart';
import '../../data/models/task_item.dart';
import '../../services/quick_add_parser.dart';
import '../../state/planner_controller.dart';
import '../../state/settings_controller.dart';
import 'task_editor_screen.dart';

/// One-line task entry that understands phrases like
/// "Gym tomorrow at 6pm for 1h !high #health".
class QuickAddSheet extends StatefulWidget {
  const QuickAddSheet({super.key, required this.date});
  final DateTime date;

  static Future<void> show(BuildContext context, DateTime date) =>
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (_) => QuickAddSheet(date: date),
      );

  @override
  State<QuickAddSheet> createState() => _QuickAddSheetState();
}

class _QuickAddSheetState extends State<QuickAddSheet> {
  final _controller = TextEditingController();
  QuickAddResult _parsed = const QuickAddResult(title: '');

  @override
  void initState() {
    super.initState();
    _controller.addListener(() {
      setState(() => _parsed = QuickAddParser.parse(_controller.text));
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  TaskItem _buildTask() {
    final planner = context.read<PlannerController>();
    final settings = context.read<SettingsController>().value;
    final now = DateTime.now();
    String? categoryId;
    if (_parsed.categoryName != null) {
      final name = _parsed.categoryName!.toLowerCase();
      for (final c in planner.categories) {
        if (c.name.toLowerCase().startsWith(name)) {
          categoryId = c.id;
          break;
        }
      }
    }
    return TaskItem(
      id: newId(),
      title: _parsed.title,
      date: _parsed.date ?? widget.date,
      startMinutes: _parsed.startMinutes,
      durationMinutes: _parsed.durationMinutes,
      priority: _parsed.priority ?? 0,
      categoryId: categoryId,
      reminderEnabled: _parsed.startMinutes != null,
      reminderOffsetMinutes: settings.defaultReminderOffset,
      alarmStyle: settings.defaultAlarmStyle,
      createdAt: now,
      updatedAt: now,
    );
  }

  Future<void> _add() async {
    if (_parsed.title.isEmpty) return;
    final planner = context.read<PlannerController>();
    final task = _buildTask();
    await planner.saveTask(task);
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    Navigator.pop(context);
    messenger.showSnackBar(
      SnackBar(content: Text('Added to ${DateUtil.relativeLabel(task.date)}')),
    );
  }

  void _openFull() {
    final draft = _parsed.title.isEmpty ? null : _buildTask();
    final nav = Navigator.of(context);
    nav.pop();
    TaskEditorScreen.open(nav.context, date: widget.date, draft: draft);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final use24h = context.select<SettingsController, bool>((s) => s.value.use24h);
    final chips = <String>[
      DateUtil.relativeLabel(_parsed.date ?? widget.date),
      if (_parsed.startMinutes != null)
        DateUtil.formatMinutes(_parsed.startMinutes!, use24h: use24h),
      if (_parsed.durationMinutes != null)
        DateUtil.formatDuration(_parsed.durationMinutes!),
      if (_parsed.priority != null)
        const ['Low', 'Medium', 'High'][_parsed.priority!],
      if (_parsed.categoryName != null) '#${_parsed.categoryName}',
    ];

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
          Text('Quick add', style: theme.textTheme.titleLarge),
          const SizedBox(height: 4),
          Text(
            'Try "Call mom tomorrow at 6pm for 30m !high #personal"',
            style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _controller,
            autofocus: true,
            textCapitalization: TextCapitalization.sentences,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _add(),
            decoration: const InputDecoration(
              hintText: 'Add a task',
              prefixIcon: Icon(Icons.bolt_rounded),
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final c in chips)
                Chip(
                  label: Text(c),
                  visualDensity: VisualDensity.compact,
                  backgroundColor: scheme.primary.withValues(alpha: 0.10),
                  side: BorderSide.none,
                ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              TextButton.icon(
                onPressed: _openFull,
                icon: const Icon(Icons.tune_rounded),
                label: const Text('More options'),
              ),
              const Spacer(),
              FilledButton.icon(
                onPressed: _parsed.title.isEmpty ? null : _add,
                icon: const Icon(Icons.add_rounded),
                label: const Text('Add'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
