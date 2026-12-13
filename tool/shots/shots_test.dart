// Renders PalNote's main screens to PNGs for design review.
// Run: flutter test tool/shots/shots_test.dart --update-goldens
// Images land in tool/shots/out/ (ignored by git).
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:palnote/app.dart';
import 'package:palnote/data/models/activity.dart';

import 'package:palnote/data/repositories/repositories.dart';
import 'package:palnote/services/notification_service.dart';
import 'package:palnote/services/settings_store.dart';
import 'package:palnote/state/life_plan.dart';
import 'package:palnote/state/notes_controller.dart';
import 'package:palnote/state/now_controller.dart';
import 'package:palnote/state/planner_controller.dart';
import 'package:palnote/ui/home_shell.dart';
import 'package:palnote/ui/screens/today_screen.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../test/helpers/test_env.dart';

Future<void> _loadFont(String family, List<String> paths) async {
  final loader = FontLoader(family);
  for (final p in paths) {
    final bytes = File(p).readAsBytesSync();
    loader.addFont(Future.value(ByteData.view(bytes.buffer)));
  }
  await loader.load();
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump(const Duration(milliseconds: 50));
  }
  await tester.pump(const Duration(seconds: 1));
}

void main() {
  setUpAll(() async {
    final sdk = File(Platform.resolvedExecutable).parent.parent.parent.parent.parent.parent.path;
    final material = '$sdk/bin/cache/artifacts/material_fonts';
    await _loadFont('Roboto', [
      for (final w in ['regular', 'medium', 'bold', 'light', 'black']) '$material/roboto-$w.ttf',
    ]);
    await _loadFont('MaterialIcons', ['$material/materialicons-regular.otf']);
    final jakarta = Directory('assets/fonts');
    if (jakarta.existsSync()) {
      await _loadFont('PlusJakartaSans', [
        for (final f in jakarta.listSync().whereType<File>())
          if (f.path.endsWith('.ttf')) f.path,
      ]);
    }
  });

  for (final theme in ['light', 'dark']) {
    testWidgets('shots $theme', (tester) async {
      debugDisableShadows = false;
      tester.view.physicalSize = const Size(392, 850) * 3;
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      // ignore: invalid_use_of_visible_for_testing_member
      SharedPreferences.setMockInitialValues({
        'settings.onboardingDone': true,
        'settings.themeMode': theme,
      });
      final prefs = await SharedPreferences.getInstance();
      late Repositories repos;
      await tester.runAsync(() async => repos = await openTestRepos());
      addTearDown(() => tester.runAsync(() => repos.database.close()));
      await tester.pumpWidget(PalNoteRoot(
        repos: repos,
        reminders: NoopReminderService(),
        settingsStore: SettingsStore(prefs),
      ));
      await _settle(tester);

      final ctx = tester.element(find.byType(TodayScreen));
      final planner = ctx.read<PlannerController>();
      final today = DateTime.now();
      await tester.runAsync(() async {
        await LifePlan.install(planner, ctx.read<NotesController>());
        for (final id in ['life-wake', 'life-stretch', 'life-breakfast', 'life-strength']) {
          await planner.setDone(planner.taskById(id)!, today, true);
        }
        final morning = DateTime(today.year, today.month, today.day, 10, 10);
        await repos.activities.upsert(Activity(id: 'a1', title: 'Chess', start: morning, end: morning.add(const Duration(minutes: 35))));
        await ctx.read<NowController>().load();
      });
      await _settle(tester);

      final nav = ctx.read<ShellNavigation>();
      for (final tab in ShellTab.values) {
        nav.go(tab);
        await _settle(tester);
        await expectLater(find.byType(MaterialApp), matchesGoldenFile('out/${theme}_${tab.name}.png'));
      }
      nav.go(ShellTab.today);
      await _settle(tester);
      await tester.runAsync(() async {
        final now = ctx.read<NowController>();
        await now.start(instance: planner.instancesFor(today).firstWhere((i) => i.task.id == 'life-study'));
      });
      await _settle(tester);
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('out/${theme}_today_running.png'));
      nav.go(ShellTab.you);
      await _settle(tester);
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('out/${theme}_you_running.png'));
      nav.go(ShellTab.today);
      await _settle(tester);
      await tester.drag(find.byType(CustomScrollView).first, const Offset(0, -500));
      await _settle(tester);
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('out/${theme}_today_scrolled.png'));
      await tester.drag(find.byType(CustomScrollView).first, const Offset(0, 800));
      await _settle(tester);
      await tester.scrollUntilVisible(find.text('Side project'), 300,
          scrollable: find.descendant(of: find.byType(TodayScreen), matching: find.byType(Scrollable)).first);
      await _settle(tester);
      await tester.tap(find.text('Side project').last);
      await _settle(tester);
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('out/${theme}_details.png'));
      debugDisableShadows = true;
    });
  }
}
