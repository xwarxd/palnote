import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/models/task_item.dart';

/// User preferences. Immutable; change with [copyWith].
class AppSettings {
  const AppSettings({
    this.themeMode = ThemeMode.system,
    this.accentIndex = 0,
    this.use24h = false,
    this.firstWeekday = DateTime.monday,
    this.defaultReminderOffset = 10,
    this.defaultAlarmStyle = AlarmStyle.notification,
    this.snoozeMinutes = 10,
    this.onboardingDone = false,
    this.focusMinutes = 25,
    this.shortBreakMinutes = 5,
    this.longBreakMinutes = 15,
    this.showCompleted = true,
    this.userName = '',
    this.dailyReviewEnabled = false,
    this.dailyReviewMinutes = 21 * 60,
    this.wakeMinutes = 9 * 60,
    this.bedMinutes = 0,
    this.checkInEnabled = true,
    this.checkInEvery = 60,
  });

  final ThemeMode themeMode;
  final int accentIndex;
  final bool use24h;
  final int firstWeekday;
  final int defaultReminderOffset;
  final AlarmStyle defaultAlarmStyle;
  final int snoozeMinutes;
  final bool onboardingDone;
  final int focusMinutes;
  final int shortBreakMinutes;
  final int longBreakMinutes;
  final bool showCompleted;
  final String userName;

  /// Evening reminder to review the day and write in the journal.
  final bool dailyReviewEnabled;
  final int dailyReviewMinutes;

  /// When the user's day starts and ends (minutes past midnight). A bed
  /// time at or before the wake time means after midnight.
  final int wakeMinutes;
  final int bedMinutes;

  /// "What are you doing right now?" prompts, every [checkInEvery] minutes
  /// between waking up and bed time.
  final bool checkInEnabled;
  final int checkInEvery;

  /// Length of the waking day in minutes.
  int get awakeMinutes {
    final d = (bedMinutes - wakeMinutes) % 1440;
    return d == 0 ? 1440 : d;
  }

  AppSettings copyWith({
    ThemeMode? themeMode,
    int? accentIndex,
    bool? use24h,
    int? firstWeekday,
    int? defaultReminderOffset,
    AlarmStyle? defaultAlarmStyle,
    int? snoozeMinutes,
    bool? onboardingDone,
    int? focusMinutes,
    int? shortBreakMinutes,
    int? longBreakMinutes,
    bool? showCompleted,
    String? userName,
    bool? dailyReviewEnabled,
    int? dailyReviewMinutes,
    int? wakeMinutes,
    int? bedMinutes,
    bool? checkInEnabled,
    int? checkInEvery,
  }) => AppSettings(
    themeMode: themeMode ?? this.themeMode,
    accentIndex: accentIndex ?? this.accentIndex,
    use24h: use24h ?? this.use24h,
    firstWeekday: firstWeekday ?? this.firstWeekday,
    defaultReminderOffset: defaultReminderOffset ?? this.defaultReminderOffset,
    defaultAlarmStyle: defaultAlarmStyle ?? this.defaultAlarmStyle,
    snoozeMinutes: snoozeMinutes ?? this.snoozeMinutes,
    onboardingDone: onboardingDone ?? this.onboardingDone,
    focusMinutes: focusMinutes ?? this.focusMinutes,
    shortBreakMinutes: shortBreakMinutes ?? this.shortBreakMinutes,
    longBreakMinutes: longBreakMinutes ?? this.longBreakMinutes,
    showCompleted: showCompleted ?? this.showCompleted,
    userName: userName ?? this.userName,
    dailyReviewEnabled: dailyReviewEnabled ?? this.dailyReviewEnabled,
    dailyReviewMinutes: dailyReviewMinutes ?? this.dailyReviewMinutes,
    wakeMinutes: wakeMinutes ?? this.wakeMinutes,
    bedMinutes: bedMinutes ?? this.bedMinutes,
    checkInEnabled: checkInEnabled ?? this.checkInEnabled,
    checkInEvery: checkInEvery ?? this.checkInEvery,
  );

  Map<String, Object?> toJson() => {
    'themeMode': themeMode.name,
    'accentIndex': accentIndex,
    'use24h': use24h,
    'firstWeekday': firstWeekday,
    'defaultReminderOffset': defaultReminderOffset,
    'defaultAlarmStyle': defaultAlarmStyle.name,
    'snoozeMinutes': snoozeMinutes,
    'onboardingDone': onboardingDone,
    'focusMinutes': focusMinutes,
    'shortBreakMinutes': shortBreakMinutes,
    'longBreakMinutes': longBreakMinutes,
    'showCompleted': showCompleted,
    'userName': userName,
    'dailyReviewEnabled': dailyReviewEnabled,
    'dailyReviewMinutes': dailyReviewMinutes,
    'wakeMinutes': wakeMinutes,
    'bedMinutes': bedMinutes,
    'checkInEnabled': checkInEnabled,
    'checkInEvery': checkInEvery,
  };

  factory AppSettings.fromJson(Map<String, Object?> j) {
    const d = AppSettings();
    int i(String k, int def) => (j[k] as num?)?.toInt() ?? def;
    bool b(String k, bool def) => j[k] as bool? ?? def;
    return AppSettings(
      themeMode: ThemeMode.values.firstWhere(
        (m) => m.name == j['themeMode'],
        orElse: () => d.themeMode,
      ),
      accentIndex: i('accentIndex', d.accentIndex),
      use24h: b('use24h', d.use24h),
      firstWeekday: i('firstWeekday', d.firstWeekday).clamp(1, 7),
      defaultReminderOffset: i('defaultReminderOffset', d.defaultReminderOffset),
      defaultAlarmStyle: AlarmStyle.values.firstWhere(
        (a) => a.name == j['defaultAlarmStyle'],
        orElse: () => d.defaultAlarmStyle,
      ),
      snoozeMinutes: i('snoozeMinutes', d.snoozeMinutes).clamp(1, 120),
      onboardingDone: b('onboardingDone', d.onboardingDone),
      focusMinutes: i('focusMinutes', d.focusMinutes).clamp(1, 180),
      shortBreakMinutes: i('shortBreakMinutes', d.shortBreakMinutes).clamp(1, 60),
      longBreakMinutes: i('longBreakMinutes', d.longBreakMinutes).clamp(1, 90),
      showCompleted: b('showCompleted', d.showCompleted),
      userName: j['userName'] as String? ?? d.userName,
      dailyReviewEnabled: b('dailyReviewEnabled', d.dailyReviewEnabled),
      dailyReviewMinutes: i('dailyReviewMinutes', d.dailyReviewMinutes),
      wakeMinutes: i('wakeMinutes', d.wakeMinutes).clamp(0, 1439),
      bedMinutes: i('bedMinutes', d.bedMinutes).clamp(0, 1439),
      checkInEnabled: b('checkInEnabled', d.checkInEnabled),
      checkInEvery: i('checkInEvery', d.checkInEvery).clamp(15, 240),
    );
  }
}

/// Persists [AppSettings] in SharedPreferences, one key per field.
class SettingsStore {
  SettingsStore(this._prefs);
  final SharedPreferences _prefs;

  static const String _prefix = 'settings.';
  static const String snoozeKey = '${_prefix}snoozeMinutes';

  AppSettings load() {
    final map = <String, Object?>{};
    for (final key in _prefs.getKeys()) {
      if (key.startsWith(_prefix)) {
        map[key.substring(_prefix.length)] = _prefs.get(key);
      }
    }
    return AppSettings.fromJson(map);
  }

  Future<void> save(AppSettings s) async {
    for (final entry in s.toJson().entries) {
      final key = '$_prefix${entry.key}';
      final v = entry.value;
      if (v is bool) {
        await _prefs.setBool(key, v);
      } else if (v is int) {
        await _prefs.setInt(key, v);
      } else if (v is String) {
        await _prefs.setString(key, v);
      }
    }
  }

  /// Small key/value helpers for counters such as focus sessions.
  int getInt(String key, [int def = 0]) => _prefs.getInt(key) ?? def;
  Future<void> setInt(String key, int value) => _prefs.setInt(key, value);
}
