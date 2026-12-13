import '../../core/utils/date_utils.dart';

enum RepeatType { none, daily, weekly, monthly, yearly }

/// How a task repeats. Occurrences are computed on the fly from the task's
/// start date, so a repeating task is stored once.
class Recurrence {
  const Recurrence({
    this.type = RepeatType.none,
    this.weekdays = const {},
    this.endDate,
    this.interval = 1,
  });

  const Recurrence.none() : this();

  factory Recurrence.weekdaysOnly() => const Recurrence(
    type: RepeatType.weekly,
    weekdays: {1, 2, 3, 4, 5},
  );

  final RepeatType type;

  /// For [RepeatType.weekly]: the days it repeats on (DateTime.monday = 1).
  /// When empty, the start date's weekday is used.
  final Set<int> weekdays;

  /// Last day (inclusive) an occurrence may fall on, if any.
  final DateTime? endDate;

  /// Repeat every [interval] days (daily) or weeks (weekly). Monthly and
  /// yearly repeats always use 1.
  final int interval;

  bool get repeats => type != RepeatType.none;

  /// The interval that applies to this type, never below 1.
  int get step =>
      (type == RepeatType.daily || type == RepeatType.weekly) && interval > 1
          ? interval
          : 1;

  /// Whether a task starting on [start] has an occurrence on [day].
  bool occursOn(DateTime start, DateTime day) {
    final s = DateUtil.dateOnly(start);
    final d = DateUtil.dateOnly(day);
    if (d.isBefore(s)) return false;
    if (endDate != null && d.isAfter(DateUtil.dateOnly(endDate!))) {
      return false;
    }
    switch (type) {
      case RepeatType.none:
        return DateUtil.isSameDay(s, d);
      case RepeatType.daily:
        return DateUtil.daysBetween(s, d) % step == 0;
      case RepeatType.weekly:
        final days = effectiveWeekdays(s);
        if (!days.contains(d.weekday)) return false;
        if (step == 1) return true;
        // Weeks run Monday to Sunday; the start date's week is week 0.
        final weeks = DateUtil.daysBetween(
              DateUtil.startOfWeek(s),
              DateUtil.startOfWeek(d),
            ) ~/
            7;
        return weeks % step == 0;
      case RepeatType.monthly:
        return d.day == _clampDay(s.day, d.year, d.month);
      case RepeatType.yearly:
        if (d.month != s.month) return false;
        return d.day == _clampDay(s.day, d.year, d.month);
    }
  }

  Set<int> effectiveWeekdays(DateTime start) =>
      weekdays.isEmpty ? {start.weekday} : weekdays;

  /// First occurrence on or after [from], searching at most [maxDays] ahead.
  DateTime? nextOccurrence(DateTime start, DateTime from, {int maxDays = 400}) {
    var d = DateUtil.dateOnly(from);
    final s = DateUtil.dateOnly(start);
    if (d.isBefore(s)) d = s;
    for (var i = 0; i <= maxDays; i++) {
      final day = DateUtil.addDays(d, i);
      if (endDate != null && day.isAfter(DateUtil.dateOnly(endDate!))) {
        return null;
      }
      if (occursOn(s, day)) return day;
      if (!repeats) return null;
    }
    return null;
  }

  static int _clampDay(int day, int year, int month) {
    final max = DateUtil.daysInMonth(year, month);
    return day > max ? max : day;
  }

  String describe(DateTime start) {
    final end = endDate == null ? '' : ' until ${DateUtil.relativeLabel(endDate!)}';
    switch (type) {
      case RepeatType.none:
        return 'Does not repeat';
      case RepeatType.daily:
        if (step == 2) return 'Every other day$end';
        if (step > 2) return 'Every $step days$end';
        return 'Every day$end';
      case RepeatType.weekly:
        final days = effectiveWeekdays(start).toList()..sort();
        final String which;
        if (days.length == 7) {
          which = 'day';
        } else if (_sameSet(days, [1, 2, 3, 4, 5])) {
          which = 'weekday';
        } else if (_sameSet(days, [6, 7])) {
          which = 'weekend';
        } else {
          which = days.map(DateUtil.weekdayShort).join(', ');
        }
        if (step == 1) return 'Every $which$end';
        final weeks = step == 2 ? 'Every other week' : 'Every $step weeks';
        return '$weeks on ${days.length == 7 ? 'every day' : which}$end';
      case RepeatType.monthly:
        return 'Every month on day ${start.day}$end';
      case RepeatType.yearly:
        return 'Every year$end';
    }
  }

  static bool _sameSet(List<int> a, List<int> b) =>
      a.length == b.length && a.toSet().containsAll(b);

  Recurrence copyWith({
    RepeatType? type,
    Set<int>? weekdays,
    DateTime? endDate,
    bool clearEndDate = false,
    int? interval,
  }) => Recurrence(
    type: type ?? this.type,
    weekdays: weekdays ?? this.weekdays,
    endDate: clearEndDate ? null : (endDate ?? this.endDate),
    interval: interval ?? this.interval,
  );

  Map<String, Object?> toJson() => {
    'type': type.name,
    'weekdays': (weekdays.toList()..sort()),
    'endDate': endDate == null ? null : DateUtil.key(endDate!),
    if (step > 1) 'interval': step,
  };

  factory Recurrence.fromJson(Map<String, Object?>? json) {
    if (json == null) return const Recurrence();
    final typeName = json['type'] as String? ?? 'none';
    return Recurrence(
      type: RepeatType.values.firstWhere(
        (t) => t.name == typeName,
        orElse: () => RepeatType.none,
      ),
      weekdays: ((json['weekdays'] as List?) ?? const [])
          .map((e) => (e as num).toInt())
          .where((d) => d >= 1 && d <= 7)
          .toSet(),
      endDate: json['endDate'] == null
          ? null
          : DateUtil.parseKey(json['endDate'] as String),
      interval: ((json['interval'] as num?)?.toInt() ?? 1).clamp(1, 365),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is Recurrence &&
      other.type == type &&
      other.weekdays.length == weekdays.length &&
      other.weekdays.containsAll(weekdays) &&
      other.endDate == endDate &&
      other.step == step;

  @override
  int get hashCode =>
      Object.hash(type, Object.hashAllUnordered(weekdays), endDate, step);
}
