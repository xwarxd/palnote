import 'package:intl/intl.dart';

import '../core/utils/date_utils.dart';
import '../data/models/task_item.dart';
import 'ics_codec.dart';

/// Builds "add to Google Calendar" links. Opening one shows Google
/// Calendar's own event screen, so PalNote needs no Google sign-in.
abstract final class CalendarLinks {
  static final DateFormat _dt = DateFormat("yyyyMMdd'T'HHmmss");
  static final DateFormat _d = DateFormat('yyyyMMdd');

  static Uri googleCalendar(TaskItem task, {DateTime? onDate}) {
    final day = onDate ?? task.date;
    final String dates;
    if (task.startMinutes == null) {
      dates = '${_d.format(day)}/${_d.format(DateUtil.addDays(day, 1))}';
    } else {
      final start = DateUtil.atMinutes(day, task.startMinutes!);
      final end = start.add(Duration(minutes: task.durationMinutes ?? 30));
      dates = '${_dt.format(start)}/${_dt.format(end)}';
    }
    final params = <String, String>{
      'action': 'TEMPLATE',
      'text': task.title,
      'dates': dates,
      if (task.notes.trim().isNotEmpty) 'details': task.notes,
    };
    final rrule = IcsCodec.rruleFor(task);
    if (rrule != null) params['recur'] = 'RRULE:$rrule';
    return Uri.https('calendar.google.com', '/calendar/render', params);
  }
}
