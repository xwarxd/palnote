import 'dart:async';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../core/utils/date_utils.dart';
import '../data/db/app_database.dart';
import '../data/models/activity.dart';
import '../data/models/occurrence.dart';
import '../data/models/task_item.dart';
import '../data/repositories/repositories.dart';
import '../core/utils/ids.dart';
import 'check_in_planner.dart';
import 'reminder_planner.dart';
import 'settings_store.dart';

/// Permission state shown on the settings and onboarding screens.
class ReminderPermissions {
  const ReminderPermissions({
    required this.notifications,
    required this.exactAlarms,
  });

  final bool notifications;
  final bool exactAlarms;

  bool get allGranted => notifications && exactAlarms;
}

/// What the rest of the app needs from the notification system. A no-op
/// implementation is used in tests.
abstract class ReminderService {
  /// Taps on task notifications while the app runs.
  Stream<ReminderPayload> get taps;

  Future<void> init();

  /// The notification that launched the app, if any.
  Future<ReminderPayload?> launchPayload();

  Future<void> syncTask(TaskItem task, bool Function(String dateKey) isHandled);
  Future<void> cancelTask(String taskId);
  Future<void> syncAll(
    List<TaskItem> tasks,
    bool Function(String taskId, String dateKey) isHandled,
  );
  Future<void> snooze(TaskItem task, DateTime occurrence, int minutes);

  Future<void> scheduleFocusEnd(DateTime at, String title, String body);
  Future<void> cancelFocusEnd();
  Future<void> setDailyReview({required bool enabled, required int minutes});

  /// Replaces all pending check-in prompts with [slots].
  Future<void> syncCheckIns(List<CheckInSlot> slots, {bool use24h = false});

  /// Tells the user when the planned time for [task] has been used up.
  Future<void> scheduleTimeUp(TaskItem task, DateTime day, DateTime at);
  Future<void> cancelTimeUp();
  Future<void> showTest();

  Future<ReminderPermissions> permissions();
  Future<void> requestPermissions();

  /// Full-screen alarms need an extra permission on Android 14 and later.
  Future<void> requestFullScreenPermission();
}

class NoopReminderService implements ReminderService {
  final List<String> log = [];

  @override
  Stream<ReminderPayload> get taps => const Stream.empty();
  @override
  Future<void> init() async {}
  @override
  Future<ReminderPayload?> launchPayload() async => null;
  @override
  Future<void> syncTask(TaskItem task, bool Function(String) isHandled) async =>
      log.add('sync:${task.id}');
  @override
  Future<void> cancelTask(String taskId) async => log.add('cancel:$taskId');
  @override
  Future<void> syncAll(
    List<TaskItem> tasks,
    bool Function(String, String) isHandled,
  ) async => log.add('syncAll:${tasks.length}');
  @override
  Future<void> snooze(TaskItem task, DateTime occurrence, int minutes) async =>
      log.add('snooze:${task.id}:$minutes');
  @override
  Future<void> scheduleFocusEnd(DateTime at, String title, String body) async =>
      log.add('focus');
  @override
  Future<void> cancelFocusEnd() async => log.add('focusCancel');
  @override
  Future<void> setDailyReview({
    required bool enabled,
    required int minutes,
  }) async => log.add('review:$enabled');
  @override
  Future<void> syncCheckIns(List<CheckInSlot> slots, {bool use24h = false}) async {
    lastCheckIns = slots;
    log.add('checkIns:${slots.length}');
  }

  List<CheckInSlot> lastCheckIns = const [];
  @override
  Future<void> scheduleTimeUp(TaskItem task, DateTime day, DateTime at) async =>
      log.add('timeUp:${task.id}');
  @override
  Future<void> cancelTimeUp() async => log.add('timeUpCancel');
  @override
  Future<void> showTest() async {}
  @override
  Future<ReminderPermissions> permissions() async =>
      const ReminderPermissions(notifications: true, exactAlarms: true);
  @override
  Future<void> requestPermissions() async {}
  @override
  Future<void> requestFullScreenPermission() async {}
}

const String _actionDone = 'done';
const String _actionSnooze = 'snooze';
const String _actionStart = 'start';
const String _actionStill = 'still';

const String _remindersChannel = 'palnote_reminders';
const String _alarmsChannel = 'palnote_alarms';
const String _focusChannel = 'palnote_focus';
const String _reviewChannel = 'palnote_review';
const String _checkInChannel = 'palnote_checkins';

const String _smallIcon = 'ic_notification';

/// Handles "Mark done" and "Snooze" pressed on a notification while the app
/// is not in the foreground. Runs in a background isolate.
@pragma('vm:entry-point')
Future<void> onBackgroundNotificationResponse(
  NotificationResponse response,
) async {
  DartPluginRegistrant.ensureInitialized();
  final payload = ReminderPayload.decode(response.payload);
  if (payload == null) return;
  // "Still on it" needs nothing; the notification is simply dismissed.
  if (response.actionId == _actionStill || !payload.hasTask) return;
  AppDatabase? database;
  try {
    database = await AppDatabase.open();
    final repos = Repositories(database);
    final task = await repos.tasks.byId(payload.taskId);
    if (task == null) return;
    final date = payload.occurrenceDate(DateTime.now());
    final now = DateTime.now();
    if (payload.checkIn && response.actionId == _actionStart) {
      await repos.activities.endRunning(now);
      await repos.activities.upsert(
        Activity(
          id: newId(),
          title: task.title,
          start: now,
          taskId: task.id,
          dateKey: DateUtil.key(date),
          categoryId: task.categoryId,
        ),
      );
    } else if (response.actionId == _actionDone) {
      await repos.activities.endRunningFor(task.id, now);
      await repos.tasks.setOccurrence(
        TaskOccurrence(
          taskId: task.id,
          dateKey: DateUtil.key(date),
          status: OccurrenceStatus.done,
          updatedAt: DateTime.now(),
        ),
      );
    } else if (response.actionId == _actionSnooze) {
      final prefs = await SharedPreferences.getInstance();
      final minutes = prefs.getInt(SettingsStore.snoozeKey) ?? 10;
      final plugin = FlutterLocalNotificationsPlugin();
      final at = DateTime.now().add(Duration(minutes: minutes));
      await plugin.zonedSchedule(
        id: ReminderPlanner.snoozeId(task.id),
        title: task.title,
        body: 'Snoozed for $minutes min',
        scheduledDate: tz.TZDateTime.from(at, tz.UTC),
        notificationDetails: LocalReminderService.detailsFor(task.alarmStyle),
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        payload: ReminderPayload(
          taskId: task.id,
          dateKey: DateUtil.key(date),
        ).encode(),
      );
    }
  } catch (e) {
    debugPrint('PalNote background action failed: $e');
  } finally {
    await database?.close();
  }
}

/// [ReminderService] backed by flutter_local_notifications.
class LocalReminderService implements ReminderService {
  LocalReminderService({this.use24h = false});

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  final StreamController<ReminderPayload> _taps =
      StreamController<ReminderPayload>.broadcast();
  bool use24h;
  bool _ready = false;

  AndroidFlutterLocalNotificationsPlugin? get _android => _plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  @override
  Stream<ReminderPayload> get taps => _taps.stream;

  @override
  Future<void> init() async {
    tz_data.initializeTimeZones();
    try {
      final info = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(info.identifier));
    } catch (e) {
      debugPrint('PalNote: could not read time zone ($e); using UTC offsets');
    }
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings(_smallIcon),
      ),
      onDidReceiveNotificationResponse: _onForegroundResponse,
      onDidReceiveBackgroundNotificationResponse:
          onBackgroundNotificationResponse,
    );
    final android = _android;
    if (android != null) {
      await android.createNotificationChannel(
        const AndroidNotificationChannel(
          _remindersChannel,
          'Task reminders',
          description: 'Reminders for planned tasks',
          importance: Importance.high,
        ),
      );
      await android.createNotificationChannel(
        AndroidNotificationChannel(
          _alarmsChannel,
          'Alarms',
          description: 'Loud full-screen alarms for important tasks',
          importance: Importance.max,
          sound: const UriAndroidNotificationSound(
            'content://settings/system/alarm_alert',
          ),
          audioAttributesUsage: AudioAttributesUsage.alarm,
          vibrationPattern: Int64List.fromList([0, 600, 400, 600, 400, 600]),
          bypassDnd: true,
        ),
      );
      await android.createNotificationChannel(
        const AndroidNotificationChannel(
          _focusChannel,
          'Focus timer',
          description: 'Tells you when a focus session or break ends',
          importance: Importance.high,
        ),
      );
      await android.createNotificationChannel(
        const AndroidNotificationChannel(
          _checkInChannel,
          'Check-ins',
          description: 'What are you doing right now?',
        ),
      );
      await android.createNotificationChannel(
        const AndroidNotificationChannel(
          _reviewChannel,
          'Daily review',
          description: 'Evening prompt to review your day and journal',
        ),
      );
    }
    _ready = true;
  }

  void _onForegroundResponse(NotificationResponse response) {
    final payload = ReminderPayload.decode(response.payload);
    if (payload != null) _taps.add(payload);
  }

  @override
  Future<ReminderPayload?> launchPayload() async {
    final details = await _plugin.getNotificationAppLaunchDetails();
    if (details == null || !details.didNotificationLaunchApp) return null;
    return ReminderPayload.decode(details.notificationResponse?.payload);
  }

  static NotificationDetails detailsFor(AlarmStyle style) {
    const actions = [
      AndroidNotificationAction(_actionDone, 'Mark done'),
      AndroidNotificationAction(_actionSnooze, 'Snooze'),
    ];
    if (style == AlarmStyle.alarm) {
      return NotificationDetails(
        android: AndroidNotificationDetails(
          _alarmsChannel,
          'Alarms',
          channelDescription: 'Loud full-screen alarms for important tasks',
          icon: _smallIcon,
          importance: Importance.max,
          priority: Priority.max,
          category: AndroidNotificationCategory.alarm,
          fullScreenIntent: true,
          audioAttributesUsage: AudioAttributesUsage.alarm,
          sound: const UriAndroidNotificationSound(
            'content://settings/system/alarm_alert',
          ),
          // FLAG_INSISTENT: keep ringing until the user reacts.
          additionalFlags: Int32List.fromList([4]),
          timeoutAfter: const Duration(minutes: 10).inMilliseconds,
          visibility: NotificationVisibility.public,
          actions: actions,
        ),
      );
    }
    return const NotificationDetails(
      android: AndroidNotificationDetails(
        _remindersChannel,
        'Task reminders',
        channelDescription: 'Reminders for planned tasks',
        icon: _smallIcon,
        importance: Importance.high,
        priority: Priority.high,
        category: AndroidNotificationCategory.reminder,
        visibility: NotificationVisibility.public,
        actions: actions,
      ),
    );
  }

  Future<AndroidScheduleMode> _mode(AlarmStyle style) async {
    final exact = await _android?.canScheduleExactNotifications() ?? false;
    if (!exact) return AndroidScheduleMode.inexactAllowWhileIdle;
    return style == AlarmStyle.alarm
        ? AndroidScheduleMode.alarmClock
        : AndroidScheduleMode.exactAllowWhileIdle;
  }

  static DateTimeComponents? _components(ReminderRepeat r) => switch (r) {
    ReminderRepeat.none => null,
    ReminderRepeat.daily => DateTimeComponents.time,
    ReminderRepeat.weekly => DateTimeComponents.dayOfWeekAndTime,
    ReminderRepeat.monthly => DateTimeComponents.dayOfMonthAndTime,
    ReminderRepeat.yearly => DateTimeComponents.dateAndTime,
  };

  @override
  Future<void> syncTask(
    TaskItem task,
    bool Function(String dateKey) isHandled,
  ) async {
    if (!_ready) return;
    await _cancelSlots(task.id, includeSnooze: false);
    await _schedule(task, isHandled);
  }

  Future<void> _schedule(
    TaskItem task,
    bool Function(String dateKey) isHandled,
  ) async {
    final planned = ReminderPlanner.plan(
      task,
      now: DateTime.now(),
      isHandled: isHandled,
    );
    if (planned.isEmpty) return;
    final mode = await _mode(task.alarmStyle);
    final details = detailsFor(task.alarmStyle);
    final body = ReminderPlanner.bodyFor(task, use24h: use24h);
    for (final p in planned) {
      try {
        await _plugin.zonedSchedule(
          id: p.id,
          title: task.title,
          body: body,
          scheduledDate: tz.TZDateTime.from(p.fireAt, tz.local),
          notificationDetails: details,
          androidScheduleMode: mode,
          matchDateTimeComponents: _components(p.repeat),
          payload: ReminderPayload(
            taskId: task.id,
            dateKey: p.occurrenceKey,
            offsetMinutes: task.reminderOffsetMinutes,
          ).encode(),
        );
      } catch (e) {
        debugPrint('PalNote: failed to schedule ${p.id}: $e');
      }
    }
  }

  Future<void> _cancelSlots(String taskId, {required bool includeSnooze}) async {
    for (final id in ReminderPlanner.idsFor(taskId)) {
      if (!includeSnooze && id == ReminderPlanner.snoozeId(taskId)) continue;
      await _plugin.cancel(id: id);
    }
  }

  @override
  Future<void> cancelTask(String taskId) async {
    if (!_ready) return;
    await _cancelSlots(taskId, includeSnooze: true);
  }

  @override
  Future<void> syncAll(
    List<TaskItem> tasks,
    bool Function(String taskId, String dateKey) isHandled,
  ) async {
    if (!_ready) return;
    // Clear every pending task reminder (except snoozes of existing tasks)
    // in one pass, then schedule afresh. Cheaper than cancelling each task's
    // slots one by one, and also drops reminders of deleted tasks.
    final known = {for (final t in tasks) t.id};
    var cleared = false;
    try {
      final pending = await _plugin.pendingNotificationRequests();
      for (final req in pending) {
        final payload = ReminderPayload.decode(req.payload);
        if (payload == null) continue;
        // Check-ins and the time-up notice are managed separately.
        if (payload.checkIn || req.id == ReminderPlanner.timeUpId) continue;
        final isSnooze = req.id == ReminderPlanner.snoozeId(payload.taskId);
        if (isSnooze && known.contains(payload.taskId)) continue;
        await _plugin.cancel(id: req.id);
      }
      cleared = true;
    } catch (e) {
      debugPrint('PalNote: could not read pending notifications: $e');
    }
    for (final task in tasks) {
      if (cleared) {
        await _schedule(task, (key) => isHandled(task.id, key));
      } else {
        await syncTask(task, (key) => isHandled(task.id, key));
      }
    }
  }

  @override
  Future<void> snooze(TaskItem task, DateTime occurrence, int minutes) async {
    if (!_ready) return;
    final at = DateTime.now().add(Duration(minutes: minutes));
    await _plugin.zonedSchedule(
      id: ReminderPlanner.snoozeId(task.id),
      title: task.title,
      body: 'Snoozed for $minutes min',
      scheduledDate: tz.TZDateTime.from(at, tz.local),
      notificationDetails: detailsFor(task.alarmStyle),
      androidScheduleMode: await _mode(task.alarmStyle),
      payload: ReminderPayload(
        taskId: task.id,
        dateKey: DateUtil.key(occurrence),
      ).encode(),
    );
  }

  @override
  Future<void> scheduleFocusEnd(DateTime at, String title, String body) async {
    if (!_ready) return;
    await _plugin.zonedSchedule(
      id: ReminderPlanner.focusId,
      title: title,
      body: body,
      scheduledDate: tz.TZDateTime.from(at, tz.local),
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          _focusChannel,
          'Focus timer',
          icon: _smallIcon,
          importance: Importance.high,
          priority: Priority.high,
        ),
      ),
      androidScheduleMode: await _mode(AlarmStyle.notification),
    );
  }

  @override
  Future<void> cancelFocusEnd() async {
    if (!_ready) return;
    await _plugin.cancel(id: ReminderPlanner.focusId);
  }

  @override
  Future<void> setDailyReview({
    required bool enabled,
    required int minutes,
  }) async {
    if (!_ready) return;
    await _plugin.cancel(id: ReminderPlanner.dailyReviewId);
    if (!enabled) return;
    var at = DateUtil.atMinutes(DateUtil.today(), minutes);
    if (!at.isAfter(DateTime.now())) {
      at = DateUtil.atMinutes(DateUtil.addDays(DateUtil.today(), 1), minutes);
    }
    await _plugin.zonedSchedule(
      id: ReminderPlanner.dailyReviewId,
      title: 'How did today go?',
      body: 'Tick off what you finished and write a few lines in your journal.',
      scheduledDate: tz.TZDateTime.from(at, tz.local),
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          _reviewChannel,
          'Daily review',
          icon: _smallIcon,
        ),
      ),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      matchDateTimeComponents: DateTimeComponents.time,
    );
  }

  @override
  Future<void> syncCheckIns(List<CheckInSlot> slots, {bool use24h = false}) async {
    if (!_ready) return;
    for (var i = 0; i < CheckInPlanner.maxSlots; i++) {
      await _plugin.cancel(id: CheckInPlanner.baseId + i);
    }
    if (slots.isEmpty) return;
    final mode = await _mode(AlarmStyle.notification);
    for (final slot in slots) {
      final planned = slot.planned;
      final String? body;
      final List<AndroidNotificationAction> actions;
      if (planned != null) {
        final t = planned.task;
        final from = DateUtil.formatMinutes(t.startMinutes!, use24h: use24h);
        body = t.durationMinutes != null && t.durationMinutes! > 0
            ? 'Planned: ${t.title}, $from to ${DateUtil.formatMinutes(t.endMinutes!, use24h: use24h)}'
            : 'Planned: ${t.title} at $from';
        actions = [AndroidNotificationAction(_actionStart, 'Doing ${_short(t.title)}')];
      } else if (slot.stillOn != null) {
        body = 'Still on ${slot.stillOn}?';
        actions = const [AndroidNotificationAction(_actionStill, 'Still on it')];
      } else {
        body = null;
        actions = const [];
      }
      try {
        await _plugin.zonedSchedule(
          id: slot.id,
          title: 'What are you doing right now?',
          body: body,
          scheduledDate: tz.TZDateTime.from(slot.at, tz.local),
          notificationDetails: NotificationDetails(
            android: AndroidNotificationDetails(
              _checkInChannel,
              'Check-ins',
              icon: _smallIcon,
              category: AndroidNotificationCategory.reminder,
              timeoutAfter: const Duration(minutes: 45).inMilliseconds,
              actions: actions,
            ),
          ),
          androidScheduleMode: mode,
          payload: ReminderPayload.checkIn(
            taskId: planned?.task.id ?? '',
            dateKey: planned?.dateKey,
          ).encode(),
        );
      } catch (e) {
        debugPrint('PalNote: failed to schedule check-in: $e');
      }
    }
  }

  static String _short(String title) =>
      title.length <= 22 ? title : '${title.substring(0, 21)}…';

  @override
  Future<void> scheduleTimeUp(TaskItem task, DateTime day, DateTime at) async {
    if (!_ready) return;
    await _plugin.cancel(id: ReminderPlanner.timeUpId);
    final planned = DateUtil.formatDuration(task.durationMinutes ?? 0);
    await _plugin.zonedSchedule(
      id: ReminderPlanner.timeUpId,
      title: task.title,
      body: '$planned done',
      scheduledDate: tz.TZDateTime.from(at, tz.local),
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          _remindersChannel,
          'Task reminders',
          icon: _smallIcon,
          importance: Importance.high,
          priority: Priority.high,
          actions: [AndroidNotificationAction(_actionDone, 'Mark done')],
        ),
      ),
      androidScheduleMode: await _mode(AlarmStyle.notification),
      payload: ReminderPayload(taskId: task.id, dateKey: DateUtil.key(day)).encode(),
    );
  }

  @override
  Future<void> cancelTimeUp() async {
    if (!_ready) return;
    await _plugin.cancel(id: ReminderPlanner.timeUpId);
  }

  @override
  Future<void> showTest() async {
    if (!_ready) return;
    await _plugin.show(
      id: 1,
      title: 'PalNote reminders work',
      body: 'This is how your task reminders will look.',
      notificationDetails: detailsFor(AlarmStyle.notification),
    );
  }

  @override
  Future<ReminderPermissions> permissions() async {
    final android = _android;
    if (android == null) {
      return const ReminderPermissions(notifications: true, exactAlarms: true);
    }
    final notifications = await android.areNotificationsEnabled() ?? false;
    final exact = await android.canScheduleExactNotifications() ?? false;
    return ReminderPermissions(notifications: notifications, exactAlarms: exact);
  }

  @override
  Future<void> requestPermissions() async {
    final android = _android;
    if (android == null) return;
    await android.requestNotificationsPermission();
    if (!(await android.canScheduleExactNotifications() ?? true)) {
      await android.requestExactAlarmsPermission();
    }
  }

  @override
  Future<void> requestFullScreenPermission() async {
    await _android?.requestFullScreenIntentPermission();
  }
}
