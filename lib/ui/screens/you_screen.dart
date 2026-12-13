import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_icons.dart';
import '../../core/utils/date_utils.dart';
import '../../services/notification_service.dart';
import '../../state/focus_controller.dart';
import '../../state/life_plan.dart';
import '../../state/notes_controller.dart';
import '../../state/now_controller.dart';
import '../../state/planner_controller.dart';
import '../../state/settings_controller.dart';
import '../home_shell.dart';
import '../widgets/common.dart';
import 'backup_screen.dart';
import 'categories_screen.dart';
import 'focus_screen.dart';
import 'insights_screen.dart';
import 'note_editor_screen.dart';
import 'routines_screen.dart';
import 'settings_screen.dart';

class YouScreen extends StatelessWidget {
  const YouScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final planner = context.watch<PlannerController>();
    final settings = context.watch<SettingsController>().value;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final week = InsightsData.compute(planner, days: 7);
    final name = settings.userName.trim();

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 8, 0, 18),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (week.streak > 0)
                          Text(
                            '${week.streak} day streak',
                            style: theme.textTheme.labelLarge?.copyWith(color: scheme.primary),
                          ),
                        InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: () => editName(context),
                          child: Text(
                            name.isEmpty ? 'You' : name,
                            style: theme.textTheme.headlineMedium,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            _WeekCard(week: week, firstWeekday: settings.firstWeekday),
            const _TimeCard(),
            const SizedBox(height: 12),
            const _LifePlanCard(),
            const SectionHeader('Tools', padding: EdgeInsets.fromLTRB(4, 22, 4, 10)),
            const _Tools(),
          ],
        ),
      ),
    );
  }
}

void _push(BuildContext context, Widget page) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));

/// Asks for the name used in greetings.
Future<void> editName(BuildContext context) async {
  final controller = context.read<SettingsController>();
  final text = TextEditingController(text: controller.value.userName);
  final name = await showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Your name'),
      content: TextField(
        controller: text,
        autofocus: true,
        textCapitalization: TextCapitalization.words,
        onSubmitted: (v) => Navigator.pop(context, v.trim()),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(context, text.text.trim()), child: const Text('Save')),
      ],
    ),
  );
  text.dispose();
  if (name != null) await controller.update((x) => x.copyWith(userName: name));
}

class _WeekCard extends StatelessWidget {
  const _WeekCard({required this.week, required this.firstWeekday});

  final InsightsData week;
  final int firstWeekday;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final pct = (week.rate * 100).round();
    return SoftCard(
      onTap: () => _push(context, const InsightsScreen()),
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Last 7 days', style: theme.textTheme.labelLarge?.copyWith(color: scheme.onSurfaceVariant)),
                    const SizedBox(height: 2),
                    Text(
                      week.totalSum == 0 ? 'Nothing planned' : '${week.doneSum} of ${week.totalSum} done',
                      style: theme.textTheme.titleLarge,
                    ),
                  ],
                ),
              ),
              if (week.totalSum > 0)
                Text(
                  '$pct%',
                  style: theme.textTheme.headlineSmall?.copyWith(color: scheme.primary, fontWeight: FontWeight.w800),
                ),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 74,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (var i = 0; i < week.days.length; i++)
                  Expanded(
                    child: _DayBar(
                      letter: DateUtil.weekdayLetter(week.days[i].weekday),
                      done: week.done[i],
                      total: week.total[i],
                      today: i == week.days.length - 1,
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

class _DayBar extends StatelessWidget {
  const _DayBar({required this.letter, required this.done, required this.total, required this.today});

  final String letter;
  final int done;
  final int total;
  final bool today;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final f = total == 0 ? 0.0 : done / total;
    final full = total > 0 && done == total;
    return Column(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        Expanded(
          child: Container(
            width: 14,
            alignment: Alignment.bottomCenter,
            decoration: BoxDecoration(
              color: scheme.onSurface.withValues(alpha: 0.06),
              borderRadius: BorderRadius.circular(7),
            ),
            child: FractionallySizedBox(
              heightFactor: f.clamp(0.0, 1.0),
              child: Container(
                decoration: BoxDecoration(
                  color: full ? const Color(0xFF2EAD6B) : scheme.primary,
                  borderRadius: BorderRadius.circular(7),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          letter,
          style: theme.textTheme.labelSmall?.copyWith(
            color: today ? scheme.onSurface : scheme.onSurfaceVariant,
            fontWeight: today ? FontWeight.w800 : FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

/// Where today's logged time went, grouped by what was being done.
class _TimeCard extends StatelessWidget {
  const _TimeCard();

  @override
  Widget build(BuildContext context) {
    final now = context.watch<NowController>();
    final planner = context.watch<PlannerController>();
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final today = DateUtil.today();
    final clock = DateTime.now();

    final minutes = <String, int>{};
    final colors = <String, Color>{};
    for (final a in now.on(today)) {
      final m = a.overlapWith(today, clock).inMinutes;
      minutes[a.title] = (minutes[a.title] ?? 0) + m;
      colors.putIfAbsent(a.title, () => planner.categoryById(a.categoryId)?.color ?? scheme.outline);
    }
    final rows = minutes.entries.where((e) => e.value > 0).toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    if (rows.isEmpty) return const SizedBox.shrink();
    final total = rows.fold<int>(0, (s, e) => s + e.value);
    final shown = rows.take(5).toList();
    final rest = total - shown.fold<int>(0, (s, e) => s + e.value);

    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: SoftCard(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text('Today so far', style: theme.textTheme.titleSmall)),
                Text(
                  DateUtil.formatDuration(total),
                  style: theme.textTheme.titleSmall?.copyWith(color: scheme.onSurfaceVariant),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: SizedBox(
                height: 10,
                child: Row(
                  children: [
                    for (final e in shown)
                      Expanded(
                        flex: e.value,
                        child: Container(
                          margin: const EdgeInsets.only(right: 2),
                          color: colors[e.key],
                        ),
                      ),
                    if (rest > 0)
                      Expanded(flex: rest, child: Container(color: scheme.outlineVariant)),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            for (final e in shown)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(color: colors[e.key], shape: BoxShape.circle),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(e.key, maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodyMedium),
                    ),
                    Text(
                      DateUtil.formatDuration(e.value),
                      style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _LifePlanCard extends StatelessWidget {
  const _LifePlanCard();

  static const _pillars = [LifePlan.wellbeing, LifePlan.money, LifePlan.learning, LifePlan.fun];

  @override
  Widget build(BuildContext context) {
    final planner = context.watch<PlannerController>();
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final installed = LifePlan.installedIn(planner);

    if (!installed) {
      return SoftCard(
        padding: const EdgeInsets.fromLTRB(18, 16, 12, 16),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Life plan', style: theme.textTheme.titleMedium),
                  const SizedBox(height: 4),
                  Text(
                    'Wellbeing, Money, Learning, Fun',
                    style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(0, 42)),
              onPressed: () => _install(context),
              child: const Text('Add'),
            ),
          ],
        ),
      );
    }

    final end = DateUtil.today();
    final days = [for (var i = 6; i >= 0; i--) DateUtil.addDays(end, -i)];
    return SoftCard(
      padding: const EdgeInsets.fromLTRB(18, 10, 6, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text('Life plan', style: theme.textTheme.titleMedium)),
              IconButton(
                tooltip: 'Open the plan',
                icon: const Icon(Icons.article_outlined),
                onPressed: () {
                  final note = context.read<NotesController>().byId(LifePlan.guideNoteId);
                  if (note != null) NoteEditorScreen.open(context, note: note);
                },
              ),
              PopupMenuButton<String>(
                tooltip: 'More',
                icon: const Icon(Icons.more_horiz_rounded),
                onSelected: (_) => _remove(context),
                itemBuilder: (_) => const [PopupMenuItem(value: 'remove', child: Text('Remove from my days'))],
              ),
            ],
          ),
          const SizedBox(height: 6),
          for (final id in _pillars)
            if (planner.categoryById(id) case final cat?)
              Builder(builder: (context) {
                var done = 0;
                var total = 0;
                for (final d in days) {
                  final list = planner.instancesFor(d, categoryId: id);
                  total += list.length;
                  done += list.where((i) => i.done).length;
                }
                final f = total == 0 ? 0.0 : done / total;
                return Padding(
                  padding: const EdgeInsets.fromLTRB(0, 6, 12, 6),
                  child: Row(
                    children: [
                      Icon(AppIcons.of(cat.iconKey), size: 18, color: cat.color),
                      const SizedBox(width: 10),
                      SizedBox(
                        width: 100,
                        child: Text(cat.name, style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
                      ),
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            value: f,
                            minHeight: 8,
                            color: cat.color,
                            backgroundColor: cat.color.withValues(alpha: 0.14),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      SizedBox(
                        width: 40,
                        child: Text(
                          '${(f * 100).round()}%',
                          textAlign: TextAlign.right,
                          style: theme.textTheme.labelMedium?.copyWith(color: scheme.onSurfaceVariant),
                        ),
                      ),
                    ],
                  ),
                );
              }),
        ],
      ),
    );
  }

  Future<void> _install(BuildContext context) async {
    final planner = context.read<PlannerController>();
    final notes = context.read<NotesController>();
    final reminders = context.read<ReminderService>();
    final nav = context.read<ShellNavigation>();
    await LifePlan.install(planner, notes);
    await reminders.requestPermissions();
    if (!context.mounted) return;
    showSnack(context, 'Life plan added', actionLabel: 'See today', onAction: () => nav.go(ShellTab.today));
  }

  Future<void> _remove(BuildContext context) async {
    final planner = context.read<PlannerController>();
    final ok = await confirm(
      context,
      title: 'Remove the life plan?',
      message: 'Its tasks, history and categories go. The Life plan and Goals notes stay.',
      confirmLabel: 'Remove',
    );
    if (ok) await LifePlan.remove(planner);
  }
}

class _Tools extends StatelessWidget {
  const _Tools();

  @override
  Widget build(BuildContext context) {
    final focus = context.watch<FocusController>();
    final items = <(IconData, String, Widget, bool)>[
      (Icons.view_agenda_outlined, 'Routines', const RoutinesScreen(), false),
      (Icons.timer_outlined, 'Focus', const FocusScreen(), focus.running),
      (Icons.insights_rounded, 'Insights', const InsightsScreen(), false),
      (Icons.label_outline_rounded, 'Categories', const CategoriesScreen(), false),
      (Icons.cloud_sync_outlined, 'Backup & sync', const BackupScreen(), false),
      (Icons.tune_rounded, 'Settings', const SettingsScreen(), false),
    ];
    return LayoutBuilder(
      builder: (context, c) {
        final w = (c.maxWidth - 20) / 3;
        return Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final (icon, label, page, live) in items)
              SizedBox(
                width: w,
                child: _Tool(icon: icon, label: label, live: live, onTap: () => _push(context, page)),
              ),
          ],
        );
      },
    );
  }
}

class _Tool extends StatelessWidget {
  const _Tool({required this.icon, required this.label, required this.onTap, this.live = false});

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool live;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return SoftCard(
      radius: 18,
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(14, 14, 10, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: scheme.primary, size: 22),
              const Spacer(),
              if (live)
                Container(
                  width: 8,
                  height: 8,
                  decoration: const BoxDecoration(color: Color(0xFF2EAD6B), shape: BoxShape.circle),
                ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}
