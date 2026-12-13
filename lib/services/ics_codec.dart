import 'package:intl/intl.dart';

import '../core/utils/date_utils.dart';
import '../core/utils/ids.dart';
import '../data/models/recurrence.dart';
import '../data/models/task_item.dart';

/// Converts tasks to and from iCalendar (.ics) files.
///
/// This is how PalNote works with Google Calendar without a login: export an
/// .ics file and open it with Google Calendar, or export a calendar from
/// Google Calendar and import it here.
abstract final class IcsCodec {
  static final DateFormat _local = DateFormat("yyyyMMdd'T'HHmmss");
  static final DateFormat _dateOnly = DateFormat('yyyyMMdd');

  static String encode(List<TaskItem> tasks, {DateTime? now}) {
    final stamp = _utc(now ?? DateTime.now());
    final out = StringBuffer()
      ..write('BEGIN:VCALENDAR\r\n')
      ..write('VERSION:2.0\r\n')
      ..write('PRODID:-//PalNote//Day Planner//EN\r\n')
      ..write('CALSCALE:GREGORIAN\r\n')
      ..write('METHOD:PUBLISH\r\n')
      ..write('X-WR-CALNAME:PalNote\r\n');
    for (final t in tasks) {
      _line(out, 'BEGIN:VEVENT');
      _line(out, 'UID:${t.id}@palnote');
      _line(out, 'DTSTAMP:$stamp');
      _line(out, 'SUMMARY:${escape(t.title)}');
      if (t.notes.trim().isNotEmpty) {
        _line(out, 'DESCRIPTION:${escape(t.notes)}');
      }
      if (t.startMinutes == null) {
        _line(out, 'DTSTART;VALUE=DATE:${_dateOnly.format(t.date)}');
        _line(
          out,
          'DTEND;VALUE=DATE:${_dateOnly.format(DateUtil.addDays(t.date, 1))}',
        );
      } else {
        final start = DateUtil.atMinutes(t.date, t.startMinutes!);
        final end = start.add(Duration(minutes: t.durationMinutes ?? 30));
        _line(out, 'DTSTART:${_local.format(start)}');
        _line(out, 'DTEND:${_local.format(end)}');
      }
      final rrule = rruleFor(t);
      if (rrule != null) _line(out, 'RRULE:$rrule');
      if (t.hasReminder) {
        _line(out, 'BEGIN:VALARM');
        _line(out, 'ACTION:DISPLAY');
        _line(out, 'DESCRIPTION:${escape(t.title)}');
        _line(out, 'TRIGGER:-PT${t.reminderOffsetMinutes}M');
        _line(out, 'END:VALARM');
      }
      _line(out, 'END:VEVENT');
    }
    out.write('END:VCALENDAR\r\n');
    return out.toString();
  }

  /// RRULE value for a task, or null when it does not repeat.
  static String? rruleFor(TaskItem t) {
    final r = t.recurrence;
    final String base;
    switch (r.type) {
      case RepeatType.none:
        return null;
      case RepeatType.daily:
        base = 'FREQ=DAILY';
      case RepeatType.weekly:
        final days = r.effectiveWeekdays(t.date).toList()..sort();
        base = 'FREQ=WEEKLY;BYDAY=${days.map((d) => _byDay[d - 1]).join(',')}';
      case RepeatType.monthly:
        base = 'FREQ=MONTHLY;BYMONTHDAY=${t.date.day}';
      case RepeatType.yearly:
        base = 'FREQ=YEARLY';
    }
    final withInterval = r.step > 1 ? '$base;INTERVAL=${r.step}' : base;
    if (r.endDate == null) return withInterval;
    return '$withInterval;UNTIL=${_dateOnly.format(r.endDate!)}T235959';
  }

  static const List<String> _byDay = ['MO', 'TU', 'WE', 'TH', 'FR', 'SA', 'SU'];

  static void _line(StringBuffer out, String line) {
    // Fold lines longer than 75 characters, as RFC 5545 requires.
    var rest = line;
    var first = true;
    while (rest.length > 74) {
      final cut = first ? 75 : 74;
      out.write(rest.substring(0, cut));
      out.write('\r\n ');
      rest = rest.substring(cut);
      first = false;
    }
    out.write(rest);
    out.write('\r\n');
  }

  static String _utc(DateTime d) =>
      "${DateFormat("yyyyMMdd'T'HHmmss").format(d.toUtc())}Z";

  static String escape(String text) => text
      .replaceAll('\\', '\\\\')
      .replaceAll(';', '\\;')
      .replaceAll(',', '\\,')
      .replaceAll('\r\n', '\\n')
      .replaceAll('\n', '\\n');

  static String unescape(String text) {
    final out = StringBuffer();
    for (var i = 0; i < text.length; i++) {
      final c = text[i];
      if (c == '\\' && i + 1 < text.length) {
        final n = text[i + 1];
        out.write(switch (n) {
          'n' || 'N' => '\n',
          _ => n,
        });
        i++;
      } else {
        out.write(c);
      }
    }
    return out.toString();
  }

  /// Parses VEVENTs into tasks. With [fromDate], one-off events before that
  /// day and series that ended before it are skipped.
  static IcsImportResult decode(
    String source, {
    DateTime? fromDate,
    DateTime? now,
    String? categoryId,
  }) {
    final lines = _unfold(source);
    final tasks = <TaskItem>[];
    var skipped = 0;
    Map<String, _Prop>? event;
    var inAlarm = false;
    int? alarmOffset;
    final stamp = now ?? DateTime.now();

    for (final raw in lines) {
      final line = raw.trimRight();
      if (line.isEmpty) continue;
      final upper = line.toUpperCase();
      if (upper == 'BEGIN:VEVENT') {
        event = {};
        alarmOffset = null;
        continue;
      }
      if (event == null) continue;
      if (upper == 'BEGIN:VALARM') {
        inAlarm = true;
        continue;
      }
      if (upper == 'END:VALARM') {
        inAlarm = false;
        continue;
      }
      if (upper == 'END:VEVENT') {
        final task = _toTask(event, alarmOffset, stamp, categoryId);
        if (task == null) {
          skipped++;
        } else if (fromDate != null && _endsBefore(task, fromDate)) {
          skipped++;
        } else {
          tasks.add(task);
        }
        event = null;
        continue;
      }
      final prop = _Prop.parse(line);
      if (prop == null) continue;
      if (inAlarm) {
        if (prop.name == 'TRIGGER') {
          final m = _parseDurationMinutes(prop.value);
          if (m != null && m <= 0) alarmOffset ??= -m;
        }
        continue;
      }
      event.putIfAbsent(prop.name, () => prop);
    }
    return IcsImportResult(tasks, skipped);
  }

  static bool _endsBefore(TaskItem t, DateTime from) {
    final day = DateUtil.dateOnly(from);
    if (!t.repeats) return t.date.isBefore(day);
    final end = t.recurrence.endDate;
    return end != null && end.isBefore(day);
  }

  static List<String> _unfold(String source) {
    final raw = source.replaceAll('\r\n', '\n').replaceAll('\r', '\n').split('\n');
    final out = <String>[];
    for (final line in raw) {
      if ((line.startsWith(' ') || line.startsWith('\t')) && out.isNotEmpty) {
        out[out.length - 1] = out.last + line.substring(1);
      } else {
        out.add(line);
      }
    }
    return out;
  }

  static TaskItem? _toTask(
    Map<String, _Prop> e,
    int? alarmOffset,
    DateTime now,
    String? categoryId,
  ) {
    final startProp = e['DTSTART'];
    if (startProp == null) return null;
    final start = _parseDate(startProp);
    if (start == null) return null;
    final status = e['STATUS']?.value.toUpperCase();
    if (status == 'CANCELLED') return null;

    int? duration;
    if (!start.allDay) {
      final endProp = e['DTEND'];
      final end = endProp == null ? null : _parseDate(endProp);
      if (end != null && !end.allDay) {
        duration = end.value.difference(start.value).inMinutes;
      } else if (e['DURATION'] != null) {
        duration = _parseDurationMinutes(e['DURATION']!.value);
      }
      if (duration != null && (duration <= 0 || duration > 24 * 60)) {
        duration = null;
      }
    }

    final title = unescape(e['SUMMARY']?.value ?? '').trim();
    var notes = unescape(e['DESCRIPTION']?.value ?? '').trim();
    final location = unescape(e['LOCATION']?.value ?? '').trim();
    if (location.isNotEmpty) {
      notes = notes.isEmpty ? 'Location: $location' : '$notes\nLocation: $location';
    }

    var recurrence = const Recurrence();
    final rrule = e['RRULE']?.value;
    if (rrule != null) {
      final parsed = _parseRRule(rrule, start.value);
      if (parsed == null) {
        notes = notes.isEmpty
            ? 'Imported from a repeating event PalNote cannot repeat exactly.'
            : '$notes\n(Imported from a repeating event PalNote cannot repeat exactly.)';
      } else {
        recurrence = parsed;
      }
    }

    final startMinutes = start.allDay ? null : DateUtil.minutesOf(start.value);
    return TaskItem(
      id: newId(),
      title: title.isEmpty ? 'Untitled event' : title,
      notes: notes,
      date: DateUtil.dateOnly(start.value),
      startMinutes: startMinutes,
      durationMinutes: duration,
      categoryId: categoryId,
      recurrence: recurrence,
      reminderEnabled: alarmOffset != null && startMinutes != null,
      reminderOffsetMinutes: alarmOffset ?? 0,
      createdAt: now,
      updatedAt: now,
    );
  }

  static _IcsDate? _parseDate(_Prop prop) {
    final v = prop.value.trim();
    final isDate = prop.params['VALUE']?.toUpperCase() == 'DATE' ||
        RegExp(r'^\d{8}$').hasMatch(v);
    try {
      if (isDate) {
        return _IcsDate(
          DateTime(
            int.parse(v.substring(0, 4)),
            int.parse(v.substring(4, 6)),
            int.parse(v.substring(6, 8)),
          ),
          true,
        );
      }
      final m = RegExp(r'^(\d{4})(\d{2})(\d{2})T(\d{2})(\d{2})(\d{2})?(Z)?$')
          .firstMatch(v);
      if (m == null) return null;
      final parts = [
        for (var i = 1; i <= 6; i++) int.tryParse(m.group(i) ?? '0') ?? 0,
      ];
      if (m.group(7) == 'Z') {
        final utc = DateTime.utc(
          parts[0], parts[1], parts[2], parts[3], parts[4], parts[5],
        );
        return _IcsDate(utc.toLocal(), false);
      }
      // Floating time or a TZID time: treated as the phone's local time.
      return _IcsDate(
        DateTime(parts[0], parts[1], parts[2], parts[3], parts[4], parts[5]),
        false,
      );
    } catch (_) {
      return null;
    }
  }

  /// Parses an ISO 8601 duration such as "-PT15M" or "P1DT2H" into minutes.
  static int? _parseDurationMinutes(String value) {
    final m = RegExp(
      r'^([+-])?P(?:(\d+)W)?(?:(\d+)D)?(?:T(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?)?$',
    ).firstMatch(value.trim().toUpperCase());
    if (m == null) return null;
    int g(int i) => int.tryParse(m.group(i) ?? '') ?? 0;
    final total = g(2) * 7 * 1440 + g(3) * 1440 + g(4) * 60 + g(5) + g(6) ~/ 60;
    return m.group(1) == '-' ? -total : total;
  }

  static Recurrence? _parseRRule(String rule, DateTime start) {
    final parts = <String, String>{};
    for (final p in rule.split(';')) {
      final i = p.indexOf('=');
      if (i > 0) parts[p.substring(0, i).toUpperCase()] = p.substring(i + 1);
    }
    final interval = int.tryParse(parts['INTERVAL'] ?? '1') ?? 1;
    final freq = parts['FREQ']?.toUpperCase();
    // Intervals are supported for daily and weekly repeats only.
    if (interval < 1 || (interval != 1 && freq != 'DAILY' && freq != 'WEEKLY')) {
      return null;
    }
    final type = switch (freq) {
      'DAILY' => RepeatType.daily,
      'WEEKLY' => RepeatType.weekly,
      'MONTHLY' => RepeatType.monthly,
      'YEARLY' => RepeatType.yearly,
      _ => null,
    };
    if (type == null) return null;

    var weekdays = <int>{};
    if (parts['BYDAY'] != null) {
      for (final d in parts['BYDAY']!.split(',')) {
        final code = d.trim().toUpperCase();
        // Monthly rules like "2MO" (second Monday) are not supported.
        if (code.length != 2) return null;
        final idx = _byDay.indexOf(code);
        if (idx >= 0) weekdays.add(idx + 1);
      }
      if (type == RepeatType.daily) {
        // FREQ=DAILY;BYDAY=MO,TU is effectively weekly.
        if (interval != 1) return null;
        return _withEnd(
          Recurrence(type: RepeatType.weekly, weekdays: weekdays),
          parts,
          start,
          weekdays.length,
        );
      }
      if (type != RepeatType.weekly) return null;
    }
    if (type == RepeatType.weekly && weekdays.isEmpty) {
      weekdays = {start.weekday};
    }
    return _withEnd(
      Recurrence(type: type, weekdays: weekdays, interval: interval),
      parts,
      start,
      weekdays.isEmpty ? 1 : weekdays.length,
    );
  }

  static Recurrence _withEnd(
    Recurrence r,
    Map<String, String> parts,
    DateTime start,
    int perWeek,
  ) {
    final until = parts['UNTIL'];
    if (until != null && until.length >= 8) {
      final d = DateTime.tryParse(
        '${until.substring(0, 4)}-${until.substring(4, 6)}-${until.substring(6, 8)}',
      );
      if (d != null) return r.copyWith(endDate: d);
    }
    final count = int.tryParse(parts['COUNT'] ?? '');
    if (count != null && count > 0) {
      // Walk forward to the last occurrence.
      var found = 0;
      var day = DateUtil.dateOnly(start);
      for (var i = 0; i < 365 * 20; i++) {
        if (r.occursOn(start, day)) {
          found++;
          if (found == count) return r.copyWith(endDate: day);
        }
        day = DateUtil.addDays(day, 1);
      }
    }
    return r;
  }
}

class IcsImportResult {
  const IcsImportResult(this.tasks, this.skipped);
  final List<TaskItem> tasks;
  final int skipped;
}

class _IcsDate {
  const _IcsDate(this.value, this.allDay);
  final DateTime value;
  final bool allDay;
}

class _Prop {
  const _Prop(this.name, this.params, this.value);
  final String name;
  final Map<String, String> params;
  final String value;

  static _Prop? parse(String line) {
    // The value starts after the first colon that is not inside quotes.
    var inQuotes = false;
    var colon = -1;
    for (var i = 0; i < line.length; i++) {
      final c = line[i];
      if (c == '"') inQuotes = !inQuotes;
      if (c == ':' && !inQuotes) {
        colon = i;
        break;
      }
    }
    if (colon <= 0) return null;
    final head = line.substring(0, colon).split(';');
    final params = <String, String>{};
    for (final p in head.skip(1)) {
      final i = p.indexOf('=');
      if (i > 0) {
        params[p.substring(0, i).toUpperCase()] =
            p.substring(i + 1).replaceAll('"', '');
      }
    }
    return _Prop(head.first.toUpperCase(), params, line.substring(colon + 1));
  }
}
