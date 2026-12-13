import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/utils/date_utils.dart';
import '../../state/journal_controller.dart';
import '../../state/planner_controller.dart';
import '../../state/settings_controller.dart';
import '../home_shell.dart';
import '../widgets/common.dart';
import '../widgets/task_tile.dart';
import 'journal_screen.dart';
import 'routines_screen.dart';
import 'task_details_sheet.dart';
import 'task_editor_screen.dart';

/// Plan: the month, with how past days went and which days have plans of
/// their own, plus the selected day's agenda and the routines.
class CalendarScreen extends StatefulWidget {
  const CalendarScreen({super.key});

  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen> {
  late DateTime _month;
  late DateTime _selected;

  @override
  void initState() {
    super.initState();
    _selected = DateUtil.today();
    _month = DateTime(_selected.year, _selected.month);
  }

  void _shiftMonth(int delta) =>
      setState(() => _month = DateTime(_month.year, _month.month + delta));

  @override
  Widget build(BuildContext context) {
    final planner = context.watch<PlannerController>();
    final journal = context.watch<JournalController>();
    final settings = context.watch<SettingsController>().value;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final today = DateUtil.today();

    final first = DateTime(_month.year, _month.month);
    final gridStart = DateUtil.startOfWeek(
      first,
      firstWeekday: settings.firstWeekday,
    );
    final cells =
        DateUtil.daysBetween(gridStart, first) +
        DateUtil.daysInMonth(_month.year, _month.month);
    final weeks = (cells / 7).ceil();
    final visibleDays = List.generate(
      weeks * 7,
      (i) => DateUtil.addDays(gridStart, i),
    );
    final agenda = planner.instancesFor(_selected);
    final entry = journal.entryFor(_selected);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Plan'),
        actions: [
          IconButton(
            tooltip: 'Routines',
            icon: const Icon(Icons.view_agenda_outlined),
            onPressed: () => Navigator.of(
              context,
            ).push(MaterialPageRoute(builder: (_) => const RoutinesScreen())),
          ),
          TextButton(
            onPressed: () => setState(() {
              _selected = today;
              _month = DateTime(today.year, today.month);
            }),
            child: const Text('Today'),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 110),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: SoftCard(
              padding: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 8, 8, 12),
                child: GestureDetector(
                  onHorizontalDragEnd: (d) {
                    final v = d.primaryVelocity ?? 0;
                    if (v < -200) _shiftMonth(1);
                    if (v > 200) _shiftMonth(-1);
                  },
                  child: Column(
                    children: [
                      Row(
                        children: [
                          IconButton(
                            tooltip: 'Previous month',
                            icon: const Icon(Icons.chevron_left_rounded),
                            onPressed: () => _shiftMonth(-1),
                          ),
                          Expanded(
                            child: Text(
                              DateFormat('MMMM yyyy').format(_month),
                              textAlign: TextAlign.center,
                              style: theme.textTheme.titleMedium,
                            ),
                          ),
                          IconButton(
                            tooltip: 'Next month',
                            icon: const Icon(Icons.chevron_right_rounded),
                            onPressed: () => _shiftMonth(1),
                          ),
                        ],
                      ),
                      Row(
                        children: [
                          for (final wd in DateUtil.orderedWeekdays(
                            settings.firstWeekday,
                          ))
                            Expanded(
                              child: Center(
                                child: Text(
                                  DateUtil.weekdayShort(wd).substring(0, 2),
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      GridView.count(
                        crossAxisCount: 7,
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        childAspectRatio: 0.86,
                        children: [
                          for (final d in visibleDays)
                            _DayCell(
                              day: d,
                              inMonth: d.month == _month.month,
                              selected: DateUtil.isSameDay(d, _selected),
                              isToday: DateUtil.isSameDay(d, today),
                              progress: planner.progressFor(d),
                              oneOffs: planner
                                  .instancesFor(d)
                                  .where((i) => !i.task.repeats)
                                  .length,
                              past: !d.isAfter(today),
                              mood: journal.entryFor(d)?.emoji,
                              onTap: () => setState(() {
                                _selected = d;
                                if (d.month != _month.month) {
                                  _month = DateTime(d.year, d.month);
                                }
                              }),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          SectionHeader(
            DateFormat('EEEE, d MMMM').format(_selected),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: 'Open in planner',
                  icon: const Icon(Icons.open_in_new_rounded, size: 20),
                  onPressed: () {
                    planner.selectDate(_selected);
                    context.read<ShellNavigation>().go(ShellTab.today);
                  },
                ),
                IconButton(
                  tooltip: 'Add task on this day',
                  icon: const Icon(Icons.add_circle_outline_rounded, size: 22),
                  onPressed: () =>
                      TaskEditorScreen.open(context, date: _selected),
                ),
              ],
            ),
          ),
          if (agenda.isEmpty && entry == null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              child: Text(
                'Nothing planned',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
          for (final i in agenda)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: TaskTile(
                instance: i,
                onTap: () => TaskDetailsSheet.show(context, i),
              ),
            ),
          if (entry != null || !_selected.isAfter(today))
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: SoftCard(
                onTap: () => JournalEditorScreen.open(context, _selected),
                child: Row(
                  children: [
                    Text(
                      entry?.emoji ?? '📝',
                      style: const TextStyle(fontSize: 24),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        entry == null
                            ? 'Write about this day'
                            : (entry.title.isNotEmpty
                                  ? entry.title
                                  : (entry.content.isEmpty
                                        ? 'Diary entry'
                                        : entry.content)),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Icon(
                      Icons.chevron_right_rounded,
                      color: scheme.onSurfaceVariant,
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.day,
    required this.inMonth,
    required this.selected,
    required this.isToday,
    required this.progress,
    required this.oneOffs,
    required this.past,
    required this.mood,
    required this.onTap,
  });

  final DateTime day;
  final bool inMonth;
  final bool selected;
  final bool isToday;
  final DayProgress progress;

  /// One-off tasks: what makes this day different from the usual routine.
  final int oneOffs;
  final bool past;
  final String? mood;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    const green = Color(0xFF2EAD6B);
    final fg = selected
        ? scheme.surface
        : (!inMonth
              ? scheme.onSurfaceVariant.withValues(alpha: 0.4)
              : (isToday ? scheme.primary : scheme.onSurface));
    final showRing = past && inMonth && progress.total > 0 && !selected;
    return Semantics(
      button: true,
      selected: selected,
      label: DateFormat('EEEE d MMMM').format(day),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 36,
                height: 36,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    if (selected)
                      Container(
                        decoration: BoxDecoration(
                          color: scheme.onSurface,
                          shape: BoxShape.circle,
                        ),
                      )
                    else if (isToday)
                      Container(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: scheme.primary, width: 1.6),
                        ),
                      ),
                    if (showRing && !isToday)
                      ProgressRing(
                        value: progress.ratio,
                        size: 36,
                        stroke: 2.5,
                        color: progress.complete ? green : scheme.primary,
                        trackColor: scheme.outlineVariant,
                      ),
                    Text(
                      '${day.day}',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: isToday || selected
                            ? FontWeight.w800
                            : FontWeight.w600,
                        color: fg,
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(
                height: 14,
                child: mood != null
                    ? Text(mood!, style: const TextStyle(fontSize: 10))
                    : (oneOffs > 0 && inMonth
                          ? Center(
                              child: Container(
                                width: 5,
                                height: 5,
                                decoration: BoxDecoration(
                                  color: scheme.primary,
                                  shape: BoxShape.circle,
                                ),
                              ),
                            )
                          : null),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
