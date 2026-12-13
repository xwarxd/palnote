import 'package:intl/intl.dart';

/// Date helpers used across PalNote.
///
/// Days are identified by a "date key" string (`yyyy-MM-dd`). Keys sort
/// lexicographically in date order and are independent of time zones, which
/// keeps storage and comparisons simple.
abstract final class DateUtil {
  static final DateFormat _keyFormat = DateFormat('yyyy-MM-dd');

  /// Midnight of [d] in local time.
  static DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  static DateTime today() => dateOnly(DateTime.now());

  static String key(DateTime d) => _keyFormat.format(d);

  static DateTime parseKey(String key) {
    final parts = key.split('-');
    return DateTime(
      int.parse(parts[0]),
      int.parse(parts[1]),
      int.parse(parts[2]),
    );
  }

  static bool isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  /// Adds whole calendar days, safe across daylight-saving changes.
  static DateTime addDays(DateTime d, int days) =>
      DateTime(d.year, d.month, d.day + days);

  static int daysInMonth(int year, int month) =>
      DateTime(year, month + 1, 0).day;

  /// Start of the week containing [d]. [firstWeekday] uses DateTime constants.
  static DateTime startOfWeek(DateTime d, {int firstWeekday = DateTime.monday}) {
    final day = dateOnly(d);
    final diff = (day.weekday - firstWeekday + 7) % 7;
    return addDays(day, -diff);
  }

  /// Number of calendar days from [a] to [b] (positive when b is later).
  static int daysBetween(DateTime a, DateTime b) {
    final ua = DateTime.utc(a.year, a.month, a.day);
    final ub = DateTime.utc(b.year, b.month, b.day);
    return ub.difference(ua).inDays;
  }

  /// [date] at [minutes] past midnight.
  static DateTime atMinutes(DateTime date, int minutes) =>
      DateTime(date.year, date.month, date.day, 0, minutes);

  static int minutesOf(DateTime d) => d.hour * 60 + d.minute;

  /// "9:30 AM" / "09:30" depending on [use24h].
  static String formatMinutes(int minutes, {bool use24h = false}) {
    final h = (minutes ~/ 60) % 24;
    final m = minutes % 60;
    if (use24h) {
      return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';
    }
    final period = h < 12 ? 'AM' : 'PM';
    final h12 = h % 12 == 0 ? 12 : h % 12;
    return '$h12:${m.toString().padLeft(2, '0')} $period';
  }

  /// "1h 30m", "45m", "2h".
  static String formatDuration(int minutes) {
    if (minutes < 60) return '${minutes}m';
    final h = minutes ~/ 60;
    final m = minutes % 60;
    return m == 0 ? '${h}h' : '${h}h ${m}m';
  }

  /// "Today", "Tomorrow", "Yesterday" or a short date such as "Mon, 14 Dec".
  static String relativeLabel(DateTime d, {DateTime? now}) {
    final base = dateOnly(now ?? DateTime.now());
    final diff = daysBetween(base, d);
    if (diff == 0) return 'Today';
    if (diff == 1) return 'Tomorrow';
    if (diff == -1) return 'Yesterday';
    final sameYear = d.year == base.year;
    return DateFormat(sameYear ? 'EEE, d MMM' : 'EEE, d MMM yyyy').format(d);
  }

  static String weekdayShort(int weekday) =>
      const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'][weekday - 1];

  static String weekdayLetter(int weekday) =>
      const ['M', 'T', 'W', 'T', 'F', 'S', 'S'][weekday - 1];

  /// Weekdays in display order for the given first day of the week.
  static List<int> orderedWeekdays(int firstWeekday) =>
      List.generate(7, (i) => (firstWeekday - 1 + i) % 7 + 1);

  static String greeting([DateTime? now]) {
    final h = (now ?? DateTime.now()).hour;
    if (h < 5) return 'Good night';
    if (h < 12) return 'Good morning';
    if (h < 17) return 'Good afternoon';
    return 'Good evening';
  }
}
