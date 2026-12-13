# PalNote

Plan your day, set alarms and reminders, and keep notes and a journal. PalNote is a Flutter app built for Android. It works fully offline and needs no account.

## Features

**Planning**
- Today view with a week strip, a progress ring and a timeline of timed and anytime tasks.
- Tasks with a start time, duration, category, priority, notes and subtasks.
- Repeat rules: daily, chosen weekdays, monthly and yearly, with an optional end date.
- Each day of a repeating task can be marked done, skipped or moved without changing the other days.
- Quick add that understands plain text, such as `Gym tomorrow at 6pm for 1h !high #health`.
- Routines: saved plans for a kind of day (Workday, Weekend, Exam week) that can be applied to any set of days. A day's plan can also be copied to another day.
- Month calendar with a dot for each day that has tasks, plus search across tasks, notes and journal entries.

**Alarms and reminders**
- Each task can have several reminders, such as at the start time or 10 minutes before.
- Two styles: a normal notification, or an alarm that rings with the alarm sound, shows full screen and can wake a locked phone.
- "Mark done" and "Snooze" buttons on the notification work without opening the app.
- An optional daily review reminder in the evening.
- Reminders are rescheduled after a reboot and when the app is opened.

**Notes and journal**
- Notes, either text or checklists, with colours and pinning.
- A daily journal with a mood, a gratitude line and free text.

**Focus and insights**
- Focus timer (Pomodoro style) that counts sessions and minutes for the day.
- Insights for the last 7 or 30 days: tasks completed, perfect-day streak, focus sessions, average mood, a daily chart and completed tasks by category.

**Your data**
- Full JSON backup and restore, shared through the system share sheet, so a backup can be saved to Google Drive, email or anywhere else.
- Export and import calendar files (`.ics`), which work with Google Calendar, Outlook and Apple Calendar.
- Any task can be added to Google Calendar in one tap.

**Look and feel**
- Light, dark and system themes. The default accent is a light blue on white, and other accents can be chosen.
- 12 or 24 hour time, and a choice of first day of the week.

## Building

Requirements: Flutter 3.47 or newer and the Android SDK (platform 36).

```sh
flutter pub get
flutter analyze
flutter test
flutter build apk --release
```

The APK is written to `build/app/outputs/flutter-apk/app-release.apk`.

Release builds are signed with the debug key for now. Before publishing to the Play Store, add a release keystore and a `key.properties` file, and point `signingConfigs` in `android/app/build.gradle.kts` at them.

## Project layout

```
lib/
  core/          date helpers, ids, theme, palette and icons
  data/          models, SQLite database and repositories
  services/      reminders and notifications, backup, .ics, quick add, settings
  state/         ChangeNotifier controllers used through provider
  ui/            home shell, screens and shared widgets
test/            unit tests for the logic and widget tests for the screens
android/         manifest with alarm and notification permissions, icons
```

Data lives in a local SQLite database. The `ReminderPlanner` works out which notifications to schedule. It is pure Dart, so it can be tested without a device, while `LocalReminderService` hands its plan to `flutter_local_notifications`.

## Notes on Android

- Android 13 and newer ask for permission to show notifications.
- Alarm style reminders use exact alarms (`USE_EXACT_ALARM`). On Android 14 and newer, full-screen alarms may need the "Full-screen notifications" permission. The app asks for it when the alarm style is chosen in Settings.
- Some phone makers stop background work to save battery. If reminders arrive late, set PalNote to "Unrestricted" in the phone's battery settings.
