import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_icons.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/date_utils.dart';
import '../../data/models/occurrence.dart';
import '../../data/models/task_item.dart';
import '../../state/planner_controller.dart';
import '../../state/settings_controller.dart';

/// A task on a day: check circle, title, time and small status icons.
class TaskTile extends StatelessWidget {
  const TaskTile({
    super.key,
    required this.instance,
    required this.onTap,
    this.showDate = false,
    this.highlight = false,
  });

  final TaskInstance instance;
  final VoidCallback onTap;
  final bool showDate;

  /// Marks the task that is happening now.
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final planner = context.read<PlannerController>();
    final use24h = context.select<SettingsController, bool>(
      (s) => s.value.use24h,
    );
    final task = instance.task;
    final category = planner.categoryById(task.categoryId);
    final accent = category?.color ?? scheme.primary;
    final done = instance.done;

    final meta = <Widget>[];
    void addMeta(IconData icon, String text, {Color? color}) {
      meta.add(
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: color ?? scheme.onSurfaceVariant),
            const SizedBox(width: 3),
            Flexible(
              child: Text(
                text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: color ?? scheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      );
    }

    if (showDate) {
      addMeta(Icons.event_rounded, DateUtil.relativeLabel(instance.date));
    }
    if (task.startMinutes != null) {
      final start = DateUtil.formatMinutes(task.startMinutes!, use24h: use24h);
      final text = task.durationMinutes != null && task.durationMinutes! > 0
          ? '$start · ${DateUtil.formatDuration(task.durationMinutes!)}'
          : start;
      addMeta(Icons.schedule_rounded, text);
    } else {
      addMeta(Icons.wb_twilight_rounded, 'Anytime');
    }
    if (task.subtasks.isNotEmpty) {
      final d = planner.subtasksDoneOn(task, instance.date);
      addMeta(Icons.checklist_rounded, '$d/${task.subtasks.length}');
    }
    if (category != null) {
      addMeta(AppIcons.of(category.iconKey), category.name, color: accent);
    }

    return Semantics(
      label: '${task.title}, ${done ? 'done' : 'not done'}',
      child: Card(
        clipBehavior: Clip.antiAlias,
        color: highlight
            ? Color.alphaBlend(scheme.primary.withValues(alpha: 0.07), scheme.surface)
            : null,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(
            color: highlight ? scheme.primary.withValues(alpha: 0.6) : scheme.outlineVariant,
            width: highlight ? 1.4 : 1,
          ),
        ),
        child: InkWell(
          onTap: onTap,
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(width: 5, color: accent.withValues(alpha: done ? 0.35 : 1)),
                _CheckButton(
                  done: done,
                  color: accent,
                  onPressed: () => planner.toggleDone(instance),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(0, 12, 8, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        AnimatedDefaultTextStyle(
                          duration: const Duration(milliseconds: 200),
                          style: theme.textTheme.titleSmall!.copyWith(
                            fontWeight: FontWeight.w600,
                            fontSize: 15,
                            decoration: done ? TextDecoration.lineThrough : null,
                            color: done ? scheme.onSurfaceVariant : scheme.onSurface,
                          ),
                          child: Text(
                            task.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Wrap(spacing: 10, runSpacing: 4, children: meta),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (task.priority > 0)
                        Icon(
                          Icons.flag_rounded,
                          size: 18,
                          color: AppTheme.priorityColor(task.priority),
                        ),
                      if (task.hasReminder)
                        Icon(
                          task.alarmStyle == AlarmStyle.alarm
                              ? Icons.alarm_rounded
                              : Icons.notifications_active_outlined,
                          size: 17,
                          color: scheme.onSurfaceVariant,
                        ),
                      if (task.repeats)
                        Icon(
                          Icons.repeat_rounded,
                          size: 17,
                          color: scheme.onSurfaceVariant,
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CheckButton extends StatelessWidget {
  const _CheckButton({
    required this.done,
    required this.color,
    required this.onPressed,
  });

  final bool done;
  final Color color;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: done ? 'Mark as not done' : 'Mark as done',
      onPressed: onPressed,
      icon: AnimatedSwitcher(
        duration: const Duration(milliseconds: 220),
        transitionBuilder: (child, anim) =>
            ScaleTransition(scale: anim, child: child),
        child: done
            ? Icon(Icons.check_circle_rounded, key: const ValueKey(1), color: color, size: 28)
            : Icon(
                Icons.radio_button_unchecked_rounded,
                key: const ValueKey(0),
                color: color.withValues(alpha: 0.8),
                size: 28,
              ),
      ),
    );
  }
}
