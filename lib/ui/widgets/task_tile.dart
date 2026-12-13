import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/utils/date_utils.dart';
import '../../data/models/occurrence.dart';
import '../../state/now_controller.dart';
import '../../state/planner_controller.dart';
import '../../state/settings_controller.dart';
import 'common.dart';

/// A task on a day, as a card: check circle, title and one line of detail.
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
    final use24h = context.select<SettingsController, bool>((s) => s.value.use24h);
    final task = instance.task;
    final category = planner.categoryById(task.categoryId);
    final done = instance.done;

    return Semantics(
      label: '${task.title}, ${done ? 'done' : 'not done'}',
      child: SoftCard(
        padding: const EdgeInsets.fromLTRB(6, 6, 14, 6),
        radius: 18,
        color: highlight ? scheme.primaryContainer : null,
        onTap: onTap,
        child: Row(
          children: [
            CheckDot(
              done: done,
              color: category?.color ?? scheme.primary,
              onTap: () => planner.toggleDone(instance),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      task.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontSize: 15,
                        color: done ? scheme.onSurfaceVariant : null,
                        decoration: done ? TextDecoration.lineThrough : null,
                        decorationColor: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 2),
                    TaskMeta(instance: instance, use24h: use24h, showDate: showDate, showTime: true),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One muted line about a task: when, how long or how much is left,
/// checklist progress and category.
class TaskMeta extends StatelessWidget {
  const TaskMeta({
    super.key,
    required this.instance,
    required this.use24h,
    this.showDate = false,
    this.showTime = false,
  });

  final TaskInstance instance;
  final bool use24h;
  final bool showDate;
  final bool showTime;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final planner = context.read<PlannerController>();
    final now = context.watch<NowController>();
    final task = instance.task;
    final category = planner.categoryById(task.categoryId);

    final parts = <InlineSpan>[];
    void add(String text, {Color? color}) {
      if (parts.isNotEmpty) parts.add(const TextSpan(text: '  ·  '));
      parts.add(TextSpan(text: text, style: color == null ? null : TextStyle(color: color)));
    }

    if (showDate) add(DateUtil.relativeLabel(instance.date));
    if (showTime && task.startMinutes != null) {
      add(DateUtil.formatMinutes(task.startMinutes!, use24h: use24h));
    }
    final left = now.remaining(instance);
    final logged = now.logged(task.id, instance.dateKey);
    if (!instance.done && left != null && logged > Duration.zero) {
      add(
        left.isNegative
            ? '${DateUtil.formatDuration(-left.inMinutes)} over'
            : '${DateUtil.formatDuration(left.inMinutes.clamp(1, 1 << 30))} left',
        color: scheme.primary,
      );
    } else if (task.durationMinutes != null && task.durationMinutes! > 0) {
      add(DateUtil.formatDuration(task.durationMinutes!));
    }
    if (task.subtasks.isNotEmpty) {
      add('${planner.subtasksDoneOn(task, instance.date)}/${task.subtasks.length}');
    }
    if (category != null) add(category.name, color: category.color);
    if (parts.isEmpty) return const SizedBox.shrink();
    return Text.rich(
      TextSpan(children: parts),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600),
    );
  }
}

/// The round check used for tasks: a ring in the category colour, filled
/// with a tick once done.
class CheckDot extends StatelessWidget {
  const CheckDot({
    super.key,
    required this.done,
    required this.color,
    required this.onTap,
    this.size = 24,
  });

  final bool done;
  final Color color;
  final VoidCallback onTap;
  final double size;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: done ? 'Mark not done' : 'Mark done',
      onPressed: onTap,
      icon: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: done ? color : Colors.transparent,
          border: Border.all(color: color, width: 2),
        ),
        child: done ? Icon(Icons.check_rounded, size: size * 0.7, color: Colors.white) : null,
      ),
    );
  }
}
