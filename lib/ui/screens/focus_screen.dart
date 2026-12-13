import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../state/focus_controller.dart';
import '../../state/planner_controller.dart';
import '../../state/settings_controller.dart';
import '../widgets/common.dart';

/// Pomodoro-style focus timer.
class FocusScreen extends StatelessWidget {
  const FocusScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final focus = context.watch<FocusController>();
    final settings = context.watch<SettingsController>();
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final r = focus.remaining;
    final mm = r.inMinutes.toString().padLeft(2, '0');
    final ss = (r.inSeconds % 60).toString().padLeft(2, '0');

    return Scaffold(
      appBar: AppBar(
        title: const Text('Focus timer'),
        actions: [
          IconButton(
            tooltip: 'Timer lengths',
            icon: const Icon(Icons.tune_rounded),
            onPressed: () => _lengths(context, settings, focus),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          SegmentedButton<FocusPhase>(
            segments: [
              for (final p in FocusPhase.values) ButtonSegment(value: p, label: Text(p.label)),
            ],
            selected: {focus.phase},
            onSelectionChanged: (s) => focus.selectPhase(s.first),
          ),
          const SizedBox(height: 28),
          Center(
            child: Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: AppTheme.heroGradient(scheme),
                boxShadow: [
                  BoxShadow(
                    color: scheme.primary.withValues(alpha: 0.3),
                    blurRadius: 30,
                    offset: const Offset(0, 12),
                  ),
                ],
              ),
              child: ProgressRing(
                value: focus.progress,
                size: 240,
                stroke: 12,
                color: Colors.white,
                trackColor: Colors.white.withValues(alpha: 0.25),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '$mm:$ss',
                      style: theme.textTheme.displayMedium?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    Text(
                      focus.phase.label,
                      style: theme.textTheme.titleMedium?.copyWith(color: Colors.white70),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 28),
          if (focus.label.isNotEmpty)
            Center(
              child: Chip(
                avatar: const Icon(Icons.track_changes_rounded, size: 18),
                label: Text('Working on: ${focus.label}'),
                onDeleted: () {
                  focus.label = '';
                  focus.refreshLength();
                },
              ),
            ),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton.filledTonal(
                tooltip: 'Reset',
                iconSize: 28,
                onPressed: focus.reset,
                icon: const Icon(Icons.replay_rounded),
              ),
              const SizedBox(width: 20),
              SizedBox(
                width: 84,
                height: 84,
                child: FilledButton(
                  style: FilledButton.styleFrom(shape: const CircleBorder(), padding: EdgeInsets.zero),
                  onPressed: focus.running ? focus.pause : focus.start,
                  child: Icon(
                    focus.running ? Icons.pause_rounded : Icons.play_arrow_rounded,
                    size: 44,
                  ),
                ),
              ),
              const SizedBox(width: 20),
              IconButton.filledTonal(
                tooltip: 'Skip to next',
                iconSize: 28,
                onPressed: focus.skip,
                icon: const Icon(Icons.skip_next_rounded),
              ),
            ],
          ),
          const SizedBox(height: 28),
          Row(
            children: [
              Expanded(
                child: SoftCard(
                  child: Column(
                    children: [
                      Text('${focus.sessionsToday}', style: theme.textTheme.headlineSmall),
                      Text('Sessions today', style: theme.textTheme.bodySmall),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: SoftCard(
                  child: Column(
                    children: [
                      Text('${focus.minutesToday}', style: theme.textTheme.headlineSmall),
                      Text('Minutes focused', style: theme.textTheme.bodySmall),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () => _pickTask(context, focus),
            icon: const Icon(Icons.task_alt_rounded),
            label: const Text('Focus on a task from today'),
          ),
          const SizedBox(height: 8),
          Text(
            'You will get a notification when the timer ends, even if PalNote is closed.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }

  Future<void> _pickTask(BuildContext context, FocusController focus) async {
    final planner = context.read<PlannerController>();
    final tasks = planner.instancesFor(DateTime.now()).where((i) => !i.done).toList();
    if (tasks.isEmpty) {
      showSnack(context, 'No open tasks today');
      return;
    }
    final picked = await showModalBottomSheet<String>(
      context: context,
      builder: (sheet) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final t in tasks)
              ListTile(
                leading: const Icon(Icons.radio_button_unchecked_rounded),
                title: Text(t.task.title),
                onTap: () => Navigator.pop(sheet, t.task.title),
              ),
          ],
        ),
      ),
    );
    if (picked != null) {
      focus.label = picked;
      focus.refreshLength();
    }
  }

  Future<void> _lengths(
    BuildContext context,
    SettingsController settings,
    FocusController focus,
  ) async {
    await showModalBottomSheet<void>(
      context: context,
      builder: (sheet) => StatefulBuilder(
        builder: (sheet, setSheet) {
          final s = settings.value;
          Widget row(String label, int value, int min, int max, void Function(int) set) => ListTile(
            title: Text(label),
            subtitle: Slider(
              value: value.toDouble(),
              min: min.toDouble(),
              max: max.toDouble(),
              divisions: max - min,
              label: '$value min',
              onChanged: (v) {
                set(v.round());
                setSheet(() {});
              },
            ),
            trailing: Text('$value min'),
          );
          return SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                row('Focus', s.focusMinutes, 5, 90, (v) {
                  settings.update((x) => x.copyWith(focusMinutes: v));
                  focus.refreshLength();
                }),
                row('Short break', s.shortBreakMinutes, 1, 30, (v) {
                  settings.update((x) => x.copyWith(shortBreakMinutes: v));
                  focus.refreshLength();
                }),
                row('Long break', s.longBreakMinutes, 5, 60, (v) {
                  settings.update((x) => x.copyWith(longBreakMinutes: v));
                  focus.refreshLength();
                }),
                const SizedBox(height: 12),
              ],
            ),
          );
        },
      ),
    );
  }
}
