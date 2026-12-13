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
import 'task_details_sheet.dart';
import 'task_editor_screen.dart';

/// Month view with each day's load, plus that day's agenda.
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
    final gridStart = DateUtil.startOfWeek(first, firstWeekday: settings.firstWeekday);
    final cells = DateUtil.daysBetween(gridStart, first) +
        DateUtil.daysInMonth(_month.year, _month.month);
    final weeks = (cells / 7).ceil();
    final visibleDays = List.generate(weeks * 7, (i) => DateUtil.addDays(gridStart, i));
    final agenda = planner.instancesFor(_selected);
    final entry = journal.entryFor(_selected);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Calendar'),
        actions: [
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
            child: Card(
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
                          for (final wd in DateUtil.orderedWeekdays(settings.firstWeekday))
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
                  onPressed: () => TaskEditorScreen.open(context, date: _selected),
                ),
              ],
            ),
          ),
          if (agenda.isEmpty && entry == null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              child: Text(
                'Nothing on this day.',
                style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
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
                    Text(entry?.emoji ?? '📝', style: const TextStyle(fontSize: 24)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        entry == null
                            ? 'Write a journal entry for this day'
                            : (entry.title.isNotEmpty
                                  ? entry.title
                                  : (entry.content.isEmpty ? 'Journal entry' : entry.content)),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Icon(Icons.chevron_right_rounded, color: scheme.onSurfaceVariant),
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
    required this.mood,
    required this.onTap,
  });

  final DateTime day;
  final bool inMonth;
  final bool selected;
  final bool isToday;
  final DayProgress progress;
  final String? mood;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final fg = selected
        ? Colors.white
        : (!inMonth
              ? scheme.onSurfaceVariant.withValues(alpha: 0.45)
              : (isToday ? scheme.primary : scheme.onSurface));
    return Padding(
      padding: const EdgeInsets.all(2),
      child: Material(
        color: selected ? scheme.primary : Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Container(
            decoration: isToday && !selected
                ? BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: scheme.primary.withValues(alpha: 0.6)),
                  )
                : null,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  '${day.day}',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: isToday || selected ? FontWeight.w800 : FontWeight.w500,
                    color: fg,
                  ),
                ),
                const SizedBox(height: 3),
                SizedBox(
                  height: 14,
                  child: mood != null
                      ? Text(mood!, style: const TextStyle(fontSize: 11))
                      : (progress.total > 0
                            ? Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  for (var i = 0; i < progress.total.clamp(0, 3); i++)
                                    Container(
                                      width: 5,
                                      height: 5,
                                      margin: const EdgeInsets.symmetric(horizontal: 1),
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: selected
                                            ? Colors.white
                                            : (i < progress.done
                                                  ? const Color(0xFF2EAD6B)
                                                  : scheme.primary.withValues(alpha: inMonth ? 1 : 0.4)),
                                      ),
                                    ),
                                ],
                              )
                            : null),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
