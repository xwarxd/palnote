<p align="center">
  <img src="docs/images/icon.png" alt="PalNote icon" width="110">
</p>

# PalNote

An Android app for planning your day. It holds your tasks, reminders, notes and diary in one place, and it helps you see where your time goes.

Plan the day in the morning, get reminded when something is due, and tap what you are doing now to track your time. At the end of the week you can see what you finished and how your hours were spent.

It works without the internet and needs no account.

<p align="center">
  <img src="docs/images/today.png" alt="Today" width="200">
  <img src="docs/images/plan.png" alt="Calendar and plan" width="200">
  <img src="docs/images/notes.png" alt="Notes" width="200">
  <img src="docs/images/you.png" alt="Your progress" width="200">
</p>

## What it does

- **Plan your day.** Add tasks with a time, a category and a checklist. They can repeat daily, weekly, monthly or every few days.
- **Add tasks by typing.** For example: `Gym tomorrow at 6pm for 1h`.
- **Get reminders.** Choose a normal notification, or an alarm that rings.
- **Track what you are doing now.** The app shows how much time is left, and can ask what you are doing during the day.
- **Write notes and a diary.** Notes can be text or checklists.
- **Stay focused.** Use the focus timer and look back at your week.
- **Keep your data.** Back up to a file, or move events to and from Google Calendar.

New here? You can start with a ready-made sample plan and remove it with one tap.

## Install

Download the APK from the [latest release](https://github.com/xwarxd/palnote/releases/latest) and open it on your phone.

If reminders come late, set PalNote to **Unrestricted** in your phone's battery settings.

## Ideas and requests

Would you like a new feature, or did something not work? Feel free to [tell me here](https://github.com/xwarxd/palnote/issues/new). You do not need to be technical, just describe what you would like. All ideas are welcome, big or small, and I reply quickly.

## Build it yourself

You need [Flutter](https://docs.flutter.dev/get-started/install).

```
flutter pub get
flutter build apk --release
```

More detail is in the [technical notes](docs/technical-notes.md).

Licence: [MIT](LICENSE)
