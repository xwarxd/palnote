import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/utils/date_utils.dart';
import '../../data/models/category.dart';
import '../../data/models/occurrence.dart';
import '../../state/now_controller.dart';
import '../../state/planner_controller.dart';
import '../../state/routines_controller.dart';
import '../../state/settings_controller.dart';
import '../widgets/common.dart';
import '../widgets/now_card.dart';
import '../widgets/task_tile.dart';
import 'apply_routine_sheet.dart';
import 'quick_add_sheet.dart';
import 'search_screen.dart';
import 'task_details_sheet.dart';
import 'task_editor_screen.dart';

/// Today: what you are doing now, how each part of your life is going
/// today, the habits to tick off and the schedule.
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
    // Keep the "now" line and remaining times fresh.
    _clock = Timer.periodic(const Duration(seconds: 30), (_) {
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
    final day = planner.selectedDate;
    final isToday = DateUtil.isSameDay(day, DateTime.now());
    final everything = planner.instancesFor(day);
    final all = _categoryFilter == null
        ? everything
        : everything.where((i) => i.task.categoryId == _categoryFilter).toList();
    final visible = settings.showCompleted ? all : all.where((i) => !i.done).toList();
    final anytime = visible.where((i) => i.task.startMinutes == null).toList();
    final timed = visible.where((i) => i.task.startMinutes != null).toList();
    final overdue = isToday ? planner.overdue() : const <TaskInstance>[];
    final pillars = _pillars(planner, everything);

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(child: _Header(day: day, isToday: isToday, name: settings.userName.trim(), done: everything.where((i) => i.done).length, total: everything.length)),
            SliverToBoxAdapter(
              child: WeekStrip(
                selected: day,
                firstWeekday: settings.firstWeekday,
                onSelected: planner.selectDate,
              ),
            ),
            if (isToday)
              const SliverPadding(
                padding: EdgeInsets.fromLTRB(16, 10, 16, 0),
                sliver: SliverToBoxAdapter(child: NowCard()),
              ),
            if (pillars.length > 1)
              SliverToBoxAdapter(
                child: _Pillars(
                  pillars: pillars,
                  selected: _categoryFilter,
                  onTap: (id) => setState(() => _categoryFilter = _categoryFilter == id ? null : id),
                ),
              ),
            if (overdue.isNotEmpty) ...[
              SliverToBoxAdapter(
                child: SectionHeader(
                  'Left from before',
                  count: '${overdue.length}',
                  trailing: TextButton(
                    onPressed: () async {
                      for (final i in overdue) {
                        await planner.moveOccurrence(i, DateUtil.today());
                      }
                    },
                    child: const Text('Move to today'),
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                sliver: SliverList.separated(
                  itemCount: overdue.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, i) => _Swipeable(
                    instance: overdue[i],
                    child: TaskTile(
                      instance: overdue[i],
                      showDate: true,
                      onTap: () => TaskDetailsSheet.show(context, overdue[i]),
                    ),
                  ),
                ),
              ),
            ],
            if (all.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: EmptyState(
                  icon: Icons.wb_sunny_outlined,
                  title: _categoryFilter == null ? 'Nothing planned' : 'Nothing in this category',
                  action: _categoryFilter != null
                      ? null
                      : Wrap(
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
                SliverToBoxAdapter(
                  child: SectionHeader(
                    'Anytime',
                    count: '${anytime.where((i) => i.done).length}/${anytime.length}',
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  sliver: SliverToBoxAdapter(
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [for (final i in anytime) _HabitChip(instance: i)],
                    ),
                  ),
                ),
              ],
              if (timed.isNotEmpty) ...[
                SliverToBoxAdapter(
                  child: SectionHeader(
                    'Schedule',
                    count: '${timed.where((i) => i.done).length}/${timed.length}',
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.only(left: 8, right: 16),
                  sliver: SliverList.list(children: _timeline(timed, isToday, settings.use24h)),
                ),
              ],
              if (!settings.showCompleted && all.any((i) => i.done))
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Center(
                      child: TextButton(
                        onPressed: () => context.read<SettingsController>().update((s) => s.copyWith(showCompleted: true)),
                        child: Text('Show ${all.where((i) => i.done).length} done'),
                      ),
                    ),
                  ),
                ),
            ],
            const SliverToBoxAdapter(child: SizedBox(height: 120)),
          ],
        ),
      ),
      floatingActionButton: GestureDetector(
        onLongPress: () => TaskEditorScreen.open(context, date: day),
        child: FloatingActionButton(
          heroTag: 'today-fab',
          tooltip: 'Add task',
          onPressed: () => QuickAddSheet.show(context, day),
          child: const Icon(Icons.add_rounded, size: 30),
        ),
      ),
    );
  }

  /// Timeline rows with a "now" marker between past and upcoming tasks.
  List<Widget> _timeline(List<TaskInstance> timed, bool isToday, bool use24h) {
    final now = DateTime.now();
    final rows = <Widget>[];
    var markerPlaced = !isToday;
    for (var i = 0; i < timed.length; i++) {
      final inst = timed[i];
      if (!markerPlaced && inst.start!.isAfter(now)) {
        rows.add(_NowLine(use24h: use24h, first: i == 0));
        markerPlaced = true;
      }
      rows.add(_TimelineRow(
        instance: inst,
        use24h: use24h,
        isFirst: rows.isEmpty,
        isLast: i == timed.length - 1 && markerPlaced,
        isToday: isToday,
      ));
    }
    if (!markerPlaced) rows.add(_NowLine(use24h: use24h, first: false, last: true));
    return rows;
  }

  List<_Pillar> _pillars(PlannerController planner, List<TaskInstance> all) {
    final map = <String, _Pillar>{};
    for (final i in all) {
      final c = planner.categoryById(i.task.categoryId);
      if (c == null) continue;
      final p = map.putIfAbsent(c.id, () => _Pillar(c));
      p.total++;
      if (i.done) p.done++;
    }
    final list = map.values.toList()
      ..sort((a, b) => a.category.sortOrder.compareTo(b.category.sortOrder));
    return list;
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.day,
    required this.isToday,
    required this.name,
    required this.done,
    required this.total,
  });

  final DateTime day;
  final bool isToday;
  final String name;
  final int done;
  final int total;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final planner = context.read<PlannerController>();
    final greeting = DateUtil.greeting();
    final big = isToday ? (name.isEmpty ? greeting : '$greeting, $name') : DateFormat('EEEE').format(day);
    final date = isToday
        ? DateFormat('EEEE, d MMMM').format(day)
        : '${DateFormat('d MMMM').format(day)} · ${DateUtil.relativeLabel(day)}';
    final small = total == 0 ? date : '$date  ·  $done of $total done';
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 6, 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(small, style: theme.textTheme.labelLarge?.copyWith(color: scheme.onSurfaceVariant)),
                const SizedBox(height: 2),
                Text(big, style: theme.textTheme.headlineMedium, maxLines: 2, overflow: TextOverflow.ellipsis),
              ],
            ),
          ),
          if (!isToday)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: TextButton(
                onPressed: () => planner.selectDate(DateTime.now()),
                child: const Text('Today'),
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
    );
  }
}

class _Pillar {
  _Pillar(this.category);
  final TaskCategory category;
  int done = 0;
  int total = 0;
}

/// Today's progress in each area of life (one per category).
class _Pillars extends StatelessWidget {
  const _Pillars({required this.pillars, required this.selected, required this.onTap});

  final List<_Pillar> pillars;
  final String? selected;
  final ValueChanged<String> onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return SizedBox(
      height: 92,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
        itemCount: pillars.length,
        separatorBuilder: (_, _) => const SizedBox(width: 10),
        itemBuilder: (context, i) {
          final p = pillars[i];
          final isSel = selected == p.category.id;
          final faded = selected != null && !isSel;
          return AnimatedOpacity(
            duration: const Duration(milliseconds: 160),
            opacity: faded ? 0.45 : 1,
            child: SoftCard(
              radius: 18,
              padding: const EdgeInsets.fromLTRB(10, 8, 14, 8),
              color: isSel ? p.category.color.withValues(alpha: 0.14) : null,
              onTap: () => onTap(p.category.id),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ProgressRing(
                    value: p.total == 0 ? 0 : p.done / p.total,
                    size: 38,
                    stroke: 5,
                    color: p.category.color,
                    trackColor: p.category.color.withValues(alpha: 0.16),
                    child: Text('${p.done}', style: theme.textTheme.labelMedium),
                  ),
                  const SizedBox(width: 10),
                  Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(p.category.name, style: theme.textTheme.titleSmall),
                      Text('of ${p.total}', style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// An anytime task as a tappable pill. Tap ticks it; long press opens it.
class _HabitChip extends StatelessWidget {
  const _HabitChip({required this.instance});
  final TaskInstance instance;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final planner = context.read<PlannerController>();
    final now = context.watch<NowController>();
    final category = planner.categoryById(instance.task.categoryId);
    final color = category?.color ?? scheme.primary;
    final done = instance.done;
    final running = now.isCurrent(instance);
    final hasMore = instance.task.subtasks.isNotEmpty ||
        (instance.task.durationMinutes ?? 0) > 0 ||
        instance.task.notes.isNotEmpty;
    return Semantics(
      button: true,
      label: '${instance.task.title}, ${done ? 'done' : 'not done'}',
      child: Material(
        color: done
            ? color.withValues(alpha: scheme.brightness == Brightness.dark ? 0.22 : 0.12)
            : scheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: running ? scheme.primary : (done ? Colors.transparent : scheme.outlineVariant),
            width: running ? 2 : 1.2,
          ),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: hasMore
              ? () => TaskDetailsSheet.show(context, instance)
              : () => planner.toggleDone(instance),
          onLongPress: () => TaskDetailsSheet.show(context, instance),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(4, 2, 14, 2),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                CheckDot(done: done, color: color, size: 20, onTap: () => planner.toggleDone(instance)),
                Flexible(
                  child: Text(
                    instance.task.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: done ? scheme.onSurfaceVariant : scheme.onSurface,
                    ),
                  ),
                ),
                if (instance.task.subtasks.isNotEmpty) ...[
                  const SizedBox(width: 6),
                  Text(
                    '${planner.subtasksDoneOn(instance.task, instance.date)}/${instance.task.subtasks.length}',
                    style: theme.textTheme.labelSmall?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                ],
              ],
            ),
          ),
        ),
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
    required this.isToday,
  });

  final TaskInstance instance;
  final bool use24h;
  final bool isFirst;
  final bool isLast;
  final bool isToday;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final planner = context.read<PlannerController>();
    final now = context.watch<NowController>();
    final task = instance.task;
    final category = planner.categoryById(task.categoryId);
    final color = category?.color ?? scheme.primary;
    final running = now.isCurrent(instance);
    final done = instance.done;
    final time = DateUtil.formatMinutes(task.startMinutes!, use24h: use24h).split(' ');

    return _Swipeable(
      instance: instance,
      child: Material(
        color: running ? scheme.primaryContainer : Colors.transparent,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () => TaskDetailsSheet.show(context, instance),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: 50,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 14),
                    child: Column(
                      children: [
                        Text(
                          time.first,
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: done ? scheme.onSurfaceVariant : scheme.onSurface,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        if (time.length > 1)
                          Text(time[1], style: theme.textTheme.labelSmall?.copyWith(color: scheme.onSurfaceVariant)),
                      ],
                    ),
                  ),
                ),
                SizedBox(
                  width: 44,
                  child: Stack(
                    alignment: Alignment.topCenter,
                    children: [
                      Positioned.fill(
                        child: Center(
                          child: Container(width: 2, color: scheme.outlineVariant),
                        ),
                      ),
                      if (isFirst)
                        Positioned(top: 0, height: 24, left: 0, right: 0, child: Container(color: running ? scheme.primaryContainer : scheme.surfaceContainerLow)),
                      if (isLast)
                        Positioned(top: 30, bottom: 0, left: 0, right: 0, child: Container(color: running ? scheme.primaryContainer : scheme.surfaceContainerLow)),
                      CheckDot(done: done, color: color, onTap: () => planner.toggleDone(instance)),
                    ],
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(4, 12, 0, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          task.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontSize: 15.5,
                            color: done ? scheme.onSurfaceVariant : null,
                            decoration: done ? TextDecoration.lineThrough : null,
                            decorationColor: scheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 3),
                        TaskMeta(instance: instance, use24h: use24h),
                      ],
                    ),
                  ),
                ),
                if (isToday && !done)
                  running
                      ? Padding(
                          padding: const EdgeInsets.only(right: 12, top: 14),
                          child: Text('Now', style: theme.textTheme.labelMedium?.copyWith(color: scheme.onPrimaryContainer)),
                        )
                      : Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Align(
                            alignment: Alignment.topCenter,
                            child: IconButton(
                              tooltip: 'Start',
                              onPressed: () => now.start(instance: instance),
                              icon: Icon(Icons.play_circle_outline_rounded, color: scheme.onSurfaceVariant),
                            ),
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

/// The current time, between the tasks before and after it.
class _NowLine extends StatelessWidget {
  const _NowLine({required this.use24h, required this.first, this.last = false});
  final bool use24h;
  final bool first;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final label = DateUtil.formatMinutes(DateUtil.minutesOf(DateTime.now()), use24h: use24h).split(' ').first;
    return SizedBox(
      height: 22,
      child: Row(
        children: [
          SizedBox(
            width: 50,
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: theme.textTheme.labelSmall?.copyWith(color: scheme.primary),
            ),
          ),
          SizedBox(
            width: 44,
            child: Center(
              child: Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(color: scheme.primary, shape: BoxShape.circle),
              ),
            ),
          ),
          Expanded(child: Container(height: 2, color: scheme.primary.withValues(alpha: 0.6))),
        ],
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
            showSnack(context, '${instance.task.title} moved to ${DateUtil.relativeLabel(target).toLowerCase()}');
          }
        }
        return false;
      },
      child: child,
    );
  }

  Widget _swipeBg(Color color, IconData icon, String label, Alignment align) {
    return Container(
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(20)),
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

/// A week of days to pick from. Swipe for other weeks.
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
    if (DateUtil.isSameDay(old.selected, widget.selected) && old.firstWeekday == widget.firstWeekday) {
      return;
    }
    final target = _pageFor(widget.selected);
    if (_pages.hasClients && _pages.page?.round() != target) {
      _pages.animateToPage(target, duration: const Duration(milliseconds: 300), curve: Curves.easeOutCubic);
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
      height: 78,
      child: PageView.builder(
        controller: _pages,
        itemBuilder: (context, page) {
          final start = DateUtil.addDays(_anchor, (page - _centerPage) * 7);
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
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
                        return Semantics(
                          button: true,
                          selected: selected,
                          label: DateFormat('EEEE d MMMM').format(d),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(18),
                            onTap: () => widget.onSelected(d),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  DateUtil.weekdayLetter(d.weekday),
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: isToday ? scheme.primary : scheme.onSurfaceVariant,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                AnimatedContainer(
                                  duration: const Duration(milliseconds: 180),
                                  width: 38,
                                  height: 38,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: selected ? scheme.onSurface : Colors.transparent,
                                    border: isToday && !selected
                                        ? Border.all(color: scheme.primary, width: 1.6)
                                        : null,
                                  ),
                                  child: Text(
                                    '${d.day}',
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w800,
                                      color: selected ? scheme.surface : (isToday ? scheme.primary : scheme.onSurface),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 5),
                                Container(
                                  width: 5,
                                  height: 5,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: progress.total == 0
                                        ? Colors.transparent
                                        : progress.complete
                                        ? const Color(0xFF2EAD6B)
                                        : scheme.outline,
                                  ),
                                ),
                              ],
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
      icon: const Icon(Icons.more_horiz_rounded),
      onSelected: (value) async {
        switch (value) {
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
                    : 'Copied $n to ${DateUtil.relativeLabel(target).toLowerCase()}',
              );
            }
          case 'save':
            await _saveAsRoutine(context, planner);
          case 'completed':
            await settings.update((s) => s.copyWith(showCompleted: !s.showCompleted));
        }
      },
      itemBuilder: (context) => [
        const PopupMenuItem(value: 'routine', child: Text('Apply a routine')),
        const PopupMenuItem(value: 'copy', child: Text('Copy day to...')),
        const PopupMenuItem(value: 'save', child: Text('Save day as routine')),
        PopupMenuItem(
          value: 'completed',
          child: Text(settings.value.showCompleted ? 'Hide done' : 'Show done'),
        ),
      ],
    );
  }

  Future<void> _saveAsRoutine(BuildContext context, PlannerController planner) async {
    final tasks = planner.instancesFor(day).map((i) => i.task).toList();
    if (tasks.isEmpty) {
      showSnack(context, 'Nothing on this day to save');
      return;
    }
    final controller = TextEditingController(text: DateFormat('EEEE').format(day));
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Save as routine'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'Name'),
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
    if (context.mounted) showSnack(context, 'Saved $name');
  }
}
