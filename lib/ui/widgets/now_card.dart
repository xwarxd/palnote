import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/date_utils.dart';
import '../../data/models/occurrence.dart';
import '../../state/now_controller.dart';
import '../../state/planner_controller.dart';
import '../screens/now_sheet.dart';
import 'common.dart';

/// The top of Today: what the user is doing right now, with its timer and
/// the time left on it, or the question when nothing is running.
class NowCard extends StatefulWidget {
  const NowCard({super.key});

  @override
  State<NowCard> createState() => _NowCardState();
}

class _NowCardState extends State<NowCard> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && context.read<NowController>().current != null) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final now = context.watch<NowController>();
    final planner = context.watch<PlannerController>();
    final current = now.current;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final clock = DateTime.now();

    final Widget body;
    if (current == null) {
      body = _Idle(suggestions: _suggestions(planner, now, clock));
    } else {
      TaskInstance? instance;
      if (current.taskId != null && current.dateKey != null) {
        final task = planner.taskById(current.taskId!);
        if (task != null) {
          instance = TaskInstance(task: task, date: DateUtil.parseKey(current.dateKey!));
        }
      }
      final category = planner.categoryById(current.categoryId);
      body = _Running(
        title: current.title,
        label: category?.name,
        elapsed: current.elapsed(clock),
        planned: instance?.task.durationMinutes,
        remaining: instance == null ? null : now.remaining(instance),
      );
    }

    final shift = current == null ? null : now.suggestShift();
    return Column(
      children: [
        Container(
          width: double.infinity,
          decoration: BoxDecoration(
            gradient: AppTheme.heroGradient(scheme),
            borderRadius: BorderRadius.circular(28),
            boxShadow: scheme.brightness == Brightness.dark
                ? const []
                : [
                    BoxShadow(
                      color: scheme.primary.withValues(alpha: 0.28),
                      blurRadius: 24,
                      offset: const Offset(0, 10),
                    ),
                  ],
          ),
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
          child: AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: body,
          ),
        ),
        if (shift != null) ...[
          const SizedBox(height: 10),
          _ShiftOffer(shift: shift),
        ],
      ],
    );
  }

  /// Up to three quick picks: what is planned right now, then what comes
  /// next, then the most recent thing typed in.
  List<_Suggestion> _suggestions(PlannerController planner, NowController now, DateTime clock) {
    final open = planner.instancesFor(clock).where((i) => !i.done && i.start != null).toList();
    final out = <_Suggestion>[];
    for (final i in open) {
      final end = i.end!.isAfter(i.start!) ? i.end! : i.start!.add(const Duration(minutes: 15));
      if (!clock.isBefore(i.start!.subtract(const Duration(minutes: 20))) && clock.isBefore(end)) {
        out.add(_Suggestion(i.task.title, instance: i));
      }
    }
    for (final i in open) {
      if (out.length >= 2) break;
      if (i.start!.isAfter(clock) && !out.any((s) => s.instance == i)) {
        out.add(_Suggestion(i.task.title, instance: i));
      }
    }
    for (final r in now.recentOther(limit: 2)) {
      if (out.length >= 3) break;
      out.add(_Suggestion(r));
    }
    return out.take(3).toList();
  }
}

class _Suggestion {
  const _Suggestion(this.title, {this.instance});
  final String title;
  final TaskInstance? instance;
}

const _onHero = Colors.white;
final _onHeroMuted = Colors.white.withValues(alpha: 0.78);

class _Idle extends StatelessWidget {
  const _Idle({required this.suggestions});
  final List<_Suggestion> suggestions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final now = context.read<NowController>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Right now', style: theme.textTheme.labelMedium?.copyWith(color: _onHeroMuted)),
        const SizedBox(height: 4),
        Text(
          'What are you doing?',
          style: theme.textTheme.headlineSmall?.copyWith(color: _onHero),
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final s in suggestions)
              _HeroChip(
                label: s.title,
                icon: Icons.play_arrow_rounded,
                onTap: () => s.instance != null
                    ? now.start(instance: s.instance)
                    : now.start(title: s.title),
              ),
            _HeroChip(
              label: suggestions.isEmpty ? 'Pick or type' : 'Other',
              icon: Icons.add_rounded,
              outlined: true,
              onTap: () => NowSheet.show(context),
            ),
          ],
        ),
      ],
    );
  }
}

class _Running extends StatelessWidget {
  const _Running({
    required this.title,
    required this.elapsed,
    this.label,
    this.planned,
    this.remaining,
  });

  final String title;
  final String? label;
  final Duration elapsed;
  final int? planned;
  final Duration? remaining;

  static String _clock(Duration d) {
    final h = d.inHours;
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return h > 0 ? '$h:$m:$s' : '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final now = context.read<NowController>();
    final hasPlan = planned != null && planned! > 0 && remaining != null;
    final over = hasPlan && remaining!.isNegative;
    final progress = hasPlan
        ? (1 - remaining!.inSeconds / (planned! * 60)).clamp(0.0, 1.0)
        : null;
    final leftText = !hasPlan
        ? null
        : over
        ? '${DateUtil.formatDuration(-remaining!.inMinutes)} over'
        : '${DateUtil.formatDuration(remaining!.inMinutes < 1 ? 1 : remaining!.inMinutes)} left of ${DateUtil.formatDuration(planned!)}';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const _Pulse(),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                label == null ? 'Now' : 'Now · $label',
                style: theme.textTheme.labelMedium?.copyWith(color: _onHeroMuted),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Text(
              _clock(elapsed),
              style: theme.textTheme.titleMedium?.copyWith(
                color: _onHero,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          title,
          style: theme.textTheme.headlineSmall?.copyWith(color: _onHero),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        if (hasPlan) ...[
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 6,
              backgroundColor: Colors.white.withValues(alpha: 0.25),
              valueColor: AlwaysStoppedAnimation(over ? const Color(0xFFFFD27A) : Colors.white),
            ),
          ),
          const SizedBox(height: 6),
          Text(leftText!, style: theme.textTheme.labelMedium?.copyWith(color: _onHeroMuted)),
        ],
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: Theme.of(context).colorScheme.primary,
                  minimumSize: const Size(0, 46),
                ),
                onPressed: () async {
                  final r = await now.finish();
                  if (r != null && context.mounted) {
                    showSnack(context, '${r.activity.title} · ${DateUtil.formatDuration(r.activity.elapsed(DateTime.now()).inMinutes.clamp(1, 1 << 30))}');
                  }
                },
                icon: const Icon(Icons.check_rounded),
                label: const Text('Done'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white,
                  side: BorderSide(color: Colors.white.withValues(alpha: 0.55), width: 1.4),
                  minimumSize: const Size(0, 46),
                ),
                onPressed: () => NowSheet.show(context),
                icon: const Icon(Icons.swap_horiz_rounded),
                label: const Text('Switch'),
              ),
            ),
            const SizedBox(width: 6),
            IconButton(
              tooltip: 'Stop',
              style: IconButton.styleFrom(
                foregroundColor: Colors.white,
                backgroundColor: Colors.white.withValues(alpha: 0.16),
                minimumSize: const Size(46, 46),
              ),
              onPressed: () async {
                final r = await now.stop();
                if (r != null && r.completed && context.mounted) {
                  showSnack(context, '${r.activity.title} done');
                }
              },
              icon: const Icon(Icons.stop_rounded),
            ),
          ],
        ),
      ],
    );
  }
}

class _HeroChip extends StatelessWidget {
  const _HeroChip({
    required this.label,
    required this.icon,
    required this.onTap,
    this.outlined = false,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final bool outlined;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: outlined ? Colors.transparent : Colors.white.withValues(alpha: 0.18),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: outlined
            ? BorderSide(color: Colors.white.withValues(alpha: 0.55), width: 1.2)
            : BorderSide.none,
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 9, 14, 9),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 18, color: _onHero),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelLarge?.copyWith(color: _onHero),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A softly pulsing dot that marks something live.
class _Pulse extends StatefulWidget {
  const _Pulse();

  @override
  State<_Pulse> createState() => _PulseState();
}

class _PulseState extends State<_Pulse> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
    value: 1,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Hold still when the system asks for reduced motion.
    if (MediaQuery.disableAnimationsOf(context)) {
      _c.stop();
      _c.value = 1;
    } else if (!_c.isAnimating) {
      _c.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: Tween(begin: 0.45, end: 1.0).animate(_c),
      child: Container(
        width: 8,
        height: 8,
        decoration: const BoxDecoration(color: Color(0xFF7CF0B0), shape: BoxShape.circle),
      ),
    );
  }
}

class _ShiftOffer extends StatelessWidget {
  const _ShiftOffer({required this.shift});
  final ShiftSuggestion shift;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final n = shift.instances.length;
    final first = shift.instances.first.task.title;
    final what = n == 1 ? first : '$first and ${n - 1} more';
    return SoftCard(
      padding: const EdgeInsets.fromLTRB(16, 12, 10, 12),
      child: Row(
        children: [
          Icon(Icons.update_rounded, color: scheme.primary),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${DateUtil.formatDuration(shift.minutes)} behind', style: theme.textTheme.titleSmall),
                Text(what, style: theme.textTheme.bodySmall, maxLines: 1, overflow: TextOverflow.ellipsis),
              ],
            ),
          ),
          FilledButton.tonal(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
            onPressed: () async {
              final planner = context.read<PlannerController>();
              final undo = await planner.shiftLater(shift.instances, shift.minutes);
              if (!context.mounted || undo.isEmpty) return;
              showSnack(
                context,
                'Moved ${shift.instances.length} later by ${DateUtil.formatDuration(shift.minutes)}',
                actionLabel: 'Undo',
                onAction: () => planner.undoShift(undo),
              );
            },
            child: const Text('Shift'),
          ),
        ],
      ),
    );
  }
}
