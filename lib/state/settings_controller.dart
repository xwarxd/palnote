import 'package:flutter/material.dart';

import '../core/theme/palette.dart';
import '../services/notification_service.dart';
import '../services/settings_store.dart';

class SettingsController extends ChangeNotifier {
  SettingsController(this._store, this._reminders) : _settings = _store.load();

  final SettingsStore _store;
  final ReminderService _reminders;
  AppSettings _settings;

  AppSettings get value => _settings;
  SettingsStore get store => _store;

  Color get accent =>
      Palette.accents[_settings.accentIndex.clamp(0, Palette.accents.length - 1)]
          .color;

  Future<void> update(AppSettings Function(AppSettings s) change) async {
    final before = _settings;
    _settings = change(_settings);
    notifyListeners();
    await _store.save(_settings);
    final r = _reminders;
    if (r is LocalReminderService) r.use24h = _settings.use24h;
    if (before.dailyReviewEnabled != _settings.dailyReviewEnabled ||
        before.dailyReviewMinutes != _settings.dailyReviewMinutes) {
      await _reminders.setDailyReview(
        enabled: _settings.dailyReviewEnabled,
        minutes: _settings.dailyReviewMinutes,
      );
    }
  }

  /// Applies settings from a backup, keeping onboarding state.
  Future<void> replace(AppSettings s) =>
      update((_) => s.copyWith(onboardingDone: true));
}
