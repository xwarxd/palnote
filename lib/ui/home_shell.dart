import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'screens/calendar_screen.dart';
import 'screens/journal_screen.dart';
import 'screens/more_screen.dart';
import 'screens/notes_screen.dart';
import 'screens/today_screen.dart';

enum ShellTab { today, calendar, notes, journal, more }

/// Which bottom tab is showing; lets any screen switch tabs.
class ShellNavigation extends ChangeNotifier {
  ShellTab _tab = ShellTab.today;
  ShellTab get tab => _tab;

  void go(ShellTab tab) {
    if (tab == _tab) return;
    _tab = tab;
    notifyListeners();
  }
}

class HomeShell extends StatelessWidget {
  const HomeShell({super.key});

  static const _pages = [
    TodayScreen(),
    CalendarScreen(),
    NotesScreen(),
    JournalScreen(),
    MoreScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    final nav = context.watch<ShellNavigation>();
    final index = nav.tab.index;
    return PopScope(
      canPop: nav.tab == ShellTab.today,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) nav.go(ShellTab.today);
      },
      child: Scaffold(
        body: IndexedStack(index: index, children: _pages),
        bottomNavigationBar: DecoratedBox(
          decoration: BoxDecoration(
            border: Border(
              top: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
            ),
          ),
          child: NavigationBar(
            selectedIndex: index,
            onDestinationSelected: (i) => nav.go(ShellTab.values[i]),
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.today_outlined),
                selectedIcon: Icon(Icons.today_rounded),
                label: 'Today',
              ),
              NavigationDestination(
                icon: Icon(Icons.calendar_month_outlined),
                selectedIcon: Icon(Icons.calendar_month_rounded),
                label: 'Calendar',
              ),
              NavigationDestination(
                icon: Icon(Icons.sticky_note_2_outlined),
                selectedIcon: Icon(Icons.sticky_note_2_rounded),
                label: 'Notes',
              ),
              NavigationDestination(
                icon: Icon(Icons.auto_stories_outlined),
                selectedIcon: Icon(Icons.auto_stories_rounded),
                label: 'Journal',
              ),
              NavigationDestination(
                icon: Icon(Icons.grid_view_outlined),
                selectedIcon: Icon(Icons.grid_view_rounded),
                label: 'More',
              ),
            ],
          ),
        ),
      ),
    );
  }
}
