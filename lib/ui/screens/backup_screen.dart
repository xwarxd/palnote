import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/utils/date_utils.dart';
import '../../data/models/category.dart';
import '../../data/repositories/repositories.dart';
import '../../services/backup_service.dart';
import '../../services/ics_codec.dart';
import '../../services/share_helper.dart';
import '../../state/journal_controller.dart';
import '../../state/notes_controller.dart';
import '../../state/planner_controller.dart';
import '../../state/routines_controller.dart';
import '../../state/settings_controller.dart';
import '../widgets/common.dart';

/// Backups, Google Drive and Google Calendar, all without signing in.
class BackupScreen extends StatefulWidget {
  const BackupScreen({super.key});

  @override
  State<BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends State<BackupScreen> {
  bool _busy = false;

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } catch (e) {
      if (mounted) showSnack(context, 'Something went wrong: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _reloadEverything() async {
    await context.read<PlannerController>().reload();
    if (!mounted) return;
    await context.read<NotesController>().load();
    if (!mounted) return;
    await context.read<JournalController>().load();
    if (!mounted) return;
    await context.read<RoutinesController>().load();
  }

  Future<void> _exportBackup() => _run(() async {
    final repos = context.read<Repositories>();
    final settings = context.read<SettingsController>().value;
    final data = await BackupService(repos).snapshot(settings: settings);
    final stamp = DateFormat('yyyy-MM-dd_HHmm').format(DateTime.now());
    await ShareHelper.shareFile(
      fileName: 'PalNote-backup-$stamp.json',
      contents: BackupService.encode(data),
      mimeType: 'application/json',
      subject: 'PalNote backup',
      text: 'PalNote backup from ${DateFormat('d MMM yyyy').format(DateTime.now())}',
    );
  });

  Future<void> _importBackup() => _run(() async {
    final file = await openFile();
    if (file == null || !mounted) return;
    final BackupData data;
    try {
      data = BackupService.decode(await file.readAsString());
    } on BackupFormatException catch (e) {
      if (mounted) showSnack(context, e.message);
      return;
    }
    if (!mounted) return;
    final when = data.exportedAt == null
        ? ''
        : ' from ${DateFormat('d MMM yyyy, HH:mm').format(data.exportedAt!)}';
    final replace = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Restore backup?'),
        content: Text(
          'This backup$when has ${data.tasks.length} tasks, ${data.notes.length} notes, '
          '${data.journal.length} journal entries and ${data.routines.length} routines.\n\n'
          'Merge adds it to what you have now. Replace erases current data first.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          OutlinedButton(onPressed: () => Navigator.pop(context, false), child: const Text('Merge')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Replace')),
        ],
      ),
    );
    if (replace == null || !mounted) return;
    final repos = context.read<Repositories>();
    final settings = context.read<SettingsController>();
    await BackupService(repos).restore(data, replace: replace);
    if (replace && data.settings != null) await settings.replace(data.settings!);
    await _reloadEverything();
    if (mounted) showSnack(context, 'Backup restored');
  });

  Future<void> _exportCalendar({required bool upcomingOnly}) => _run(() async {
    final planner = context.read<PlannerController>();
    final today = DateUtil.today();
    final tasks = planner.tasks.where((t) {
      if (!upcomingOnly) return true;
      if (t.repeats) return t.recurrence.endDate == null || !t.recurrence.endDate!.isBefore(today);
      return !t.date.isBefore(today);
    }).toList();
    if (tasks.isEmpty) {
      if (mounted) showSnack(context, 'There are no tasks to export');
      return;
    }
    await ShareHelper.shareFile(
      fileName: 'PalNote-calendar.ics',
      contents: IcsCodec.encode(tasks),
      mimeType: 'text/calendar',
      subject: 'PalNote calendar',
    );
  });

  Future<void> _importCalendar() => _run(() async {
    final file = await openFile();
    if (file == null || !mounted) return;
    final text = await file.readAsString();
    if (!text.contains('BEGIN:VCALENDAR')) {
      if (mounted) showSnack(context, 'That file is not a calendar (.ics) file');
      return;
    }
    if (!mounted) return;
    final onlyUpcoming = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Import calendar'),
        content: const Text('Import only events from today onward, or the whole history?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          OutlinedButton(onPressed: () => Navigator.pop(context, false), child: const Text('Everything')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('From today')),
        ],
      ),
    );
    if (onlyUpcoming == null || !mounted) return;
    final result = IcsCodec.decode(text, fromDate: onlyUpcoming ? DateUtil.today() : null);
    await context.read<PlannerController>().saveTasks(result.tasks);
    if (mounted) {
      showSnack(
        context,
        'Imported ${result.tasks.length} event${result.tasks.length == 1 ? '' : 's'}'
        '${result.skipped > 0 ? ' (${result.skipped} skipped)' : ''}',
      );
    }
  });

  Future<void> _eraseAll() async {
    final ok = await confirm(
      context,
      title: 'Erase all data?',
      message: 'Every task, note, journal entry and routine will be deleted. Export a backup first if you might need them.',
      confirmLabel: 'Erase',
    );
    if (!ok || !mounted) return;
    await _run(() async {
      final repos = context.read<Repositories>();
      await repos.database.clearAll();
      await repos.categories.upsertAll(TaskCategory.defaults);
      await _reloadEverything();
      if (mounted) showSnack(context, 'All data erased');
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Backup & sync')),
      body: Stack(
        children: [
          ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
            children: [
              SoftCard(
                color: scheme.primary.withValues(alpha: 0.08),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.lock_outline_rounded, color: scheme.primary),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'PalNote keeps everything on your phone and needs no account. '
                        'Use the share sheet to save backups to Google Drive, and calendar files to open in Google Calendar.',
                        style: theme.textTheme.bodyMedium,
                      ),
                    ),
                  ],
                ),
              ),
              const SectionHeader('Backup', padding: EdgeInsets.fromLTRB(4, 20, 4, 8)),
              SoftCard(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.cloud_upload_outlined),
                      title: const Text('Export backup'),
                      subtitle: const Text('Save to Google Drive, email it or keep it on your phone'),
                      onTap: _exportBackup,
                    ),
                    const Divider(indent: 16, endIndent: 16),
                    ListTile(
                      leading: const Icon(Icons.cloud_download_outlined),
                      title: const Text('Restore from backup'),
                      subtitle: const Text('Pick a PalNote backup file (.json), from Drive or Files'),
                      onTap: _importBackup,
                    ),
                  ],
                ),
              ),
              const SectionHeader('Google Calendar', padding: EdgeInsets.fromLTRB(4, 20, 4, 8)),
              SoftCard(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.event_available_rounded),
                      title: const Text('Export upcoming tasks (.ics)'),
                      subtitle: const Text('Open the file with Google Calendar to add them'),
                      onTap: () => _exportCalendar(upcomingOnly: true),
                    ),
                    const Divider(indent: 16, endIndent: 16),
                    ListTile(
                      leading: const Icon(Icons.history_rounded),
                      title: const Text('Export all tasks (.ics)'),
                      onTap: () => _exportCalendar(upcomingOnly: false),
                    ),
                    const Divider(indent: 16, endIndent: 16),
                    ListTile(
                      leading: const Icon(Icons.file_open_outlined),
                      title: const Text('Import calendar file (.ics)'),
                      subtitle: const Text(
                        'In Google Calendar on the web: Settings, Import & export, Export. Then pick the .ics file here.',
                      ),
                      onTap: _importCalendar,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Text(
                  'Tip: any single task can be sent to Google Calendar from its details sheet.',
                  style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                ),
              ),
              const SectionHeader('Danger zone', padding: EdgeInsets.fromLTRB(4, 20, 4, 8)),
              SoftCard(
                padding: EdgeInsets.zero,
                child: ListTile(
                  leading: Icon(Icons.delete_forever_outlined, color: scheme.error),
                  title: Text('Erase all data', style: TextStyle(color: scheme.error)),
                  onTap: _eraseAll,
                ),
              ),
            ],
          ),
          if (_busy)
            const Positioned.fill(
              child: ColoredBox(
                color: Color(0x33000000),
                child: Center(child: CircularProgressIndicator()),
              ),
            ),
        ],
      ),
    );
  }
}
