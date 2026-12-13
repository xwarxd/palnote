import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/utils/date_utils.dart';
import '../../core/utils/ids.dart';
import '../../data/models/journal_entry.dart';
import '../../state/journal_controller.dart';
import '../widgets/common.dart';

/// Diary: one entry per day with a mood, free writing and gratitude.
class JournalScreen extends StatelessWidget {
  const JournalScreen({super.key, this.header});

  /// Replaces the title, e.g. with the Notes / Diary switch.
  final Widget? header;

  @override
  Widget build(BuildContext context) {
    final journal = context.watch<JournalController>();
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final today = DateUtil.today();
    final todayEntry = journal.entryFor(today);
    final entries = journal.entries;
    final streak = journal.streak();
    final trend = journal.moodTrend(days: 14);

    return Scaffold(
      appBar: AppBar(
        title: header ?? const Text('Diary'),
        actions: [
          IconButton(
            tooltip: 'Write for another day',
            icon: const Icon(Icons.edit_calendar_rounded),
            onPressed: () async {
              final d = await pickDate(context, initial: today, last: today);
              if (d != null && context.mounted) {
                JournalEditorScreen.open(context, d);
              }
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 110),
        children: [
          if (todayEntry == null)
            SoftCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('How was today?', style: theme.textTheme.titleMedium),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      for (var m = 1; m <= 5; m++)
                        Flexible(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 3),
                            child: Semantics(
                              button: true,
                              label: JournalEntry.moodLabels[m - 1],
                              child: InkWell(
                                borderRadius: BorderRadius.circular(18),
                                onTap: () => JournalEditorScreen.open(
                                  context,
                                  today,
                                  mood: m,
                                ),
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    maxWidth: 54,
                                  ),
                                  child: AspectRatio(
                                    aspectRatio: 1,
                                    child: Container(
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                        color: scheme.surfaceContainer,
                                        borderRadius: BorderRadius.circular(18),
                                      ),
                                      child: Text(
                                        JournalEntry.moodEmoji[m - 1],
                                        style: const TextStyle(fontSize: 26),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            )
          else
            SoftCard(
              onTap: () => JournalEditorScreen.open(context, today),
              child: Row(
                children: [
                  Container(
                    width: 52,
                    height: 52,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainer,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Text(
                      todayEntry.emoji,
                      style: const TextStyle(fontSize: 26),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Today', style: theme.textTheme.titleMedium),
                        const SizedBox(height: 2),
                        Text(
                          todayEntry.content.isEmpty
                              ? todayEntry.moodLabel
                              : todayEntry.content.replaceAll('\n', ' '),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    Icons.chevron_right_rounded,
                    color: scheme.onSurfaceVariant,
                  ),
                ],
              ),
            ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _StatCard(
                  icon: Icons.local_fire_department_rounded,
                  color: const Color(0xFFEF6C3A),
                  value: '$streak',
                  label: 'day streak',
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _StatCard(
                  icon: Icons.auto_stories_rounded,
                  color: scheme.primary,
                  value: '${entries.length}',
                  label: entries.length == 1 ? 'entry' : 'entries',
                ),
              ),
            ],
          ),
          if (trend.any((m) => m != null)) ...[
            const SectionHeader(
              'Mood, last 14 days',
              padding: EdgeInsets.fromLTRB(4, 20, 4, 8),
            ),
            SoftCard(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  for (var i = 0; i < trend.length; i++)
                    Column(
                      children: [
                        Container(
                          width: 14,
                          height: 50,
                          alignment: Alignment.bottomCenter,
                          child: Container(
                            width: 14,
                            height: trend[i] == null ? 4 : 10.0 * trend[i]!,
                            decoration: BoxDecoration(
                              color: trend[i] == null
                                  ? scheme.outlineVariant
                                  : _moodColor(trend[i]!),
                              borderRadius: BorderRadius.circular(6),
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          DateUtil.weekdayLetter(
                            DateUtil.addDays(
                              today,
                              i - trend.length + 1,
                            ).weekday,
                          ),
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ],
          if (entries.isNotEmpty)
            const SectionHeader(
              'Entries',
              padding: EdgeInsets.fromLTRB(4, 20, 4, 8),
            ),
          if (entries.isNotEmpty)
            for (final e in entries)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: SoftCard(
                  onTap: () => JournalEditorScreen.open(context, e.date),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Column(
                        children: [
                          Text(
                            DateFormat('d').format(e.date),
                            style: theme.textTheme.headlineSmall?.copyWith(
                              color: scheme.primary,
                            ),
                          ),
                          Text(
                            DateFormat('MMM').format(e.date).toUpperCase(),
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    e.title.isEmpty
                                        ? DateFormat('EEEE').format(e.date)
                                        : e.title,
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                Text(
                                  e.emoji,
                                  style: const TextStyle(fontSize: 20),
                                ),
                              ],
                            ),
                            if (e.content.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(
                                e.content,
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  height: 1.4,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
        ],
      ),
    );
  }

  static Color _moodColor(int mood) => const [
    Color(0xFFE5484D),
    Color(0xFFF2A100),
    Color(0xFF9AA5B1),
    Color(0xFF3DA0EC),
    Color(0xFF2EAD6B),
  ][(mood - 1).clamp(0, 4)];
}

class _StatCard extends StatelessWidget {
  const _StatCard({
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
      child: Row(
        children: [
          Icon(icon, color: color, size: 28),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(value, style: theme.textTheme.titleLarge),
                Text(
                  label,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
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

class JournalEditorScreen extends StatefulWidget {
  const JournalEditorScreen({super.key, required this.date, this.mood});
  final DateTime date;

  /// A mood already picked, e.g. from the "How was today?" faces.
  final int? mood;

  static Future<void> open(BuildContext context, DateTime date, {int? mood}) =>
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) =>
              JournalEditorScreen(date: DateUtil.dateOnly(date), mood: mood),
        ),
      );

  @override
  State<JournalEditorScreen> createState() => _JournalEditorScreenState();
}

class _JournalEditorScreenState extends State<JournalEditorScreen> {
  JournalEntry? _existing;
  late final TextEditingController _title;
  late final TextEditingController _content;
  late final TextEditingController _gratitude;
  int _mood = 3;
  bool _moodPicked = false;
  bool _deleted = false;

  @override
  void initState() {
    super.initState();
    _existing = context.read<JournalController>().entryFor(widget.date);
    _title = TextEditingController(text: _existing?.title ?? '');
    _content = TextEditingController(text: _existing?.content ?? '');
    _gratitude = TextEditingController(text: _existing?.gratitude ?? '');
    _mood = widget.mood ?? _existing?.mood ?? 3;
    _moodPicked = widget.mood != null;
  }

  @override
  void dispose() {
    _title.dispose();
    _content.dispose();
    _gratitude.dispose();
    super.dispose();
  }

  Future<void> _persist() async {
    if (_deleted) return;
    final journal = context.read<JournalController>();
    final title = _title.text.trim();
    final content = _content.text.trim();
    final gratitude = _gratitude.text.trim();
    final e = _existing;
    if (e == null && title.isEmpty && content.isEmpty && gratitude.isEmpty) {
      // Only a mood was picked: still worth saving.
      if (!_moodPicked) return;
    }
    if (e != null &&
        e.title == title &&
        e.content == content &&
        e.gratitude == gratitude &&
        e.mood == _mood) {
      return;
    }
    final now = DateTime.now();
    await journal.save(
      JournalEntry(
        id: e?.id ?? newId(),
        date: widget.date,
        mood: _mood,
        title: title,
        content: content,
        gratitude: gratitude,
        createdAt: e?.createdAt ?? now,
        updatedAt: now,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final borderless = const InputDecoration(
      filled: false,
      border: InputBorder.none,
      enabledBorder: InputBorder.none,
      focusedBorder: InputBorder.none,
    );

    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) _persist();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(DateFormat('EEEE, d MMMM yyyy').format(widget.date)),
          actions: [
            if (_existing != null)
              IconButton(
                tooltip: 'Delete entry',
                icon: const Icon(Icons.delete_outline_rounded),
                onPressed: () async {
                  final ok = await confirm(
                    context,
                    title: 'Delete entry?',
                    message: 'This diary entry will be removed.',
                  );
                  if (!ok || !context.mounted) return;
                  final journal = context.read<JournalController>();
                  final messenger = ScaffoldMessenger.of(context);
                  _deleted = true;
                  final removed = await journal.delete(_existing!.id);
                  if (!context.mounted) return;
                  Navigator.pop(context);
                  if (removed != null) {
                    messenger.showSnackBar(
                      SnackBar(
                        content: const Text('Entry deleted'),
                        action: SnackBarAction(
                          label: 'Undo',
                          onPressed: () => journal.restore(removed),
                        ),
                      ),
                    );
                  }
                },
              ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
          children: [
            Text('How are you feeling?', style: theme.textTheme.titleMedium),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                for (var m = 1; m <= 5; m++)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      child: Semantics(
                        button: true,
                        selected: _mood == m,
                        label: JournalEntry.moodLabels[m - 1],
                        child: GestureDetector(
                          onTap: () => setState(() {
                            _mood = m;
                            _moodPicked = true;
                          }),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 180),
                            padding: const EdgeInsets.symmetric(
                              vertical: 10,
                              horizontal: 2,
                            ),
                            decoration: BoxDecoration(
                              color: _mood == m
                                  ? scheme.primary.withValues(alpha: 0.15)
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(
                                color: _mood == m
                                    ? scheme.primary
                                    : scheme.outlineVariant,
                              ),
                            ),
                            child: Column(
                              children: [
                                Text(
                                  JournalEntry.moodEmoji[m - 1],
                                  style: TextStyle(
                                    fontSize: _mood == m ? 32 : 26,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  JournalEntry.moodLabels[m - 1],
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.labelSmall,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 20),
            TextField(
              controller: _title,
              textCapitalization: TextCapitalization.sentences,
              style: theme.textTheme.titleLarge,
              decoration: borderless.copyWith(hintText: 'Give today a title'),
            ),
            const Divider(),
            TextField(
              controller: _content,
              maxLines: null,
              minLines: 8,
              textCapitalization: TextCapitalization.sentences,
              keyboardType: TextInputType.multiline,
              style: theme.textTheme.bodyLarge?.copyWith(height: 1.5),
              decoration: borderless.copyWith(
                hintText: 'What happened today? What did you learn?',
              ),
            ),
            const SizedBox(height: 12),
            SoftCard(
              color: scheme.primary.withValues(alpha: 0.07),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.favorite_rounded,
                        size: 18,
                        color: scheme.primary,
                      ),
                      const SizedBox(width: 8),
                      Text('Grateful for', style: theme.textTheme.titleSmall),
                    ],
                  ),
                  TextField(
                    controller: _gratitude,
                    maxLines: null,
                    minLines: 3,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: borderless.copyWith(
                      hintText: 'Three good things from today',
                    ),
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
