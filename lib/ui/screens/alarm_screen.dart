import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/date_utils.dart';
import '../../state/planner_controller.dart';
import '../../state/settings_controller.dart';

/// Full-screen view shown when a reminder or alarm opens the app.
class AlarmScreen extends StatelessWidget {
  const AlarmScreen({super.key, required this.taskId, required this.date});

  final String taskId;
  final DateTime date;

  @override
  Widget build(BuildContext context) {
    final planner = context.watch<PlannerController>();
    final settings = context.watch<SettingsController>().value;
    final task = planner.taskById(taskId);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final now = DateTime.now();

    if (task == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('This task was deleted.')),
      );
    }

    return Scaffold(
      body: Container(
        decoration: BoxDecoration(gradient: AppTheme.heroGradient(scheme)),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              children: [
                const Spacer(),
                const Icon(Icons.alarm_rounded, size: 64, color: Colors.white),
                const SizedBox(height: 16),
                Text(
                  DateFormat(settings.use24h ? 'HH:mm' : 'h:mm a').format(now),
                  style: theme.textTheme.displayLarge?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 24),
                Text(
                  task.title,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineMedium?.copyWith(color: Colors.white),
                ),
                if (task.startMinutes != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Starts at ${DateUtil.formatMinutes(task.startMinutes!, use24h: settings.use24h)}'
                    '${task.durationMinutes != null ? ' · ${DateUtil.formatDuration(task.durationMinutes!)}' : ''}',
                    style: theme.textTheme.titleMedium?.copyWith(color: Colors.white70),
                  ),
                ],
                if (task.notes.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Text(
                    task.notes,
                    textAlign: TextAlign.center,
                    maxLines: 4,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyLarge?.copyWith(color: Colors.white),
                  ),
                ],
                const Spacer(),
                SizedBox(
                  width: double.infinity,
                  height: 58,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: scheme.primary,
                    ),
                    onPressed: () async {
                      await planner.setDone(task, date, true);
                      if (context.mounted) Navigator.of(context).maybePop();
                    },
                    icon: const Icon(Icons.check_rounded),
                    label: const Text('Mark as done', style: TextStyle(fontSize: 17)),
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  height: 58,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: const BorderSide(color: Colors.white70),
                    ),
                    onPressed: () async {
                      await planner.snooze(task, date, settings.snoozeMinutes);
                      if (context.mounted) Navigator.of(context).maybePop();
                    },
                    icon: const Icon(Icons.snooze_rounded),
                    label: Text(
                      'Snooze ${settings.snoozeMinutes} min',
                      style: const TextStyle(fontSize: 17),
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () => Navigator.of(context).maybePop(),
                  child: const Text('Dismiss', style: TextStyle(color: Colors.white)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
