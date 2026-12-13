import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'screens/calendar_screen.dart';
import 'screens/journal_screen.dart';
import 'screens/notes_screen.dart';
import 'screens/today_screen.dart';
import 'screens/you_screen.dart';

enum ShellTab { today, plan, notes, you }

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
    NotesHub(),
    YouScreen(),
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
                icon: Icon(Icons.wb_sunny_outlined),
                selectedIcon: Icon(Icons.wb_sunny_rounded),
                label: 'Today',
              ),
              NavigationDestination(
                icon: Icon(Icons.calendar_month_outlined),
                selectedIcon: Icon(Icons.calendar_month_rounded),
                label: 'Plan',
              ),
              NavigationDestination(
                icon: Icon(Icons.sticky_note_2_outlined),
                selectedIcon: Icon(Icons.sticky_note_2_rounded),
                label: 'Notes',
              ),
              NavigationDestination(
                icon: Icon(Icons.person_outline_rounded),
                selectedIcon: Icon(Icons.person_rounded),
                label: 'You',
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Which half of the Notes tab is showing.
enum NotesPage { notes, diary }

/// Notes and the diary, one tab with a switch in the title.
class NotesHub extends StatefulWidget {
  const NotesHub({super.key});

  @override
  State<NotesHub> createState() => _NotesHubState();
}

class _NotesHubState extends State<NotesHub> {
  final _page = ValueNotifier(NotesPage.notes);

  @override
  void dispose() {
    _page.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<NotesPage>(
      valueListenable: _page,
      builder: (context, value, _) {
        final header = _NotesSwitch(page: _page);
        return IndexedStack(
          index: value.index,
          children: [
            NotesScreen(header: header),
            JournalScreen(header: header),
          ],
        );
      },
    );
  }
}

class _NotesSwitch extends StatelessWidget {
  const _NotesSwitch({required this.page});

  final ValueNotifier<NotesPage> page;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    Widget tab(NotesPage p, String label) {
      final on = page.value == p;
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => page.value = p,
        child: Padding(
          padding: const EdgeInsets.only(right: 14),
          child: AnimatedDefaultTextStyle(
            duration: const Duration(milliseconds: 160),
            style: theme.textTheme.titleLarge!.copyWith(
              fontWeight: FontWeight.w800,
              color: on ? scheme.onSurface : scheme.onSurfaceVariant.withValues(alpha: 0.55),
            ),
            child: Text(label),
          ),
        ),
      );
    }

    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: AlignmentDirectional.centerStart,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [tab(NotesPage.notes, 'Notes'), tab(NotesPage.diary, 'Diary')],
      ),
    );
  }
}
