import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:palnote/app.dart';
import 'package:palnote/data/repositories/repositories.dart';
import 'package:palnote/services/notification_service.dart';
import 'package:palnote/services/settings_store.dart';
import 'package:palnote/data/models/journal_entry.dart';
import 'package:palnote/state/journal_controller.dart';
import 'package:palnote/state/life_plan.dart';
import 'package:palnote/state/notes_controller.dart';
import 'package:palnote/state/now_controller.dart';
import 'package:palnote/state/planner_controller.dart';
import 'package:palnote/state/routines_controller.dart';
import 'package:palnote/data/models/recurrence.dart';
import 'package:palnote/data/models/task_item.dart';
import 'package:palnote/ui/screens/alarm_screen.dart';
import 'package:palnote/ui/screens/today_screen.dart';
import 'package:palnote/ui/screens/you_screen.dart';
import 'package:palnote/ui/widgets/common.dart';
import 'package:palnote/ui/widgets/now_card.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/test_env.dart';

Future<Repositories> _pumpApp(
  WidgetTester tester, {
  bool onboarded = true,
  String theme = 'light',
  Size size = const Size(392, 850),
}) async {
  tester.view.physicalSize = size * 3;
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  // Reduced motion keeps the live "now" pulse still, so frames can settle.
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
  SharedPreferences.setMockInitialValues({
    'settings.onboardingDone': onboarded,
    'settings.themeMode': theme,
  });
  final prefs = await SharedPreferences.getInstance();
  late Repositories repos;
  await tester.runAsync(() async => repos = await openTestRepos());
  // In-memory databases are cached by path, so close it for the next test.
  addTearDown(() => tester.runAsync(() => repos.database.close()));
  await tester.pumpWidget(
    PalNoteRoot(
      repos: repos,
      reminders: NoopReminderService(),
      settingsStore: SettingsStore(prefs),
    ),
  );
  await _settle(tester);
  return repos;
}

/// Lets database futures complete, then settles animations.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump(const Duration(milliseconds: 50));
  }
  await tester.pumpAndSettle();
}

/// Sends the Android system back press, which is how users leave a screen.
Future<void> _systemBack(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await tester.pump();
}

/// Scrolls the You tab until [finder] is built and on screen.
Future<void> _scrollYouTo(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(
    finder,
    200,
    scrollable: find
        .descendant(
          of: find.byType(YouScreen),
          matching: find.byType(Scrollable),
        )
        .first,
  );
  await tester.pumpAndSettle();
}

Future<void> _tapAndSettle(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await _settle(tester);
}

void main() {
  testWidgets('onboarding leads to the planner with the user name', (
    tester,
  ) async {
    await _pumpApp(tester, onboarded: false);
    expect(find.text('Hi. What should PalNote call you?'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Sam');
    await _tapAndSettle(tester, find.text('Next'));
    expect(find.text('When does your day run?'), findsOneWidget);
    expect(find.text('9:00 AM'), findsOneWidget);
    await _tapAndSettle(tester, find.text('Next'));
    await _tapAndSettle(tester, find.text('Workday and weekend routines'));
    await _tapAndSettle(tester, find.text('Get started'));
    expect(find.byType(TodayScreen), findsOneWidget);
    expect(find.textContaining('Sam'), findsOneWidget);
    final context = tester.element(find.byType(TodayScreen));
    expect(context.read<RoutinesController>().routines, hasLength(2));
    // The life plan is on by default.
    final planner = context.read<PlannerController>();
    expect(LifePlan.installedIn(planner), isTrue);
    expect(
      planner.instancesFor(DateTime.now()).map((i) => i.task.title),
      contains('Breakfast'),
    );
    expect(
      context.read<NotesController>().byId(LifePlan.guideNoteId)?.pinned,
      isTrue,
    );
  });

  testWidgets('quick add, details sheet and marking done', (tester) async {
    await _pumpApp(tester);
    expect(find.textContaining('Nothing planned'), findsOneWidget);

    // The FAB opens quick add.
    await _tapAndSettle(tester, find.byTooltip('Add task'));
    await tester.enterText(
      find.byType(TextField).last,
      'Stretch at 11:59pm for 15m !high',
    );
    await tester.pump();
    expect(find.text('11:59 PM'), findsOneWidget);
    await _tapAndSettle(tester, find.widgetWithText(FilledButton, 'Add'));

    expect(find.text('Stretch'), findsWidgets);
    final planner = tester
        .element(find.byType(TodayScreen))
        .read<PlannerController>();
    final task = planner.tasks.single;
    expect(task.startMinutes, 23 * 60 + 59);
    expect(task.durationMinutes, 15);
    expect(task.priority, 2);
    expect(task.hasReminder, isTrue);

    // Start it from the details sheet: it becomes what you are doing now.
    await _tapAndSettle(tester, find.text('Stretch').last);
    await _tapAndSettle(tester, find.text('Start now'));
    final now = tester.element(find.byType(TodayScreen)).read<NowController>();
    expect(now.current?.taskId, task.id);
    expect(find.byType(NowCard), findsOneWidget);

    // Marking it done ends the activity.
    await _tapAndSettle(tester, find.text('Stretch').last);
    await _tapAndSettle(tester, find.text('Done').last);
    expect(find.text('Not done'), findsOneWidget);
    expect(planner.progressFor(DateTime.now()).complete, isTrue);
    expect(now.current, isNull);
  });

  testWidgets('full task editor creates a repeating task', (tester) async {
    await _pumpApp(tester);
    await _tapAndSettle(
      tester,
      find.descendant(
        of: find.byType(EmptyState),
        matching: find.text('Add task'),
      ),
    );
    expect(find.text('New task'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField), 'Water plants');
    await _tapAndSettle(tester, find.widgetWithText(ChoiceChip, 'Weekly'));
    await _tapAndSettle(tester, find.widgetWithText(ActionChip, 'Weekdays'));
    expect(find.text('Every weekday'), findsOneWidget);
    await _tapAndSettle(tester, find.widgetWithText(ChoiceChip, 'Health'));
    await tester.enterText(
      find.widgetWithText(TextField, 'Add a step'),
      'Fill can',
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await _settle(tester);
    await _tapAndSettle(tester, find.widgetWithText(FilledButton, 'Save'));

    final planner = tester
        .element(find.byType(TodayScreen))
        .read<PlannerController>();
    final t = planner.tasks.single;
    expect(t.title, 'Water plants');
    expect(t.recurrence.weekdays, {1, 2, 3, 4, 5});
    expect(t.categoryId, 'cat-health');
    expect(t.subtasks.single.title, 'Fill can');
  });

  testWidgets('empty title is rejected by the editor', (tester) async {
    await _pumpApp(tester);
    await _tapAndSettle(
      tester,
      find.descendant(
        of: find.byType(EmptyState),
        matching: find.text('Add task'),
      ),
    );
    await _tapAndSettle(tester, find.widgetWithText(FilledButton, 'Save'));
    expect(find.text('Give the task a title'), findsOneWidget);
  });

  testWidgets('notes: write a note and see it in the list', (tester) async {
    await _pumpApp(tester);
    await _tapAndSettle(tester, find.text('Notes'));
    expect(find.text('No notes yet'), findsOneWidget);
    await _tapAndSettle(tester, find.byTooltip('New note'));
    await tester.enterText(find.widgetWithText(TextField, 'Title'), 'Ideas');
    await tester.enterText(
      find.widgetWithText(TextField, 'Start writing...'),
      'Build a treehouse',
    );
    await _systemBack(tester);
    await _settle(tester);
    expect(find.text('Ideas'), findsOneWidget);
    final notes = tester.element(find.text('Ideas')).read<NotesController>();
    expect(notes.all.single.content, 'Build a treehouse');
  });

  testWidgets('diary: pick a mood and write an entry', (tester) async {
    await _pumpApp(tester);
    await _tapAndSettle(tester, find.text('Notes'));
    await _tapAndSettle(tester, find.text('Diary'));
    await _tapAndSettle(tester, find.text(JournalEntry.moodEmoji[4]));
    await tester.enterText(
      find.widgetWithText(
        TextField,
        'What happened today? What did you learn?',
      ),
      'Shipped PalNote',
    );
    await _systemBack(tester);
    await _settle(tester);
    final journal = tester
        .element(find.text('Diary').first)
        .read<JournalController>();
    expect(journal.entries.single.mood, 5);
    expect(journal.entries.single.content, 'Shipped PalNote');
  });

  testWidgets('onboarding fits a small phone', (tester) async {
    await _pumpApp(tester, onboarded: false, size: const Size(320, 568));
    for (var i = 0; i < 2; i++) {
      await _tapAndSettle(tester, find.text('Next'));
    }
    expect(find.text('A sample life plan'), findsOneWidget);
    expect(find.text('Get started'), findsOneWidget);
  });

  testWidgets('editors, sheets and the alarm screen on a small phone', (
    tester,
  ) async {
    await _pumpApp(tester, theme: 'dark', size: const Size(320, 640));
    final ctx = tester.element(find.byType(TodayScreen));
    final planner = ctx.read<PlannerController>();
    await tester.runAsync(() async {
      await planner.saveTask(
        makeTask(
          id: 'alarmy',
          title: 'Take medicine',
          date: DateTime.now(),
          start: 23 * 60 + 58,
          duration: 5,
          reminder: true,
          offset: 10,
          style: AlarmStyle.alarm,
          categoryId: 'cat-health',
          priority: 1,
          recurrence: const Recurrence(type: RepeatType.daily),
        ).copyWith(
          notes: 'With water',
          subtasks: const [
            Subtask(title: 'Blue pill'),
            Subtask(title: 'Red pill', done: true),
          ],
        ),
      );
    });
    await _settle(tester);

    // Details sheet with every action.
    await _tapAndSettle(tester, find.text('Take medicine').last);
    await tester.scrollUntilVisible(
      find.text('Add to Google Calendar'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('Skip this day'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.byTooltip('Edit'),
      -200,
      scrollable: find.byType(Scrollable).last,
    );
    await _tapAndSettle(tester, find.text('Blue pill'));
    // A repeating task keeps its ticks per day.
    final alarmy = planner.taskById('alarmy')!;
    expect(planner.subtaskDone(alarmy, 0, DateTime.now()), isTrue);
    expect(
      planner.subtaskDone(
        alarmy,
        0,
        DateTime.now().add(const Duration(days: 1)),
      ),
      isFalse,
    );
    // Close the sheet, reopen it and go to the editor.
    await tester.tapAt(const Offset(10, 10));
    await _settle(tester);
    await _tapAndSettle(tester, find.text('Take medicine').last);
    await tester.tap(find.byTooltip('Edit'));
    await _settle(tester);
    expect(find.text('Edit task'), findsOneWidget);
    await _systemBack(tester);
    await _settle(tester);

    // Alarm screen.
    final nav = Navigator.of(tester.element(find.byType(TodayScreen)));
    nav.push(
      MaterialPageRoute(
        builder: (_) => AlarmScreen(taskId: 'alarmy', date: DateTime.now()),
      ),
    );
    await _settle(tester);
    expect(find.text('Take medicine'), findsWidgets);
    await _tapAndSettle(tester, find.text('Mark as done'));
    expect(find.byType(AlarmScreen), findsNothing);

    // Routine editor and its item sheet.
    await _tapAndSettle(tester, find.text('You').last);
    await _scrollYouTo(tester, find.text('Routines'));
    await _tapAndSettle(tester, find.text('Routines'));
    await _tapAndSettle(tester, find.text('Create routine'));
    await tester.enterText(find.byType(TextField).first, 'Exam week');
    // Close the keyboard so the focused field stops pulling the list back.
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Add'),
      200,
      scrollable: find
          .descendant(
            of: find.byType(ListView).last,
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await _tapAndSettle(tester, find.text('Add').last);
    await tester.enterText(
      find.widgetWithText(TextField, 'Task'),
      'Revise maths',
    );
    await _tapAndSettle(tester, find.text('Done'));
    await _tapAndSettle(tester, find.text('Save'));
    expect(find.text('Exam week'), findsOneWidget);
    await _systemBack(tester);
    await _settle(tester);

    // Category sheet.
    await _scrollYouTo(tester, find.text('Categories'));
    await _tapAndSettle(tester, find.text('Categories'));
    await _tapAndSettle(tester, find.text('New category'));
    await tester.enterText(find.byType(TextField), 'Side project');
    await _tapAndSettle(tester, find.text('Save'));
    expect(find.byType(BottomSheet), findsNothing);
    expect(planner.categories.any((c) => c.name == 'Side project'), isTrue);
    expect(find.text('Side project'), findsOneWidget);
    await _systemBack(tester);
    await _settle(tester);

    // Settings switches.
    await _scrollYouTo(tester, find.text('Settings'));
    await _tapAndSettle(tester, find.text('Settings'));
    await _tapAndSettle(tester, find.text('Light'));
    await _tapAndSettle(tester, find.text('24-hour time'));
    await _systemBack(tester);
    await _settle(tester);

    // Checklist note.
    await _tapAndSettle(tester, find.text('Notes').last);
    await _tapAndSettle(tester, find.byTooltip('New checklist'));
    await tester.enterText(find.widgetWithText(TextField, 'List item'), 'Eggs');
    await tester.testTextInput.receiveAction(TextInputAction.next);
    await _settle(tester);
    await _systemBack(tester);
    await _settle(tester);
    expect(find.text('Eggs'), findsOneWidget);

    // Calendar: pick another day.
    await _tapAndSettle(tester, find.text('Plan').last);
    await _tapAndSettle(tester, find.byTooltip('Next month'));
    await _tapAndSettle(tester, find.text('15').first);
    // The daily task repeats onto the chosen day.
    expect(find.text('Take medicine'), findsWidgets);
  });

  for (final theme in ['light', 'dark']) {
    for (final size in const [Size(392, 850), Size(320, 640)]) {
      testWidgets('every screen renders ($theme, ${size.width.toInt()}w)', (
        tester,
      ) async {
        await _pumpApp(tester, theme: theme, size: size);
        // Seed some content so lists and charts have something to draw.
        final ctx = tester.element(find.byType(TodayScreen));
        await tester.runAsync(() async {
          final planner = ctx.read<PlannerController>();
          await planner.saveTask(
            makeTask(
              title: 'Morning run',
              date: DateTime.now(),
              start: 7 * 60,
              duration: 30,
              categoryId: 'cat-health',
              reminder: true,
            ),
          );
          await planner.saveTask(
            makeTask(
              title: 'Very long task title that should wrap nicely on small phones',
              date: DateTime.now(),
              priority: 2,
            ),
          );
          await ctx.read<RoutinesController>().addSamples();
        });
        await _settle(tester);

        for (final tab in ['Plan', 'Notes', 'You', 'Today']) {
          await _tapAndSettle(tester, find.text(tab).last);
        }
        await _tapAndSettle(tester, find.text('Notes').last);
        await _tapAndSettle(tester, find.text('Diary'));
        await _tapAndSettle(tester, find.text('Notes').first);

        // The You tab, with the life plan added.
        await _tapAndSettle(tester, find.text('You').last);
        await _tapAndSettle(tester, find.text('Add'));
        expect(find.text('Learning'), findsOneWidget);
        ScaffoldMessenger.of(
          tester.element(find.byType(YouScreen)),
        ).hideCurrentSnackBar();
        await _settle(tester);
        for (final page in [
          'Routines',
          'Focus',
          'Insights',
          'Categories',
          'Backup & sync',
          'Settings',
        ]) {
          await _scrollYouTo(tester, find.text(page));
          await _tapAndSettle(tester, find.text(page).first);
          await _systemBack(tester);
          await _settle(tester);
        }

        // Apply-routine sheet and search.
        await _tapAndSettle(tester, find.text('Today').last);
        await _tapAndSettle(tester, find.byTooltip('Day options'));
        await _tapAndSettle(tester, find.text('Apply a routine'));
        await _tapAndSettle(tester, find.text('Workday'));
        await _tapAndSettle(tester, find.textContaining('Apply to 1 day'));
        final planner = ctx.read<PlannerController>();
        expect(
          planner.instancesFor(planner.selectedDate).map((i) => i.task.title),
          contains('Deep work block'),
        );

        await _tapAndSettle(tester, find.byTooltip('Search'));
        await tester.enterText(find.byType(TextField), 'run');
        await _settle(tester);
        expect(find.text('Morning run'), findsWidgets);
      });
    }
  }
}
