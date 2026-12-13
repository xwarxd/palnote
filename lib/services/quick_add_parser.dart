import '../core/utils/date_utils.dart';

/// Result of parsing a quick-add line such as
/// "Gym tomorrow at 6pm for 1h !high #health".
class QuickAddResult {
  const QuickAddResult({
    required this.title,
    this.date,
    this.startMinutes,
    this.durationMinutes,
    this.priority,
    this.categoryName,
  });

  final String title;
  final DateTime? date;
  final int? startMinutes;
  final int? durationMinutes;
  final int? priority;
  final String? categoryName;
}

/// Understands simple, natural phrases so tasks can be added in one line.
abstract final class QuickAddParser {
  static const Map<String, int> _weekdays = {
    'monday': 1, 'mon': 1,
    'tuesday': 2, 'tue': 2, 'tues': 2,
    'wednesday': 3, 'wed': 3,
    'thursday': 4, 'thu': 4, 'thur': 4, 'thurs': 4,
    'friday': 5, 'fri': 5,
    'saturday': 6, 'sat': 6,
    'sunday': 7, 'sun': 7,
  };

  static QuickAddResult parse(String input, {DateTime? now}) {
    final today = DateUtil.dateOnly(now ?? DateTime.now());
    var text = ' ${input.trim()} ';
    DateTime? date;
    int? start;
    int? duration;
    int? priority;
    String? category;

    String take(RegExp re, void Function(RegExpMatch m) onMatch) {
      final m = re.firstMatch(text);
      if (m != null) {
        onMatch(m);
        text = text.replaceRange(m.start, m.end, ' ');
      }
      return text;
    }

    // Priority: "!high", "!h", "!!!", "!medium", "!low".
    take(RegExp(r'\s(!{1,3}|!(?:high|h|medium|med|m|low|l))(?=\s)',
        caseSensitive: false), (m) {
      final v = m.group(1)!.toLowerCase();
      priority = switch (v) {
        '!!!' || '!high' || '!h' => 2,
        '!!' || '!medium' || '!med' || '!m' => 1,
        _ => 0,
      };
    });

    // Category: "#work".
    take(RegExp(r'\s#([\w-]+)(?=\s)'), (m) => category = m.group(1));

    // Duration: "for 30m", "for 1h", "for 1.5 hours", "for 90 min".
    take(
      RegExp(
        r'\sfor\s+(\d+(?:\.\d+)?)\s*(h|hr|hrs|hour|hours|m|min|mins|minute|minutes)(?=\s)',
        caseSensitive: false,
      ),
      (m) {
        final n = double.parse(m.group(1)!);
        final unit = m.group(2)!.toLowerCase();
        duration = unit.startsWith('h') ? (n * 60).round() : n.round();
      },
    );

    // Dates.
    take(RegExp(r'\s(today|tonight)(?=\s)', caseSensitive: false), (m) {
      date = today;
      if (m.group(1)!.toLowerCase() == 'tonight') start ??= 20 * 60;
    });
    take(RegExp(r'\s(tomorrow|tmrw|tmr)(?=\s)', caseSensitive: false),
        (m) => date = DateUtil.addDays(today, 1));
    take(RegExp(r'\sin\s+(\d+)\s+days?(?=\s)', caseSensitive: false),
        (m) => date = DateUtil.addDays(today, int.parse(m.group(1)!)));
    take(
      RegExp(
        r'\s(?:on\s+|next\s+)?(monday|mon|tuesday|tues|tue|wednesday|wed|thursday|thurs|thur|thu|friday|fri|saturday|sat|sunday|sun)(?=\s)',
        caseSensitive: false,
      ),
      (m) {
        final wd = _weekdays[m.group(1)!.toLowerCase()]!;
        var diff = (wd - today.weekday + 7) % 7;
        if (m.group(0)!.toLowerCase().contains('next') && diff == 0) diff = 7;
        date = DateUtil.addDays(today, diff);
      },
    );

    // Times: "at 6pm", "6:30 pm", "at 18:30", "at 7".
    var timeMatched = false;
    take(
      RegExp(
        r'\s(?:at\s+|@\s*)?(\d{1,2})(?::(\d{2}))?\s*(am|pm|a\.m\.|p\.m\.)(?=\s)',
        caseSensitive: false,
      ),
      (m) {
        var h = int.parse(m.group(1)!);
        final min = int.tryParse(m.group(2) ?? '0') ?? 0;
        final pm = m.group(3)!.toLowerCase().startsWith('p');
        if (h >= 1 && h <= 12 && min < 60) {
          if (h == 12) h = 0;
          start = (pm ? h + 12 : h) * 60 + min;
          timeMatched = true;
        }
      },
    );
    if (!timeMatched) {
      take(
        RegExp(r'\s(?:at\s+|@\s*)(\d{1,2})(?::(\d{2}))?(?=\s)',
            caseSensitive: false),
        (m) {
          final h = int.parse(m.group(1)!);
          final min = int.tryParse(m.group(2) ?? '0') ?? 0;
          if (h < 24 && min < 60) {
            start = h * 60 + min;
            timeMatched = true;
          }
        },
      );
    }
    if (!timeMatched) {
      take(RegExp(r'\s(\d{1,2}):(\d{2})(?=\s)'), (m) {
        final h = int.parse(m.group(1)!);
        final min = int.parse(m.group(2)!);
        if (h < 24 && min < 60) start = h * 60 + min;
      });
    }
    take(RegExp(r'\s(morning)(?=\s)', caseSensitive: false),
        (m) => start ??= 9 * 60);
    take(RegExp(r'\s(evening)(?=\s)', caseSensitive: false),
        (m) => start ??= 18 * 60);

    final title = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    return QuickAddResult(
      title: title,
      date: date,
      startMinutes: start,
      durationMinutes: duration,
      priority: priority,
      categoryName: category,
    );
  }
}
