import '../core/utils/date_utils.dart';
import '../data/models/occurrence.dart';
import 'settings_store.dart';

/// One "What are you doing right now?" prompt.
class CheckInSlot {
  const CheckInSlot({
    required this.id,
    required this.at,
    this.planned,
    this.stillOn,
  });

  final int id;
  final DateTime at;

  /// The task planned for this moment, offered as "Doing it".
  final TaskInstance? planned;

  /// What the user said they were doing, when nothing is planned.
  final String? stillOn;

  @override
  String toString() => 'CheckInSlot($at, ${planned?.task.title}, $stillOn)';
}

/// Works out when to ask what the user is doing.
///
/// Prompts come every [AppSettings.checkInEvery] minutes from waking up to
/// bed time, over the next [days] days. None are sent while the user is
/// busy with an activity whose end is known.
abstract final class CheckInPlanner {
  static const int baseId = 64;
  static const int maxSlots = 48;

  static List<CheckInSlot> plan({
    required DateTime now,
    required AppSettings settings,
    required TaskInstance? Function(DateTime at) plannedAt,
    DateTime? busyUntil,
    String? runningTitle,
    int days = 2,
  }) {
    if (!settings.checkInEnabled) return const [];
    final every = settings.checkInEvery.clamp(15, 240);
    final slots = <CheckInSlot>[];
    // Start from yesterday so a waking day that runs past midnight counts.
    for (var d = -1; d < days && slots.length < maxSlots; d++) {
      final dayStart = DateUtil.atMinutes(
        DateUtil.addDays(DateUtil.dateOnly(now), d),
        settings.wakeMinutes,
      );
      final dayEnd = dayStart.add(Duration(minutes: settings.awakeMinutes));
      // The first prompt comes one interval after waking up.
      for (
        var at = dayStart.add(Duration(minutes: every));
        at.isBefore(dayEnd) && slots.length < maxSlots;
        at = at.add(Duration(minutes: every))
      ) {
        if (!at.isAfter(now)) continue;
        if (busyUntil != null && at.isBefore(busyUntil)) continue;
        final planned = plannedAt(at);
        slots.add(
          CheckInSlot(
            id: baseId + slots.length,
            at: at,
            planned: planned,
            stillOn: planned == null &&
                    runningTitle != null &&
                    DateUtil.isSameDay(at, now)
                ? runningTitle
                : null,
          ),
        );
      }
    }
    return slots;
  }
}
