import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_icons.dart';
import '../../core/utils/date_utils.dart';
import '../../data/models/routine.dart';
import '../../state/planner_controller.dart';
import '../../state/routines_controller.dart';
import '../../state/settings_controller.dart';
import '../widgets/common.dart';
import 'routines_screen.dart';

/// Applies a routine to one day, or to a range of days filtered by weekday
/// (for example "Workday" on Mon to Fri for the next 4 weeks).
class ApplyRoutineSheet extends StatefulWidget {
  const ApplyRoutineSheet({super.key, required this.initialDate, this.routine});

  final DateTime initialDate;
  final Routine? routine;

  static Future<void> show(
    BuildContext context, {
    required DateTime initialDate,
    Routine? routine,
  }) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => ApplyRoutineSheet(initialDate: initialDate, routine: routine),
  );

  @override
  State<ApplyRoutineSheet> createState() => _ApplyRoutineSheetState();
}

class _ApplyRoutineSheetState extends State<ApplyRoutineSheet> {
  Routine? _routine;
  bool _range = false;
  late DateTime _from;
  late DateTime _to;
  Set<int> _weekdays = {1, 2, 3, 4, 5, 6, 7};

  @override
  void initState() {
    super.initState();
    _from = DateUtil.dateOnly(widget.initialDate);
    _to = DateUtil.addDays(_from, 27);
    if (widget.routine != null) _select(widget.routine!);
  }

  void _select(Routine r) {
    setState(() {
      _routine = r;
      if (r.weekdays.isNotEmpty) _weekdays = {...r.weekdays};
    });
  }

  List<DateTime> get _dates {
    if (!_range) return [_from];
    final out = <DateTime>[];
    for (var d = _from; !d.isAfter(_to); d = DateUtil.addDays(d, 1)) {
      if (_weekdays.contains(d.weekday)) out.add(d);
      if (out.length > 366) break;
    }
    return out;
  }

  Future<void> _apply() async {
    final routine = _routine;
    if (routine == null) return;
    final planner = context.read<PlannerController>();
    final messenger = ScaffoldMessenger.of(context);
    final dates = _dates;
    final n = await planner.applyRoutine(routine, dates);
    if (!mounted) return;
    Navigator.pop(context);
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          n == 0
              ? 'Those days already have everything from "${routine.name}"'
              : 'Added $n task${n == 1 ? '' : 's'} from "${routine.name}"',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final routines = context.watch<RoutinesController>().routines;
    final settings = context.watch<SettingsController>().value;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final count = _dates.length;

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.75,
      maxChildSize: 0.95,
      builder: (context, controller) => ListView(
        controller: controller,
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        children: [
          Text('Apply a routine', style: theme.textTheme.titleLarge),
          const SizedBox(height: 4),
          Text(
            'Copies a routine\'s tasks into your plan.',
            style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 16),
          if (routines.isEmpty)
            SoftCard(
              child: Column(
                children: [
                  const Text('You have no routines yet.'),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    children: [
                      OutlinedButton(
                        onPressed: () => context.read<RoutinesController>().addSamples(),
                        child: const Text('Add examples'),
                      ),
                      FilledButton(
                        onPressed: () {
                          Navigator.pop(context);
                          RoutineEditorScreen.open(context);
                        },
                        child: const Text('Create one'),
                      ),
                    ],
                  ),
                ],
              ),
            )
          else
            for (final r in routines)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Card(
                  color: _routine?.id == r.id ? r.colorValue.toColor().withValues(alpha: 0.12) : null,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                    side: BorderSide(
                      color: _routine?.id == r.id ? r.colorValue.toColor() : scheme.outlineVariant,
                      width: _routine?.id == r.id ? 1.6 : 1,
                    ),
                  ),
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: r.colorValue.toColor().withValues(alpha: 0.15),
                      child: Icon(AppIcons.of(r.iconKey), color: r.colorValue.toColor()),
                    ),
                    title: Text(r.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text('${r.items.length} tasks'),
                    trailing: _routine?.id == r.id
                        ? Icon(Icons.check_circle_rounded, color: r.colorValue.toColor())
                        : null,
                    onTap: () => _select(r),
                  ),
                ),
              ),
          const SizedBox(height: 8),
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: false, icon: Icon(Icons.today_rounded), label: Text('One day')),
              ButtonSegment(value: true, icon: Icon(Icons.date_range_rounded), label: Text('Several days')),
            ],
            selected: {_range},
            onSelectionChanged: (s) => setState(() => _range = s.first),
          ),
          const SizedBox(height: 12),
          SoftCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.event_rounded),
                  title: Text(_range ? 'From' : 'Day'),
                  trailing: Text(
                    DateUtil.relativeLabel(_from),
                    style: TextStyle(color: scheme.primary, fontWeight: FontWeight.w600),
                  ),
                  onTap: () async {
                    final d = await pickDate(context, initial: _from);
                    if (d != null) {
                      setState(() {
                        _from = d;
                        if (_to.isBefore(_from)) _to = DateUtil.addDays(_from, 6);
                      });
                    }
                  },
                ),
                if (_range) ...[
                  ListTile(
                    leading: const Icon(Icons.event_available_rounded),
                    title: const Text('To'),
                    trailing: Text(
                      DateUtil.relativeLabel(_to),
                      style: TextStyle(color: scheme.primary, fontWeight: FontWeight.w600),
                    ),
                    onTap: () async {
                      final d = await pickDate(
                        context,
                        initial: _to,
                        first: _from,
                        last: DateUtil.addDays(_from, 365),
                      );
                      if (d != null) setState(() => _to = d);
                    },
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                    child: WeekdayPicker(
                      selected: _weekdays,
                      firstWeekday: settings.firstWeekday,
                      onChanged: (d) => setState(() => _weekdays = d),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _routine == null || count == 0 ? null : _apply,
            icon: const Icon(Icons.playlist_add_check_rounded),
            label: Text(
              _routine == null
                  ? 'Choose a routine'
                  : 'Apply to $count day${count == 1 ? '' : 's'}',
            ),
          ),
        ],
      ),
    );
  }
}

extension on int {
  Color toColor() => Color(this);
}
