import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/palette.dart';
import '../../core/utils/date_utils.dart';
import '../../data/models/task_item.dart';
import '../../services/notification_service.dart';
import '../../services/settings_store.dart';
import '../../state/focus_controller.dart';
import '../../state/now_controller.dart';
import '../../state/planner_controller.dart';
import '../../state/settings_controller.dart';
import '../widgets/common.dart';
import 'task_editor_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> with WidgetsBindingObserver {
  ReminderPermissions? _perms;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _checkPermissions();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _checkPermissions();
  }

  Future<void> _checkPermissions() async {
    final p = await context.read<ReminderService>().permissions();
    if (mounted) setState(() => _perms = p);
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<SettingsController>();
    final s = controller.value;
    final reminders = context.read<ReminderService>();
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          const SectionHeader('Appearance', padding: EdgeInsets.fromLTRB(4, 8, 4, 8)),
          SoftCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Theme', style: theme.textTheme.labelLarge),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<ThemeMode>(
                    segments: const [
                      ButtonSegment(value: ThemeMode.light, icon: Icon(Icons.light_mode_outlined), label: Text('Light')),
                      ButtonSegment(value: ThemeMode.dark, icon: Icon(Icons.dark_mode_outlined), label: Text('Dark')),
                      ButtonSegment(value: ThemeMode.system, icon: Icon(Icons.brightness_auto_outlined), label: Text('Auto')),
                    ],
                    selected: {s.themeMode},
                    onSelectionChanged: (v) => controller.update((x) => x.copyWith(themeMode: v.first)),
                  ),
                ),
                const SizedBox(height: 16),
                Text('Accent colour', style: theme.textTheme.labelLarge),
                const SizedBox(height: 10),
                ColorChoice(
                  colors: Palette.accents.map((a) => a.color).toList(),
                  selected: s.accentIndex,
                  onSelected: (i) => controller.update((x) => x.copyWith(accentIndex: i)),
                ),
                const SizedBox(height: 6),
                Text(
                  Palette.accents[s.accentIndex.clamp(0, Palette.accents.length - 1)].name,
                  style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                ),
              ],
            ),
          ),
          const SectionHeader('General', padding: EdgeInsets.fromLTRB(4, 20, 4, 8)),
          SoftCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.person_outline_rounded),
                  title: const Text('Your name'),
                  subtitle: s.userName.isEmpty ? null : Text(s.userName),
                  onTap: () => _editName(controller),
                ),
                SwitchListTile(
                  secondary: const Icon(Icons.schedule_rounded),
                  title: const Text('24-hour time'),
                  value: s.use24h,
                  onChanged: (v) async {
                    final planner = context.read<PlannerController>();
                    await controller.update((x) => x.copyWith(use24h: v));
                    await planner.syncAllReminders();
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.calendar_view_week_rounded),
                  title: const Text('Week starts on'),
                  trailing: DropdownButton<int>(
                    value: s.firstWeekday,
                    underline: const SizedBox.shrink(),
                    items: const [
                      DropdownMenuItem(value: DateTime.monday, child: Text('Monday')),
                      DropdownMenuItem(value: DateTime.saturday, child: Text('Saturday')),
                      DropdownMenuItem(value: DateTime.sunday, child: Text('Sunday')),
                    ],
                    onChanged: (v) {
                      if (v != null) controller.update((x) => x.copyWith(firstWeekday: v));
                    },
                  ),
                ),
                SwitchListTile(
                  secondary: const Icon(Icons.done_all_rounded),
                  title: const Text('Show completed tasks'),
                  value: s.showCompleted,
                  onChanged: (v) => controller.update((x) => x.copyWith(showCompleted: v)),
                ),
              ],
            ),
          ),
          const SectionHeader('Your day', padding: EdgeInsets.fromLTRB(4, 20, 4, 8)),
          SoftCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.wb_twilight_rounded),
                  title: const Text('Wake up'),
                  trailing: Text(DateUtil.formatMinutes(s.wakeMinutes, use24h: s.use24h), style: theme.textTheme.titleSmall),
                  onTap: () async {
                    final m = await pickTime(context, initialMinutes: s.wakeMinutes, use24h: s.use24h);
                    if (m != null) await _updateDay(controller, (x) => x.copyWith(wakeMinutes: m));
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.bedtime_outlined),
                  title: const Text('Bed time'),
                  trailing: Text(DateUtil.formatMinutes(s.bedMinutes, use24h: s.use24h), style: theme.textTheme.titleSmall),
                  onTap: () async {
                    final m = await pickTime(context, initialMinutes: s.bedMinutes, use24h: s.use24h);
                    if (m != null) await _updateDay(controller, (x) => x.copyWith(bedMinutes: m));
                  },
                ),
                SwitchListTile(
                  secondary: const Icon(Icons.radio_button_checked_rounded),
                  title: const Text('Ask what I am doing'),
                  value: s.checkInEnabled,
                  onChanged: (v) => _updateDay(controller, (x) => x.copyWith(checkInEnabled: v)),
                ),
                if (s.checkInEnabled)
                  ListTile(
                    leading: const SizedBox(width: 24),
                    title: const Text('Every'),
                    trailing: DropdownButton<int>(
                      value: const [30, 45, 60, 90, 120].contains(s.checkInEvery) ? s.checkInEvery : 60,
                      underline: const SizedBox.shrink(),
                      items: [
                        for (final m in const [30, 45, 60, 90, 120])
                          DropdownMenuItem(value: m, child: Text(DateUtil.formatDuration(m))),
                      ],
                      onChanged: (v) {
                        if (v != null) _updateDay(controller, (x) => x.copyWith(checkInEvery: v));
                      },
                    ),
                  ),
              ],
            ),
          ),
          const SectionHeader('Reminders & alarms', padding: EdgeInsets.fromLTRB(4, 20, 4, 8)),
          if (_perms != null && !_perms!.allGranted)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: SoftCard(
                color: scheme.errorContainer,
                child: Row(
                  children: [
                    Icon(Icons.warning_amber_rounded, color: scheme.onErrorContainer),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        !_perms!.notifications
                            ? 'Notifications are off, so reminders cannot ring.'
                            : 'Exact alarms are off, so reminders may arrive a few minutes late.',
                        style: TextStyle(color: scheme.onErrorContainer),
                      ),
                    ),
                    TextButton(
                      onPressed: () async {
                        await reminders.requestPermissions();
                        await _checkPermissions();
                      },
                      child: const Text('Allow'),
                    ),
                  ],
                ),
              ),
            ),
          SoftCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.notifications_active_outlined),
                  title: const Text('Default reminder'),
                  subtitle: Text(reminderOffsetLabel(s.defaultReminderOffset)),
                  onTap: () => _pickOffset(controller),
                ),
                ListTile(
                  leading: const Icon(Icons.alarm_rounded),
                  title: const Text('Default style'),
                  trailing: SegmentedButton<AlarmStyle>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(value: AlarmStyle.notification, label: Text('Notify')),
                      ButtonSegment(value: AlarmStyle.alarm, label: Text('Alarm')),
                    ],
                    selected: {s.defaultAlarmStyle},
                    onSelectionChanged: (v) {
                      controller.update((x) => x.copyWith(defaultAlarmStyle: v.first));
                      if (v.first == AlarmStyle.alarm) reminders.requestFullScreenPermission();
                    },
                  ),
                ),
                ListTile(
                  leading: const Icon(Icons.snooze_rounded),
                  title: const Text('Snooze length'),
                  trailing: DropdownButton<int>(
                    value: const [5, 10, 15, 30].contains(s.snoozeMinutes) ? s.snoozeMinutes : 10,
                    underline: const SizedBox.shrink(),
                    items: [
                      for (final m in const [5, 10, 15, 30])
                        DropdownMenuItem(value: m, child: Text('$m min')),
                    ],
                    onChanged: (v) {
                      if (v != null) controller.update((x) => x.copyWith(snoozeMinutes: v));
                    },
                  ),
                ),
                SwitchListTile(
                  secondary: const Icon(Icons.nightlight_outlined),
                  title: const Text('Evening review'),
                  subtitle: s.dailyReviewEnabled
                      ? Text(DateUtil.formatMinutes(s.dailyReviewMinutes, use24h: s.use24h))
                      : null,
                  value: s.dailyReviewEnabled,
                  onChanged: (v) async {
                    if (v) {
                      final m = await pickTime(
                        context,
                        initialMinutes: s.dailyReviewMinutes,
                        use24h: s.use24h,
                      );
                      if (m == null) return;
                      await controller.update(
                        (x) => x.copyWith(dailyReviewEnabled: true, dailyReviewMinutes: m),
                      );
                    } else {
                      await controller.update((x) => x.copyWith(dailyReviewEnabled: false));
                    }
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.notification_add_outlined),
                  title: const Text('Send a test notification'),
                  onTap: () async {
                    await reminders.requestPermissions();
                    await reminders.showTest();
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.sync_rounded),
                  title: const Text('Re-schedule all reminders'),
                  onTap: () async {
                    await context.read<PlannerController>().syncAllReminders();
                    if (context.mounted) showSnack(context, 'Reminders re-scheduled');
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              'For alarms to ring on time, some phones (Xiaomi, Oppo, Vivo, Samsung and others) need PalNote '
              'set to "No restrictions" under Battery in the system app settings.',
              style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ),
          const SectionHeader('Focus timer', padding: EdgeInsets.fromLTRB(4, 20, 4, 8)),
          SoftCard(
            padding: EdgeInsets.zero,
            child: ListTile(
              leading: const Icon(Icons.timer_outlined),
              title: const Text('Session lengths'),
              subtitle: Text(
                '${s.focusMinutes} min focus, ${s.shortBreakMinutes} min break, ${s.longBreakMinutes} min long break',
              ),
              onTap: () => _focusLengths(controller),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _updateDay(SettingsController controller, AppSettings Function(AppSettings s) change) async {
    final now = context.read<NowController>();
    await controller.update(change);
    await now.syncCheckIns();
  }

  Future<void> _editName(SettingsController controller) async {
    final text = TextEditingController(text: controller.value.userName);
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Your name'),
        content: TextField(
          controller: text,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, text.text.trim()), child: const Text('Save')),
        ],
      ),
    );
    text.dispose();
    if (name != null) await controller.update((x) => x.copyWith(userName: name));
  }

  Future<void> _pickOffset(SettingsController controller) async {
    final picked = await showModalBottomSheet<int>(
      context: context,
      builder: (sheet) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final o in kReminderOffsets)
              ListTile(
                title: Text(reminderOffsetLabel(o)),
                trailing: controller.value.defaultReminderOffset == o
                    ? const Icon(Icons.check_rounded)
                    : null,
                onTap: () => Navigator.pop(sheet, o),
              ),
          ],
        ),
      ),
    );
    if (picked != null) await controller.update((x) => x.copyWith(defaultReminderOffset: picked));
  }

  Future<void> _focusLengths(SettingsController controller) async {
    final focus = context.read<FocusController>();
    await showModalBottomSheet<void>(
      context: context,
      builder: (sheet) => StatefulBuilder(
        builder: (sheet, setSheet) {
          final s = controller.value;
          Widget row(String label, int value, int min, int max, AppSettingsSetter set) => ListTile(
            title: Text(label),
            subtitle: Slider(
              value: value.toDouble().clamp(min.toDouble(), max.toDouble()),
              min: min.toDouble(),
              max: max.toDouble(),
              divisions: max - min,
              label: '$value min',
              onChanged: (v) async {
                await controller.update((x) => set(x, v.round()));
                focus.refreshLength();
                setSheet(() {});
              },
            ),
            trailing: Text('$value min'),
          );
          return SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                row('Focus', s.focusMinutes, 5, 90, (x, v) => x.copyWith(focusMinutes: v)),
                row('Short break', s.shortBreakMinutes, 1, 30, (x, v) => x.copyWith(shortBreakMinutes: v)),
                row('Long break', s.longBreakMinutes, 5, 60, (x, v) => x.copyWith(longBreakMinutes: v)),
                const SizedBox(height: 12),
              ],
            ),
          );
        },
      ),
    );
  }
}

typedef AppSettingsSetter = AppSettings Function(AppSettings settings, int value);
