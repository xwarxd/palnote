import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/utils/date_utils.dart';
import '../../services/notification_service.dart';
import '../../state/life_plan.dart';
import '../../state/notes_controller.dart';
import '../../state/now_controller.dart';
import '../../state/planner_controller.dart';
import '../../state/routines_controller.dart';
import '../../state/settings_controller.dart';
import '../widgets/common.dart';

/// First run: three short steps that set PalNote up around the user's day.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  static const _steps = 3;

  final _pages = PageController();
  final _name = TextEditingController();
  int _page = 0;
  int _wake = 9 * 60;
  int _bed = 0;
  bool _checkIns = true;
  bool _lifePlan = true;
  bool _routines = false;
  bool _busy = false;

  @override
  void dispose() {
    _pages.dispose();
    _name.dispose();
    super.dispose();
  }

  void _next() {
    FocusScope.of(context).unfocus();
    _pages.nextPage(duration: const Duration(milliseconds: 320), curve: Curves.easeOutCubic);
  }

  Future<void> _finish() async {
    if (_busy) return;
    setState(() => _busy = true);
    final settings = context.read<SettingsController>();
    final reminders = context.read<ReminderService>();
    final routines = context.read<RoutinesController>();
    final planner = context.read<PlannerController>();
    final notes = context.read<NotesController>();
    final now = context.read<NowController>();
    await reminders.requestPermissions();
    if (_lifePlan) await LifePlan.install(planner, notes);
    if (_routines && routines.routines.isEmpty) await routines.addSamples();
    await settings.update(
      (s) => s.copyWith(
        onboardingDone: true,
        userName: _name.text.trim(),
        wakeMinutes: _wake,
        bedMinutes: _bed,
        checkInEnabled: _checkIns,
      ),
    );
    await now.syncCheckIns();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final last = _page == _steps - 1;
    final use24h = context.watch<SettingsController>().value.use24h;

    Widget step(String title, List<Widget> children) => SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(28, 24, 28, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: theme.textTheme.headlineMedium),
          const SizedBox(height: 28),
          ...children,
        ],
      ),
    );

    return Scaffold(
      backgroundColor: scheme.surface,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(28, 20, 28, 0),
              child: Row(
                children: [
                  for (var i = 0; i < _steps; i++)
                    Expanded(
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 250),
                        margin: EdgeInsets.only(right: i == _steps - 1 ? 0 : 6),
                        height: 4,
                        decoration: BoxDecoration(
                          color: i <= _page ? scheme.primary : scheme.outlineVariant,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              child: PageView(
                controller: _pages,
                physics: const NeverScrollableScrollPhysics(),
                onPageChanged: (p) => setState(() => _page = p),
                children: [
                  step('Hi. What should PalNote call you?', [
                    TextField(
                      controller: _name,
                      autofocus: false,
                      textCapitalization: TextCapitalization.words,
                      textInputAction: TextInputAction.next,
                      style: theme.textTheme.titleLarge,
                      decoration: const InputDecoration(hintText: 'Your name'),
                      onSubmitted: (_) => _next(),
                    ),
                  ]),
                  step('When does your day run?', [
                    Row(
                      children: [
                        Expanded(
                          child: _TimeBox(
                            icon: Icons.wb_twilight_rounded,
                            label: 'Up at',
                            minutes: _wake,
                            use24h: use24h,
                            onPick: (m) => setState(() => _wake = m),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _TimeBox(
                            icon: Icons.bedtime_outlined,
                            label: 'In bed by',
                            minutes: _bed,
                            use24h: use24h,
                            onPick: (m) => setState(() => _bed = m),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    _Option(
                      value: _checkIns,
                      title: 'Ask me what I am doing',
                      subtitle: 'Every hour in between',
                      onChanged: (v) => setState(() => _checkIns = v),
                    ),
                  ]),
                  step('Start with', [
                    _Option(
                      value: _lifePlan,
                      title: 'A sample life plan',
                      subtitle: 'Wellbeing, Money, Learning, Fun',
                      onChanged: (v) => setState(() => _lifePlan = v),
                    ),
                    const SizedBox(height: 10),
                    _Option(
                      value: _routines,
                      title: 'Workday and weekend routines',
                      onChanged: (v) => setState(() => _routines = v),
                    ),
                  ]),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
              child: Row(
                children: [
                  if (_page > 0)
                    TextButton(
                      onPressed: () => _pages.previousPage(
                        duration: const Duration(milliseconds: 320),
                        curve: Curves.easeOutCubic,
                      ),
                      child: const Text('Back'),
                    ),
                  Expanded(
                    child: Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: FilledButton(
                        onPressed: _busy ? null : (last ? _finish : _next),
                        child: Text(last ? 'Get started' : 'Next'),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TimeBox extends StatelessWidget {
  const _TimeBox({
    required this.icon,
    required this.label,
    required this.minutes,
    required this.use24h,
    required this.onPick,
  });

  final IconData icon;
  final String label;
  final int minutes;
  final bool use24h;
  final ValueChanged<int> onPick;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Material(
      color: scheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () async {
          final m = await pickTime(context, initialMinutes: minutes, use24h: use24h);
          if (m != null) onPick(m);
        },
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: scheme.primary),
              const SizedBox(height: 18),
              Text(label, style: theme.textTheme.labelLarge?.copyWith(color: scheme.onSurfaceVariant)),
              const SizedBox(height: 2),
              Text(
                DateUtil.formatMinutes(minutes, use24h: use24h),
                style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Option extends StatelessWidget {
  const _Option({required this.value, required this.title, required this.onChanged, this.subtitle});

  final bool value;
  final String title;
  final String? subtitle;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Material(
      color: value ? scheme.primaryContainer : scheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => onChanged(!value),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: theme.textTheme.titleSmall),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(subtitle!, style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
                    ],
                  ],
                ),
              ),
              Checkbox(value: value, onChanged: (v) => onChanged(v ?? false)),
            ],
          ),
        ),
      ),
    );
  }
}
