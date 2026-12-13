import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'core/theme/app_theme.dart';
import 'core/utils/date_utils.dart';
import 'data/models/occurrence.dart';
import 'data/models/task_item.dart';
import 'data/repositories/repositories.dart';
import 'services/notification_service.dart';
import 'services/reminder_planner.dart';
import 'services/settings_store.dart';
import 'state/focus_controller.dart';
import 'state/journal_controller.dart';
import 'state/notes_controller.dart';
import 'state/now_controller.dart';
import 'state/planner_controller.dart';
import 'state/routines_controller.dart';
import 'state/settings_controller.dart';
import 'ui/home_shell.dart';
import 'ui/screens/alarm_screen.dart';
import 'ui/screens/now_sheet.dart';
import 'ui/screens/onboarding_screen.dart';
import 'ui/screens/task_details_sheet.dart';

/// Wires repositories, services and controllers into the widget tree.
class PalNoteRoot extends StatelessWidget {
  const PalNoteRoot({
    super.key,
    required this.repos,
    required this.reminders,
    required this.settingsStore,
  });

  final Repositories repos;
  final ReminderService reminders;
  final SettingsStore settingsStore;

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        Provider<Repositories>.value(value: repos),
        Provider<ReminderService>.value(value: reminders),
        ChangeNotifierProvider(create: (_) => SettingsController(settingsStore, reminders)),
        ChangeNotifierProvider(
          create: (_) => PlannerController(
            tasks: repos.tasks,
            categories: repos.categories,
            reminders: reminders,
          )..load(),
        ),
        ChangeNotifierProvider(
          create: (context) => NowController(
            activities: repos.activities,
            planner: context.read<PlannerController>(),
            reminders: reminders,
            settings: () => context.read<SettingsController>().value,
          )..load(),
        ),
        ChangeNotifierProvider(create: (_) => NotesController(repos.notes)..load()),
        ChangeNotifierProvider(create: (_) => JournalController(repos.journal)..load()),
        ChangeNotifierProvider(create: (_) => RoutinesController(repos.routines)..load()),
        ChangeNotifierProvider(
          create: (context) => FocusController(
            reminders: reminders,
            store: settingsStore,
            settings: () => context.read<SettingsController>().value,
          ),
        ),
        ChangeNotifierProvider(create: (_) => ShellNavigation()),
      ],
      child: const PalNoteApp(),
    );
  }
}

class PalNoteApp extends StatefulWidget {
  const PalNoteApp({super.key});

  @override
  State<PalNoteApp> createState() => _PalNoteAppState();
}

class _PalNoteAppState extends State<PalNoteApp> with WidgetsBindingObserver {
  final _navigatorKey = GlobalKey<NavigatorState>();
  StreamSubscription<ReminderPayload>? _taps;
  DateTime _lastSync = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _lastResumeDay = DateUtil.today();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final reminders = context.read<ReminderService>();
    _taps = reminders.taps.listen(_openReminder);
    WidgetsBinding.instance.addPostFrameCallback((_) => _startup());
  }

  Future<void> _startup() async {
    final planner = context.read<PlannerController>();
    final reminders = context.read<ReminderService>();
    final settings = context.read<SettingsController>().value;
    final now = context.read<NowController>();
    if (!planner.loaded) await planner.load();
    if (!now.loaded) await now.load();
    await planner.syncAllReminders();
    await now.syncCheckIns();
    _lastSync = DateTime.now();
    await reminders.setDailyReview(
      enabled: settings.dailyReviewEnabled,
      minutes: settings.dailyReviewMinutes,
    );
    final launch = await reminders.launchPayload();
    if (launch != null) _openReminder(launch);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    final planner = context.read<PlannerController>();
    final now = context.read<NowController>();
    // Notification actions may have changed data in the background.
    final stale = DateTime.now().difference(_lastSync) > const Duration(hours: 1);
    planner.reload(resync: stale).then((_) async {
      await now.load();
      await now.syncCheckIns();
      if (stale) _lastSync = DateTime.now();
    });
    final today = DateUtil.today();
    if (!DateUtil.isSameDay(today, _lastResumeDay)) {
      // A new day started while the app was in the background.
      if (DateUtil.isSameDay(planner.selectedDate, _lastResumeDay)) {
        planner.selectDate(today);
      }
      _lastResumeDay = today;
    }
  }

  Future<void> _openReminder(ReminderPayload payload) async {
    final planner = context.read<PlannerController>();
    final shell = context.read<ShellNavigation>();
    final now = context.read<NowController>();
    if (!planner.loaded) await planner.load();
    if (payload.checkIn) {
      await now.load();
      planner.selectDate(DateUtil.today());
      shell.go(ShellTab.today);
      final ctx = _navigatorKey.currentContext;
      if (ctx != null && ctx.mounted) await NowSheet.show(ctx);
      return;
    }
    final task = planner.taskById(payload.taskId);
    final nav = _navigatorKey.currentState;
    if (task == null || nav == null) return;
    final date = payload.occurrenceDate(DateTime.now());
    if (task.alarmStyle == AlarmStyle.alarm) {
      nav.push(
        MaterialPageRoute(builder: (_) => AlarmScreen(taskId: task.id, date: date)),
      );
    } else {
      planner.selectDate(date);
      shell.go(ShellTab.today);
      final ctx = _navigatorKey.currentContext;
      if (ctx != null && ctx.mounted) {
        await TaskDetailsSheet.show(
          ctx,
          TaskInstance(
            task: task,
            date: date,
            done: planner.isDone(task.id, DateUtil.key(date)),
          ),
        );
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _taps?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsController>();
    final accent = settings.accent;
    return MaterialApp(
      title: 'PalNote',
      debugShowCheckedModeBanner: false,
      navigatorKey: _navigatorKey,
      theme: AppTheme.light(accent),
      darkTheme: AppTheme.dark(accent),
      themeMode: settings.value.themeMode,
      home: settings.value.onboardingDone ? const HomeShell() : const OnboardingScreen(),
    );
  }
}
