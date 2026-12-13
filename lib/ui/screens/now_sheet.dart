import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/utils/date_utils.dart';
import '../../data/models/occurrence.dart';
import '../../state/now_controller.dart';
import '../../state/planner_controller.dart';
import '../../state/settings_controller.dart';
import '../widgets/common.dart';

/// "What are you doing?" Pick something from today, or type anything.
class NowSheet extends StatefulWidget {
  const NowSheet({super.key});

  static Future<void> show(BuildContext context) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => const NowSheet(),
  );

  @override
  State<NowSheet> createState() => _NowSheetState();
}

class _NowSheetState extends State<NowSheet> {
  final _other = TextEditingController();

  @override
  void dispose() {
    _other.dispose();
    super.dispose();
  }

  Future<void> _startOther(String title) async {
    if (title.trim().isEmpty) return;
    final now = context.read<NowController>();
    Navigator.pop(context);
    await now.start(title: title);
  }

  Future<void> _startTask(TaskInstance i) async {
    final now = context.read<NowController>();
    Navigator.pop(context);
    await now.start(instance: i);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final planner = context.watch<PlannerController>();
    final now = context.watch<NowController>();
    final use24h = context.select<SettingsController, bool>((s) => s.value.use24h);
    final clock = DateTime.now();
    final open = planner.instancesFor(clock).where((i) => !i.done && !now.isCurrent(i)).toList();

    bool aroundNow(TaskInstance i) {
      if (i.start == null) return false;
      final end = i.end!.isAfter(i.start!) ? i.end! : i.start!.add(const Duration(minutes: 15));
      return clock.isAfter(i.start!.subtract(const Duration(minutes: 45))) &&
          clock.isBefore(end.add(const Duration(minutes: 30)));
    }

    final soon = open.where(aroundNow).toList();
    final rest = open.where((i) => !aroundNow(i)).toList();
    final recent = now.recentOther();

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.88),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          children: [
            Text('What are you doing?', style: theme.textTheme.headlineSmall),
            const SizedBox(height: 14),
            TextField(
              controller: _other,
              textCapitalization: TextCapitalization.sentences,
              textInputAction: TextInputAction.go,
              onSubmitted: _startOther,
              decoration: InputDecoration(
                hintText: 'Something else',
                prefixIcon: const Icon(Icons.edit_outlined),
                suffixIcon: ListenableBuilder(
                  listenable: _other,
                  builder: (context, _) => _other.text.trim().isEmpty
                      ? const SizedBox.shrink()
                      : IconButton(
                          tooltip: 'Start',
                          icon: Icon(Icons.play_circle_fill_rounded, color: scheme.primary, size: 30),
                          onPressed: () => _startOther(_other.text),
                        ),
                ),
              ),
            ),
            if (recent.isNotEmpty) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final r in recent)
                    ActionChip(label: Text(r), onPressed: () => _startOther(r)),
                ],
              ),
            ],
            if (soon.isNotEmpty) ...[
              const SectionHeader('Planned around now', padding: EdgeInsets.fromLTRB(2, 22, 0, 8)),
              for (final i in soon) _Pick(instance: i, use24h: use24h, onTap: () => _startTask(i), highlight: true),
            ],
            if (rest.isNotEmpty) ...[
              SectionHeader(
                soon.isEmpty ? 'From today' : 'Rest of today',
                padding: const EdgeInsets.fromLTRB(2, 22, 0, 8),
              ),
              for (final i in rest) _Pick(instance: i, use24h: use24h, onTap: () => _startTask(i)),
            ],
            if (now.current != null) ...[
              const SizedBox(height: 18),
              OutlinedButton.icon(
                onPressed: () async {
                  final c = context.read<NowController>();
                  Navigator.pop(context);
                  await c.stop();
                },
                icon: const Icon(Icons.stop_rounded),
                label: Text('Stop ${now.current!.title}'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Pick extends StatelessWidget {
  const _Pick({
    required this.instance,
    required this.use24h,
    required this.onTap,
    this.highlight = false,
  });

  final TaskInstance instance;
  final bool use24h;
  final VoidCallback onTap;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final planner = context.read<PlannerController>();
    final now = context.read<NowController>();
    final task = instance.task;
    final category = planner.categoryById(task.categoryId);
    final left = now.remaining(instance);
    final logged = now.logged(task.id, instance.dateKey);
    final parts = <String>[
      if (task.startMinutes != null) DateUtil.formatMinutes(task.startMinutes!, use24h: use24h),
      if (left != null)
        logged > Duration.zero
            ? '${DateUtil.formatDuration(left.inMinutes.clamp(0, 1 << 30))} left'
            : DateUtil.formatDuration(task.durationMinutes!),
    ];
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: highlight ? scheme.primaryContainer : scheme.surfaceContainer,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
            child: Row(
              children: [
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: category?.color ?? scheme.outline,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(task.title, style: theme.textTheme.titleSmall, maxLines: 2, overflow: TextOverflow.ellipsis),
                      if (parts.isNotEmpty)
                        Text(parts.join(' · '), style: theme.textTheme.bodySmall),
                    ],
                  ),
                ),
                Icon(Icons.play_arrow_rounded, color: highlight ? scheme.onPrimaryContainer : scheme.onSurfaceVariant),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
