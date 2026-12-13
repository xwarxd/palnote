import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_icons.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/date_utils.dart';
import '../../data/models/occurrence.dart';
import '../../data/models/task_item.dart';
import '../../services/calendar_links.dart';
import '../../services/ics_codec.dart';
import '../../services/share_helper.dart';
import '../../state/now_controller.dart';
import '../../state/planner_controller.dart';
import '../../state/settings_controller.dart';
import '../widgets/common.dart';
import 'task_editor_screen.dart';

/// Bottom sheet with a task's details and actions for one occurrence.
class TaskDetailsSheet extends StatelessWidget {
  const TaskDetailsSheet({super.key, required this.taskId, required this.date});

  final String taskId;
  final DateTime date;

  static Future<void> show(BuildContext context, TaskInstance instance) =>
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (_) => TaskDetailsSheet(taskId: instance.task.id, date: instance.date),
      );

  @override
  Widget build(BuildContext context) {
    final planner = context.watch<PlannerController>();
    final settings = context.watch<SettingsController>().value;
    final task = planner.taskById(taskId);
    if (task == null) {
      return const SizedBox(
        height: 160,
        child: Center(child: Text('This task no longer exists.')),
      );
    }
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final done = planner.isDone(task.id, DateUtil.key(date));
    final instance = TaskInstance(task: task, date: date, done: done);
    final category = planner.categoryById(task.categoryId);
    final now = context.watch<NowController>();
    final logged = now.logged(task.id, DateUtil.key(date));
    final running = now.isCurrent(instance);
    final canStart = !done && DateUtil.isSameDay(date, DateUtil.today());

    final timeText = task.startMinutes == null
        ? 'Anytime'
        : [
            DateUtil.formatMinutes(task.startMinutes!, use24h: settings.use24h),
            if (task.durationMinutes != null && task.durationMinutes! > 0)
              DateUtil.formatMinutes(task.endMinutes!, use24h: settings.use24h),
          ].join(' to ');

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.62,
      minChildSize: 0.35,
      maxChildSize: 0.95,
      builder: (context, controller) => ListView(
        controller: controller,
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  task.title,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    decoration: done ? TextDecoration.lineThrough : null,
                  ),
                ),
              ),
              IconButton.filledTonal(
                tooltip: 'Edit',
                icon: const Icon(Icons.edit_rounded),
                onPressed: () {
                  Navigator.pop(context);
                  TaskEditorScreen.open(context, task: task);
                },
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _Pill(icon: Icons.event_rounded, text: DateUtil.relativeLabel(date)),
              _Pill(icon: Icons.schedule_rounded, text: timeText),
              if (category != null)
                _Pill(
                  icon: AppIcons.of(category.iconKey),
                  text: category.name,
                  color: category.color,
                ),
              if (task.priority > 0)
                _Pill(
                  icon: Icons.flag_rounded,
                  text: task.priority == 2 ? 'High priority' : 'Medium priority',
                  color: AppTheme.priorityColor(task.priority),
                ),
              if (task.repeats)
                _Pill(icon: Icons.repeat_rounded, text: task.recurrence.describe(task.date)),
              if (logged.inMinutes > 0)
                _Pill(
                  icon: Icons.timelapse_rounded,
                  text: '${DateUtil.formatDuration(logged.inMinutes)} logged',
                  color: scheme.primary,
                ),
              if (task.hasReminder)
                _Pill(
                  icon: task.alarmStyle == AlarmStyle.alarm
                      ? Icons.alarm_rounded
                      : Icons.notifications_active_outlined,
                  text: reminderOffsetLabel(task.reminderOffsetMinutes),
                ),
            ],
          ),
          if (task.notes.isNotEmpty) ...[
            const SizedBox(height: 16),
            SoftCard(child: SelectableText(task.notes, style: theme.textTheme.bodyMedium)),
          ],
          if (task.subtasks.isNotEmpty) ...[
            const SectionHeader('Checklist', padding: EdgeInsets.fromLTRB(0, 18, 0, 6)),
            for (var i = 0; i < task.subtasks.length; i++)
              Builder(builder: (context) {
                final ticked = planner.subtaskDone(task, i, date);
                return CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  value: ticked,
                  title: Text(
                    task.subtasks[i].title,
                    style: TextStyle(
                      decoration: ticked ? TextDecoration.lineThrough : null,
                    ),
                  ),
                  onChanged: (_) => planner.toggleSubtask(task, i, day: date),
                );
              }),
          ],
          const SizedBox(height: 18),
          Row(
            children: [
              if (canStart) ...[
                Expanded(
                  child: FilledButton.tonalIcon(
                    onPressed: () async {
                      if (running) {
                        await now.stop();
                      } else {
                        await now.start(instance: instance);
                        if (context.mounted) Navigator.pop(context);
                      }
                    },
                    icon: Icon(running ? Icons.pause_rounded : Icons.play_arrow_rounded),
                    label: Text(running ? 'Stop' : 'Start now'),
                  ),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: FilledButton.icon(
                  onPressed: () => planner.toggleDone(instance),
                  icon: Icon(done ? Icons.undo_rounded : Icons.check_rounded),
                  label: Text(done ? 'Not done' : 'Done'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () async {
                    final tomorrow = DateUtil.addDays(DateUtil.today(), 1);
                    final target = DateUtil.isSameDay(date, tomorrow) || date.isAfter(tomorrow)
                        ? DateUtil.addDays(date, 1)
                        : tomorrow;
                    await planner.moveOccurrence(instance, target);
                    if (context.mounted) {
                      Navigator.pop(context);
                      showSnack(context, 'Moved to ${DateUtil.relativeLabel(target)}');
                    }
                  },
                  icon: const Icon(Icons.redo_rounded),
                  label: const Text('Postpone'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () async {
                    final d = await pickDate(context, initial: date);
                    if (d == null) return;
                    await planner.moveOccurrence(instance, d);
                    if (context.mounted) {
                      Navigator.pop(context);
                      showSnack(context, 'Moved to ${DateUtil.relativeLabel(d)}');
                    }
                  },
                  icon: const Icon(Icons.event_repeat_rounded),
                  label: const Text('Move'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Divider(),
          if (task.repeats)
            ListTile(
              leading: const Icon(Icons.event_busy_rounded),
              title: const Text('Skip this day'),
              onTap: () async {
                await planner.skipOccurrence(task, date);
                if (context.mounted) {
                  Navigator.pop(context);
                  showSnack(
                    context,
                    'Skipped for ${DateUtil.relativeLabel(date)}',
                    actionLabel: 'Undo',
                    onAction: () => planner.unskipOccurrence(task, date),
                  );
                }
              },
            ),
          ListTile(
            leading: const Icon(Icons.copy_rounded),
            title: const Text('Duplicate'),
            onTap: () async {
              await planner.duplicateTask(task);
              if (context.mounted) {
                Navigator.pop(context);
                showSnack(context, 'Task duplicated');
              }
            },
          ),
          ListTile(
            leading: const Icon(Icons.calendar_month_rounded),
            title: const Text('Add to Google Calendar'),
            onTap: () async {
              final ok = await ShareHelper.openUrl(
                CalendarLinks.googleCalendar(task, onDate: task.repeats ? task.date : date),
              );
              if (!ok && context.mounted) {
                showSnack(context, 'Could not open Google Calendar');
              }
            },
          ),
          ListTile(
            leading: const Icon(Icons.ios_share_rounded),
            title: const Text('Share as calendar file (.ics)'),
            onTap: () => ShareHelper.shareFile(
              fileName: 'palnote-task.ics',
              contents: IcsCodec.encode([task]),
              mimeType: 'text/calendar',
              subject: task.title,
            ),
          ),
          ListTile(
            leading: Icon(Icons.delete_outline_rounded, color: scheme.error),
            title: Text('Delete', style: TextStyle(color: scheme.error)),
            onTap: () async {
              final ok = await confirm(
                context,
                title: 'Delete task?',
                message: task.repeats
                    ? 'This removes every occurrence. Use "Skip this day" to remove just one.'
                    : 'This task will be removed.',
              );
              if (!ok || !context.mounted) return;
              final deleted = await planner.deleteTask(task.id);
              if (!context.mounted) return;
              Navigator.pop(context);
              if (deleted != null) {
                showSnack(
                  context,
                  'Task deleted',
                  actionLabel: 'Undo',
                  onAction: () => planner.restoreTask(deleted),
                );
              }
            },
          ),
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.icon, required this.text, this.color});
  final IconData icon;
  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final c = color ?? scheme.primary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: c),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              text,
              style: TextStyle(color: c, fontWeight: FontWeight.w600, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}
