import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/utils/date_utils.dart';
import '../services/notification_service.dart';
import '../services/settings_store.dart';

enum FocusPhase { focus, shortBreak, longBreak }

extension FocusPhaseLabel on FocusPhase {
  String get label => switch (this) {
    FocusPhase.focus => 'Focus',
    FocusPhase.shortBreak => 'Short break',
    FocusPhase.longBreak => 'Long break',
  };
}

/// A Pomodoro-style focus timer. The end time is stored rather than counted
/// down, so the timer stays right while the app is in the background, and a
/// notification fires when the phase ends.
class FocusController extends ChangeNotifier {
  FocusController({
    required this._reminders,
    required this._store,
    required this._settings,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now {
    _remaining = _phaseLength(FocusPhase.focus);
  }

  final ReminderService _reminders;
  final SettingsStore _store;
  final AppSettings Function() _settings;
  final DateTime Function() _clock;

  FocusPhase _phase = FocusPhase.focus;
  DateTime? _endsAt;
  Duration _remaining = Duration.zero;
  Timer? _ticker;
  int _cycle = 0;
  String label = '';

  FocusPhase get phase => _phase;
  bool get running => _endsAt != null;
  Duration get remaining => _remaining;
  Duration get total => _phaseLength(_phase);
  double get progress {
    final t = total.inMilliseconds;
    if (t == 0) return 0;
    return (1 - _remaining.inMilliseconds / t).clamp(0.0, 1.0);
  }

  String get _todayKey => 'focus.sessions.${DateUtil.key(_clock())}';
  String get _minutesKey => 'focus.minutes.${DateUtil.key(_clock())}';
  int get sessionsToday => _store.getInt(_todayKey);
  int get minutesToday => _store.getInt(_minutesKey);

  int sessionsOn(DateTime day) =>
      _store.getInt('focus.sessions.${DateUtil.key(day)}');

  Duration _phaseLength(FocusPhase p) {
    final s = _settings();
    return Duration(
      minutes: switch (p) {
        FocusPhase.focus => s.focusMinutes,
        FocusPhase.shortBreak => s.shortBreakMinutes,
        FocusPhase.longBreak => s.longBreakMinutes,
      },
    );
  }

  void start() {
    if (running) return;
    if (_remaining <= Duration.zero) _remaining = total;
    _endsAt = _clock().add(_remaining);
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(milliseconds: 500), (_) => tick());
    final ending = _phase == FocusPhase.focus
        ? ('Focus session complete', 'Nice work! Time for a break.')
        : ('Break is over', 'Ready for the next focus session?');
    _reminders.scheduleFocusEnd(_endsAt!, ending.$1, ending.$2);
    notifyListeners();
  }

  void pause() {
    if (!running) return;
    _remaining = _endsAt!.difference(_clock());
    _endsAt = null;
    _ticker?.cancel();
    _reminders.cancelFocusEnd();
    notifyListeners();
  }

  void reset() {
    _ticker?.cancel();
    _endsAt = null;
    _remaining = total;
    _reminders.cancelFocusEnd();
    notifyListeners();
  }

  void selectPhase(FocusPhase p) {
    _ticker?.cancel();
    _endsAt = null;
    _phase = p;
    _remaining = total;
    _reminders.cancelFocusEnd();
    notifyListeners();
  }

  /// Ends the current phase early and moves on. A skipped focus session is
  /// not counted.
  void skip() => _complete(countSession: false);

  /// Settings changed: refresh the idle timer length.
  void refreshLength() {
    if (!running) {
      _remaining = total;
      notifyListeners();
    }
  }

  @visibleForTesting
  void tick() {
    if (_endsAt == null) return;
    final left = _endsAt!.difference(_clock());
    if (left <= Duration.zero) {
      _complete(countSession: _phase == FocusPhase.focus, notified: true);
    } else {
      _remaining = left;
      notifyListeners();
    }
  }

  void _complete({required bool countSession, bool notified = false}) {
    _ticker?.cancel();
    if (!notified) _reminders.cancelFocusEnd();
    final finished = _phase;
    _endsAt = null;
    if (finished == FocusPhase.focus) {
      if (countSession) {
        _store.setInt(_todayKey, sessionsToday + 1);
        _store.setInt(_minutesKey, minutesToday + total.inMinutes);
      }
      _cycle++;
      _phase = _cycle % 4 == 0 ? FocusPhase.longBreak : FocusPhase.shortBreak;
    } else {
      _phase = FocusPhase.focus;
    }
    _remaining = total;
    notifyListeners();
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }
}
