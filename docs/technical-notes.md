# PalNote: technical notes

Plan your day, keep track of what you are actually doing, set alarms and reminders, and keep notes and a diary. PalNote is a Flutter app built for Android. It works fully offline and needs no account.

## Features

**Today and right now**
- Today view with a week strip, the Now card, progress per category, anytime habits and a timeline with a line for the current time.
- The Now card shows what you are doing: a task from the plan or anything you type. Time spent counts against the task's planned length, the card shows how much is left, and the task is marked done when its time is used up.
- Check-ins ask "What are you doing right now?" every 30 minutes to 2 hours between your wake and bed times. The notification offers the planned task in one tap and skips times when you are busy with something.
- When a task runs late, PalNote offers to push the clashing tasks later, with undo.
- The You tab shows the last 7 days, where today's logged time went, and life plan progress.

**Life plan**
- An optional sample plan in four parts (Wellbeing, Money, Learning, Fun), added from onboarding or the You tab.
- Meals, stretching, study and side project hours, reading, planning the next day and a bedtime, plus alternate-day, every-3-day, weekly and fortnightly items.
- A walk that grows by 10 minutes every two weeks, from 20 up to 60 minutes.
- A pinned guide note and a checklist of goals. The plan can be removed again in one go.

**Planning**
- Tasks with a start time, duration, category, priority, notes and subtasks.
- Repeat rules: daily, every N days, chosen weekdays, every N weeks, monthly and yearly, with an optional end date.
- Each day of a repeating task can be marked done, skipped or moved without changing the other days, and its checklist is ticked per day.
- Quick add that understands plain text, such as `Gym tomorrow at 6pm for 1h !high #health`.
- Routines: saved plans for a kind of day (Workday, Weekend, Exam week) that can be applied to any set of days. A day's plan can also be copied to another day.
- Month calendar with a completion ring for past days, plus search across tasks, notes and diary entries.

**Alarms and reminders**
- A reminder at the start time or a chosen time before it.
- Two styles: a normal notification, or an alarm that rings with the alarm sound, shows full screen and can wake a locked phone.
- "Mark done" and "Snooze" buttons on the notification work without opening the app.
- An optional daily review reminder in the evening.
- Reminders are rescheduled after a reboot and when the app is opened.

**Notes and diary**
- Notes, either text or checklists, with colours, tags and pinning.
- A daily diary with a mood, a gratitude line and free text.

**Focus and insights**
- Focus timer (Pomodoro style) that counts sessions and minutes for the day.
- Insights for the last 7 or 30 days: tasks completed, perfect-day streak, focus sessions, average mood, a daily chart and completed tasks by category.

**Your data**
- Full JSON backup and restore, shared through the system share sheet, so a backup can be saved to Google Drive, email or anywhere else.
- Export and import calendar files (`.ics`), which work with Google Calendar, Outlook and Apple Calendar.
- Any task can be added to Google Calendar in one tap.

**Look and feel**
- Light, dark and system themes. The default accent is a light blue on white, and other accents can be chosen.
- Plus Jakarta Sans throughout, 12 or 24 hour time, and a choice of first day of the week.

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
tool/shots/      renders every screen to PNG for design review
android/         manifest with alarm and notification permissions, icons
```

Data lives in a local SQLite database. The `NowController` keeps the activity log and works out time left on each task, and the `CheckInPlanner` decides when to ask what you are doing. The `ReminderPlanner` works out which notifications to schedule. It is pure Dart, so it can be tested without a device, while `LocalReminderService` hands its plan to `flutter_local_notifications`.

## Notes on Android

- Android 13 and newer ask for permission to show notifications.
- Alarm style reminders use exact alarms (`USE_EXACT_ALARM`). On Android 14 and newer, full-screen alarms may need the "Full-screen notifications" permission. The app asks for it when the alarm style is chosen in Settings.
- Some phone makers stop background work to save battery. If reminders arrive late, set PalNote to "Unrestricted" in the phone's battery settings.
