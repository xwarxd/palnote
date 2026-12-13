import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_icons.dart';
import '../../core/utils/date_utils.dart';
import '../../state/focus_controller.dart';
import '../../state/journal_controller.dart';
import '../../state/planner_controller.dart';
import '../widgets/common.dart';

/// Pure calculations behind the insights screen, kept separate for tests.
class InsightsData {
  InsightsData._({
    required this.days,
    required this.done,
    required this.total,
    required this.streak,
    required this.bestWeekday,
    required this.byCategory,
  });

  final List<DateTime> days;
  final List<int> done;
  final List<int> total;

  /// Consecutive days, ending today or yesterday, where every task was done.
  final int streak;
  final int? bestWeekday;

  /// Category id (or null) to completed count in the period.
  final Map<String?, int> byCategory;

  int get doneSum => done.fold(0, (a, b) => a + b);
  int get totalSum => total.fold(0, (a, b) => a + b);
  double get rate => totalSum == 0 ? 0 : doneSum / totalSum;

  static InsightsData compute(PlannerController planner, {int days = 7, DateTime? today}) {
    final end = DateUtil.dateOnly(today ?? DateTime.now());
    final range = List.generate(days, (i) => DateUtil.addDays(end, i - days + 1));
    final done = <int>[];
    final total = <int>[];
    final byCategory = <String?, int>{};
    final perWeekday = <int, int>{};
    for (final d in range) {
      final list = planner.instancesFor(d);
      final finished = list.where((i) => i.done).toList();
      done.add(finished.length);
      total.add(list.length);
      for (final i in finished) {
        byCategory[i.task.categoryId] = (byCategory[i.task.categoryId] ?? 0) + 1;
      }
      perWeekday[d.weekday] = (perWeekday[d.weekday] ?? 0) + finished.length;
    }
    int? best;
    var bestCount = 0;
    perWeekday.forEach((wd, c) {
      if (c > bestCount) {
        bestCount = c;
        best = wd;
      }
    });

    var streak = 0;
    var day = end;
    if (!planner.progressFor(day).complete) day = DateUtil.addDays(day, -1);
    for (var i = 0; i < 3650; i++) {
      if (!planner.progressFor(day).complete) break;
      streak++;
      day = DateUtil.addDays(day, -1);
    }

    return InsightsData._(
      days: range,
      done: done,
      total: total,
      streak: streak,
      bestWeekday: best,
      byCategory: byCategory,
    );
  }
}

class InsightsScreen extends StatefulWidget {
  const InsightsScreen({super.key});

  @override
  State<InsightsScreen> createState() => _InsightsScreenState();
}

class _InsightsScreenState extends State<InsightsScreen> {
  int _days = 7;

  @override
  Widget build(BuildContext context) {
    final planner = context.watch<PlannerController>();
    final journal = context.watch<JournalController>();
    final focus = context.watch<FocusController>();
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final data = InsightsData.compute(planner, days: _days);
    final avgMood = journal.averageMood(days: _days);
    final focusSessions = data.days.fold<int>(0, (sum, d) => sum + focus.sessionsOn(d));

    final labels = _days == 7
        ? data.days.map((d) => DateUtil.weekdayLetter(d.weekday)).toList()
        : data.days.map((d) => d.day % 5 == 0 ? '${d.day}' : '').toList();

    final categoryEntries = data.byCategory.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final maxCat = categoryEntries.isEmpty ? 1 : categoryEntries.first.value;

    return Scaffold(
      appBar: AppBar(title: const Text('Insights')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          SegmentedButton<int>(
            segments: const [
              ButtonSegment(value: 7, label: Text('7 days')),
              ButtonSegment(value: 30, label: Text('30 days')),
            ],
            selected: {_days},
            onSelectionChanged: (s) => setState(() => _days = s.first),
          ),
          const SizedBox(height: 16),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: _Metric(
                    icon: Icons.task_alt_rounded,
                    color: scheme.primary,
                    value: '${(data.rate * 100).round()}%',
                    label: 'Completed (${data.doneSum}/${data.totalSum})',
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _Metric(
                    icon: Icons.local_fire_department_rounded,
                    color: const Color(0xFFEF6C3A),
                    value: '${data.streak}',
                    label: 'Perfect-day streak',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: _Metric(
                    icon: Icons.timer_outlined,
                    color: const Color(0xFF7C6CF2),
                    value: '$focusSessions',
                    label: 'Focus sessions',
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _Metric(
                    icon: Icons.mood_rounded,
                    color: const Color(0xFF2EAD6B),
                    value: avgMood == null ? '-' : avgMood.toStringAsFixed(1),
                    label: 'Average mood (of 5)',
                  ),
                ),
              ],
            ),
          ),
          const SectionHeader('Tasks completed', padding: EdgeInsets.fromLTRB(4, 20, 4, 8)),
          SoftCard(
            child: MiniBarChart(
              values: data.done.map((e) => e.toDouble()).toList(),
              labels: labels,
              valueLabel: _days == 7 ? (v) => v.toInt().toString() : null,
            ),
          ),
          if (data.bestWeekday != null) ...[
            const SizedBox(height: 12),
            SoftCard(
              child: Row(
                children: [
                  Icon(Icons.emoji_events_rounded, color: scheme.primary),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Your most productive day was ${_weekdayName(data.bestWeekday!)}.',
                      style: theme.textTheme.bodyMedium,
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SectionHeader('By category', padding: EdgeInsets.fromLTRB(4, 20, 4, 8)),
          SoftCard(
            child: categoryEntries.isEmpty
                ? Text(
                    'Complete some tasks to see where your time goes.',
                    style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                  )
                : Column(
                    children: [
                      for (final e in categoryEntries)
                        Builder(
                          builder: (context) {
                            final c = planner.categoryById(e.key);
                            final color = c?.color ?? scheme.outline;
                            return Padding(
                              padding: const EdgeInsets.symmetric(vertical: 6),
                              child: Row(
                                children: [
                                  Icon(AppIcons.of(c?.iconKey), color: color, size: 20),
                                  const SizedBox(width: 10),
                                  SizedBox(
                                    width: 90,
                                    child: Text(c?.name ?? 'No category', overflow: TextOverflow.ellipsis),
                                  ),
                                  Expanded(
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(6),
                                      child: LinearProgressIndicator(
                                        value: e.value / maxCat,
                                        minHeight: 10,
                                        color: color,
                                        backgroundColor: color.withValues(alpha: 0.15),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Text('${e.value}', style: theme.textTheme.labelLarge),
                                ],
                              ),
                            );
                          },
                        ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  static String _weekdayName(int wd) => const [
    'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday',
  ][wd - 1];
}

class _Metric extends StatelessWidget {
  const _Metric({
    required this.icon,
    required this.color,
    required this.value,
    required this.label,
  });

  final IconData icon;
  final Color color;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SoftCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color),
          const SizedBox(height: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(value, style: theme.textTheme.titleLarge),
              Text(
                label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
