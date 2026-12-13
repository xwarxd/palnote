import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../state/focus_controller.dart';
import '../../state/planner_controller.dart';
import '../../state/routines_controller.dart';
import '../widgets/common.dart';
import 'backup_screen.dart';
import 'categories_screen.dart';
import 'focus_screen.dart';
import 'insights_screen.dart';
import 'routines_screen.dart';
import 'settings_screen.dart';

class MoreScreen extends StatelessWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final routines = context.watch<RoutinesController>().routines.length;
    final categories = context.watch<PlannerController>().categories.length;
    final focus = context.watch<FocusController>();

    void push(Widget page) =>
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));

    Widget tile(IconData icon, Color color, String title, String subtitle, Widget page) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: SoftCard(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        onTap: () => push(page),
        child: ListTile(
          leading: Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icon, color: color),
          ),
          title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
          subtitle: Text(subtitle),
          trailing: Icon(Icons.chevron_right_rounded, color: scheme.onSurfaceVariant),
        ),
      ),
    );

    return Scaffold(
      appBar: AppBar(title: const Text('More')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 110),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Row(
              children: [
                const PalNoteLogo(size: 56),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('PalNote', style: theme.textTheme.headlineSmall),
                      Text(
                        'Your day, planned and remembered',
                        style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          tile(
            Icons.view_agenda_outlined,
            const Color(0xFF3DA0EC),
            'Routines',
            routines == 0 ? 'Ready-made plans for different days' : '$routines saved',
            const RoutinesScreen(),
          ),
          tile(
            Icons.timer_outlined,
            const Color(0xFF7C6CF2),
            'Focus timer',
            focus.running
                ? '${focus.phase.label} running'
                : '${focus.sessionsToday} sessions today',
            const FocusScreen(),
          ),
          tile(
            Icons.insights_rounded,
            const Color(0xFF2EAD6B),
            'Insights',
            'Progress, streaks and mood',
            const InsightsScreen(),
          ),
          tile(
            Icons.label_outline_rounded,
            const Color(0xFFE59A12),
            'Categories',
            '$categories categories',
            const CategoriesScreen(),
          ),
          tile(
            Icons.cloud_sync_outlined,
            const Color(0xFF14A3A3),
            'Backup & sync',
            'Google Drive, Google Calendar, import and export',
            const BackupScreen(),
          ),
          tile(
            Icons.settings_outlined,
            const Color(0xFF5B6B7F),
            'Settings',
            'Theme, reminders and more',
            const SettingsScreen(),
          ),
          const SizedBox(height: 12),
          Center(
            child: TextButton(
              onPressed: () => showAboutDialog(
                context: context,
                applicationName: 'PalNote',
                applicationVersion: '1.0.0',
                applicationIcon: const PalNoteLogo(size: 48),
                children: const [
                  Text(
                    'Plan your days, get reminded on time, and keep notes and a journal. '
                    'Everything stays on your phone; no account needed.',
                  ),
                ],
              ),
              child: const Text('About PalNote'),
            ),
          ),
        ],
      ),
    );
  }
}
