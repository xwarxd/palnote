import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'data/db/app_database.dart';
import 'data/repositories/repositories.dart';
import 'services/notification_service.dart';
import 'services/settings_store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);

  final prefs = await SharedPreferences.getInstance();
  final settingsStore = SettingsStore(prefs);
  final database = await AppDatabase.open();
  final repos = Repositories(database);

  final reminders = LocalReminderService(use24h: settingsStore.load().use24h);
  try {
    await reminders.init();
  } catch (e) {
    debugPrint('PalNote: notifications unavailable: $e');
  }

  runApp(
    PalNoteRoot(
      repos: repos,
      reminders: reminders,
      settingsStore: settingsStore,
    ),
  );
}
