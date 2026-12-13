import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_icons.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/date_utils.dart';
import '../../data/models/occurrence.dart';
import '../../state/planner_controller.dart';
import '../../state/routines_controller.dart';
import '../../state/settings_controller.dart';
import '../widgets/common.dart';
import '../widgets/task_tile.dart';
import 'apply_routine_sheet.dart';
import 'quick_add_sheet.dart';
import 'search_screen.dart';
import 'task_details_sheet.dart';
import 'task_editor_screen.dart';

/// The day planner: a week strip, the day's progress and its tasks.
class TodayScreen extends StatefulWidget {
  const TodayScreen({super.key});

  @override
  State<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends State<TodayScreen> {
  Timer? _clock;
  String? _categoryFilter;

  @override
  void initState() {
    super.initState();
    // Refresh "up next" and the current-task highlight every minute.
    _clock = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _clock?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final planner = context.watch<PlannerController>();
    final settings = context.watch<SettingsController>().value;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final day = planner.selectedDate;
    final isToday = DateUtil.isSameDay(day, DateTime.now());
    final all = planner.instancesFor(day, categoryId: _categoryFilter);
    final visible = settings.showCompleted ? all : all.where((i) => !i.done).toList();
    final anytime = visible.where((i) => i.task.startMinutes == null).toList();
    final timed = visible.where((i) => i.task.startMinutes != null).toList();
    final overdue = isToday ? planner.overdue() : const <TaskInstance>[];
    final progress = planner.progressFor(day);
    final now = DateTime.now();

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 8, 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            settings.userName.trim().isEmpty
                                ? DateUtil.greeting()
                                : '${DateUtil.greeting()}, ${settings.userName.trim()}',
                            style: theme.textTheme.bodyLarge?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                          Text(
                            DateFormat('EEEE, d MMMM').format(day),
                            style: theme.textTheme.headlineSmall,
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Search',
                      icon: const Icon(Icons.search_rounded),
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const SearchScreen()),
                      ),
                    ),
                    _DayMenu(day: day),
                  ],
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: WeekStrip(
                selected: day,
                firstWeekday: settings.firstWeekday,
                onSelected: planner.selectDate,
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                child: _ProgressCard(
                  progress: progress,
                  isToday: isToday,
                  upNext: isToday ? planner.upNext() : null,
                  use24h: settings.use24h,
                ),
              ),
            ),
            if (planner.categories.isNotEmpty)
              SliverToBoxAdapter(
                child: SizedBox(
                  height: 52,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: const Text('All'),
                          selected: _categoryFilter == null,
                          onSelected: (_) => setState(() => _categoryFilter = null),
                        ),
                      ),
                      for (final c in planner.categories)
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            avatar: Icon(AppIcons.of(c.iconKey), size: 16, color: c.color),
                            label: Text(c.name),
                            selected: _categoryFilter == c.id,
                            onSelected: (sel) =>
                                setState(() => _categoryFilter = sel ? c.id : null),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            if (overdue.isNotEmpty) ...[
              SliverToBoxAdapter(
                child: SectionHeader(
                  'Overdue · ${overdue.length}',
                  trailing: TextButton(
                    onPressed: () async {
                      for (final i in overdue) {
                        await planner.moveOccurrence(i, DateUtil.today());
                      }
                      if (context.mounted) showSnack(context, 'Moved to today');
                    },
                    child: const Text('Move all to today'),
                  ),
                ),
              ),
              _taskList(overdue, showDate: true),
            ],
            if (all.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: EmptyState(
                  icon: Icons.wb_sunny_outlined,
                  title: _categoryFilter == null
                      ? 'Nothing planned for ${DateUtil.relativeLabel(day).toLowerCase()}'
                      : 'No tasks in this category',
                  message: 'Add a task, or apply a routine to plan the whole day at once.',
                  action: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    alignment: WrapAlignment.center,
                    children: [
                      FilledButton.icon(
                        onPressed: () => TaskEditorScreen.open(context, date: day),
                        icon: const Icon(Icons.add_rounded),
                        label: const Text('Add task'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => ApplyRoutineSheet.show(context, initialDate: day),
                        icon: const Icon(Icons.view_agenda_outlined),
                        label: const Text('Use a routine'),
                      ),
                    ],
                  ),
                ),
              )
            else ...[
              if (anytime.isNotEmpty) ...[
                const SliverToBoxAdapter(child: SectionHeader('Anytime')),
                _taskList(anytime),
              ],
              if (timed.isNotEmpty) ...[
                const SliverToBoxAdapter(child: SectionHeader('Schedule')),
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  sliver: SliverList.builder(
                    itemCount: timed.length,
                    itemBuilder: (context, i) {
                      final inst = timed[i];
                      final happeningNow = isToday &&
                          !inst.done &&
                          inst.start != null &&
                          !now.isBefore(inst.start!) &&
                          now.isBefore(inst.end!.isAfter(inst.start!)
                              ? inst.end!
                              : inst.start!.add(const Duration(minutes: 15)));
                      return _TimelineRow(
                        instance: inst,
                        use24h: settings.use24h,
                        isFirst: i == 0,
                        isLast: i == timed.length - 1,
                        happeningNow: happeningNow,
                      );
                    },
                  ),
                ),
              ],
              if (!settings.showCompleted && all.any((i) => i.done))
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      '${all.where((i) => i.done).length} completed tasks hidden',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ),
                ),
            ],
            const SliverToBoxAdapter(child: SizedBox(height: 110)),
          ],
        ),
      ),
      floatingActionButton: GestureDetector(
        onLongPress: () => TaskEditorScreen.open(context, date: day),
        child: FloatingActionButton.extended(
          heroTag: 'today-fab',
          onPressed: () => QuickAddSheet.show(context, day),
          icon: const Icon(Icons.add_rounded),
          label: const Text('Add task'),
        ),
      ),
    );
  }

  Widget _taskList(List<TaskInstance> list, {bool showDate = false}) {
    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      sliver: SliverList.separated(
        itemCount: list.length,
        separatorBuilder: (_, _) => const SizedBox(height: 8),
        itemBuilder: (context, i) => _Swipeable(
          instance: list[i],
          child: TaskTile(
            instance: list[i],
            showDate: showDate,
            onTap: () => TaskDetailsSheet.show(context, list[i]),
          ),
        ),
      ),
    );
  }
}

/// Swipe right to complete, left to postpone to tomorrow.
class _Swipeable extends StatelessWidget {
  const _Swipeable({required this.instance, required this.child});
  final TaskInstance instance;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final planner = context.read<PlannerController>();
    return Dismissible(
      key: ValueKey('swipe-${instance.task.id}-${instance.dateKey}-${instance.done}'),
      background: _swipeBg(
        scheme.primary,
        Icons.check_rounded,
        instance.done ? 'Undo' : 'Done',
        Alignment.centerLeft,
      ),
      secondaryBackground: _swipeBg(
        const Color(0xFFF2A100),
        Icons.redo_rounded,
        'Tomorrow',
        Alignment.centerRight,
      ),
      confirmDismiss: (direction) async {
        if (direction == DismissDirection.startToEnd) {
          await planner.toggleDone(instance);
        } else {
          final target = DateUtil.addDays(
            instance.date.isBefore(DateUtil.today()) ? DateUtil.today() : instance.date,
            1,
          );
          await planner.moveOccurrence(instance, target);
          if (context.mounted) {
            showSnack(context, '"${instance.task.title}" moved to ${DateUtil.relativeLabel(target)}');
          }
        }
        return false;
      },
      child: child,
    );
  }

  Widget _swipeBg(Color color, IconData icon, String label, Alignment align) {
    return Container(
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(18),
      ),
      alignment: align,
      padding: const EdgeInsets.symmetric(horizontal: 22),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: Colors.white),
          const SizedBox(width: 8),
          Text(label, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}

class _TimelineRow extends StatelessWidget {
  const _TimelineRow({
    required this.instance,
    required this.use24h,
    required this.isFirst,
    required this.isLast,
    required this.happeningNow,
  });

  final TaskInstance instance;
  final bool use24h;
  final bool isFirst;
  final bool isLast;
  final bool happeningNow;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final start = instance.task.startMinutes!;
    final label = DateUtil.formatMinutes(start, use24h: use24h);
    final parts = label.split(' ');
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 52,
            child: Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Column(
                children: [
                  Text(
                    parts.first,
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: happeningNow ? scheme.primary : scheme.onSurface,
                    ),
                  ),
                  if (parts.length > 1)
                    Text(
                      parts[1],
                      style: theme.textTheme.labelSmall?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                ],
              ),
            ),
          ),
          SizedBox(
            width: 18,
            child: Column(
              children: [
                Container(
                  width: 2,
                  height: 20,
                  color: isFirst ? Colors.transparent : scheme.outlineVariant,
                ),
                Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: instance.done || happeningNow ? scheme.primary : scheme.surface,
                    border: Border.all(color: scheme.primary, width: 2),
                  ),
                ),
                Expanded(
                  child: Container(
                    width: 2,
                    color: isLast ? Colors.transparent : scheme.outlineVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _Swipeable(
                instance: instance,
                child: TaskTile(
                  instance: instance,
                  highlight: happeningNow,
                  onTap: () => TaskDetailsSheet.show(context, instance),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ProgressCard extends StatelessWidget {
  const _ProgressCard({
    required this.progress,
    required this.isToday,
    required this.upNext,
    required this.use24h,
  });

  final DayProgress progress;
  final bool isToday;
  final TaskInstance? upNext;
  final bool use24h;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final pct = (progress.ratio * 100).round();
    final String headline;
    if (progress.total == 0) {
      headline = 'A fresh, open day';
    } else if (progress.complete) {
      headline = 'All done. Great work!';
    } else {
      headline = '${progress.total - progress.done} of ${progress.total} tasks left';
    }
    String sub;
    if (upNext != null) {
      final t = DateUtil.formatMinutes(upNext!.task.startMinutes!, use24h: use24h);
      sub = 'Up next: ${upNext!.task.title} at $t';
    } else if (progress.total == 0) {
      sub = 'Plan something, or enjoy the free time.';
    } else if (progress.complete) {
      sub = 'Everything on the list is checked off.';
    } else {
      sub = isToday ? 'Nothing else scheduled with a time today.' : 'Keep going, you have got this.';
    }

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: AppTheme.heroGradient(scheme),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: scheme.primary.withValues(alpha: 0.25),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        children: [
          ProgressRing(
            value: progress.ratio,
            size: 70,
            stroke: 8,
            color: Colors.white,
            trackColor: Colors.white.withValues(alpha: 0.25),
            child: Text(
              '$pct%',
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w800,
                fontSize: 16,
              ),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  headline,
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  sub,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: Colors.white.withValues(alpha: 0.9),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A swipeable week of days. Dots show days that have tasks.
class WeekStrip extends StatefulWidget {
  const WeekStrip({
    super.key,
    required this.selected,
    required this.onSelected,
    this.firstWeekday = DateTime.monday,
  });

  final DateTime selected;
  final ValueChanged<DateTime> onSelected;
  final int firstWeekday;

  @override
  State<WeekStrip> createState() => _WeekStripState();
}

class _WeekStripState extends State<WeekStrip> {
  static const int _centerPage = 5000;
  late final PageController _pages = PageController(initialPage: _centerPage);
  late DateTime _anchor;

  @override
  void initState() {
    super.initState();
    _anchor = DateUtil.startOfWeek(DateUtil.today(), firstWeekday: widget.firstWeekday);
  }

  @override
  void didUpdateWidget(WeekStrip old) {
    super.didUpdateWidget(old);
    if (old.firstWeekday != widget.firstWeekday) {
      _anchor = DateUtil.startOfWeek(DateUtil.today(), firstWeekday: widget.firstWeekday);
    }
    if (DateUtil.isSameDay(old.selected, widget.selected) &&
        old.firstWeekday == widget.firstWeekday) {
      return;
    }
    final target = _pageFor(widget.selected);
    if (_pages.hasClients && _pages.page?.round() != target) {
      _pages.animateToPage(
        target,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
      );
    }
  }

  int _pageFor(DateTime d) {
    final start = DateUtil.startOfWeek(d, firstWeekday: widget.firstWeekday);
    return _centerPage + (DateUtil.daysBetween(_anchor, start) / 7).round();
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final planner = context.watch<PlannerController>();
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final today = DateUtil.today();
    return SizedBox(
      height: 86,
      child: PageView.builder(
        controller: _pages,
        itemBuilder: (context, page) {
          final start = DateUtil.addDays(_anchor, (page - _centerPage) * 7);
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Row(
              children: [
                for (var i = 0; i < 7; i++)
                  Expanded(
                    child: Builder(
                      builder: (context) {
                        final d = DateUtil.addDays(start, i);
                        final selected = DateUtil.isSameDay(d, widget.selected);
                        final isToday = DateUtil.isSameDay(d, today);
                        final progress = planner.progressFor(d);
                        return Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 6),
                          child: Material(
                            color: selected ? scheme.primary : scheme.surface,
                            borderRadius: BorderRadius.circular(16),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(16),
                              onTap: () => widget.onSelected(d),
                              child: Container(
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(
                                    color: selected
                                        ? scheme.primary
                                        : (isToday ? scheme.primary.withValues(alpha: 0.6) : scheme.outlineVariant),
                                  ),
                                ),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Text(
                                      DateUtil.weekdayShort(d.weekday),
                                      style: theme.textTheme.labelSmall?.copyWith(
                                        color: selected ? Colors.white70 : scheme.onSurfaceVariant,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      '${d.day}',
                                      style: theme.textTheme.titleMedium?.copyWith(
                                        fontWeight: FontWeight.w800,
                                        color: selected
                                            ? Colors.white
                                            : (isToday ? scheme.primary : scheme.onSurface),
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Container(
                                      width: 6,
                                      height: 6,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: progress.total == 0
                                            ? Colors.transparent
                                            : selected
                                            ? Colors.white
                                            : (progress.complete
                                                  ? const Color(0xFF2EAD6B)
                                                  : scheme.primary),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _DayMenu extends StatelessWidget {
  const _DayMenu({required this.day});
  final DateTime day;

  @override
  Widget build(BuildContext context) {
    final planner = context.read<PlannerController>();
    final settings = context.read<SettingsController>();
    return PopupMenuButton<String>(
      tooltip: 'Day options',
      icon: const Icon(Icons.more_vert_rounded),
      onSelected: (value) async {
        switch (value) {
          case 'today':
            planner.selectDate(DateTime.now());
          case 'routine':
            await ApplyRoutineSheet.show(context, initialDate: day);
          case 'copy':
            final target = await pickDate(context, initial: DateUtil.addDays(day, 1));
            if (target == null) return;
            final n = await planner.copyDay(day, target);
            if (context.mounted) {
              showSnack(
                context,
                n == 0
                    ? 'No one-off tasks to copy'
                    : 'Copied $n task${n == 1 ? '' : 's'} to ${DateUtil.relativeLabel(target)}',
              );
            }
          case 'save':
            await _saveAsRoutine(context, planner);
          case 'completed':
            await settings.update(
              (s) => s.copyWith(showCompleted: !s.showCompleted),
            );
        }
      },
      itemBuilder: (context) => [
        if (!DateUtil.isSameDay(day, DateTime.now()))
          const PopupMenuItem(value: 'today', child: Text('Go to today')),
        const PopupMenuItem(value: 'routine', child: Text('Apply a routine')),
        const PopupMenuItem(value: 'copy', child: Text('Copy this day to...')),
        const PopupMenuItem(value: 'save', child: Text('Save day as routine')),
        PopupMenuItem(
          value: 'completed',
          child: Text(
            settings.value.showCompleted ? 'Hide completed' : 'Show completed',
          ),
        ),
      ],
    );
  }

  Future<void> _saveAsRoutine(BuildContext context, PlannerController planner) async {
    final tasks = planner.instancesFor(day).map((i) => i.task).toList();
    if (tasks.isEmpty) {
      showSnack(context, 'There are no tasks on this day to save');
      return;
    }
    final controller = TextEditingController(
      text: '${DateFormat('EEEE').format(day)} routine',
    );
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Save as routine'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Routine name'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (name == null || name.isEmpty || !context.mounted) return;
    await context.read<RoutinesController>().createFromTasks(name, tasks);
    if (context.mounted) showSnack(context, 'Routine "$name" saved');
  }
}
