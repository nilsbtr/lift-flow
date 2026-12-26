import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/backup_service.dart';
import '../../domain/dates.dart';
import '../../providers.dart';
import '../../theme/app_icons.dart';
import '../../widgets/common.dart';
import 'backup_actions.dart';
import 'settings_section.dart';

/// Backup, export and reset.
class DataSettings extends ConsumerWidget {
  const DataSettings({super.key, required this.onBusy});

  /// Nothing else may change while a file is read or written.
  final ValueChanged<bool> onBusy;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lastBackup = ref.watch(
      settingsProvider.select((s) => s.lastBackupAt),
    );
    final error = Theme.of(context).colorScheme.error;

    Future<void> run(Future<void> Function() job) async {
      onBusy(true);
      try {
        await job();
      } finally {
        onBusy(false);
      }
    }

    return SettingsSection(
      'Data',
      children: [
        ListTile(
          leading: const AppIcon(AppIcons.exportFile),
          title: const Text('Export backup'),
          subtitle: Text(
            lastBackup == null
                ? 'All data as a JSON file · never backed up'
                : 'All data as a JSON file · last backup '
                      '${fmtRecentDate(lastBackup)}',
          ),
          onTap: () => run(() => exportBackup(context, ref)),
        ),
        ListTile(
          leading: const AppIcon(AppIcons.table),
          title: const Text('Export sets as CSV'),
          subtitle: const Text('One row per set, for spreadsheets'),
          onTap: () => run(() => exportSetsCsv(context, ref)),
        ),
        ListTile(
          leading: const AppIcon(AppIcons.importFile),
          title: const Text('Import backup'),
          subtitle: const Text('Replace all data from a file'),
          onTap: () => _import(context, ref, run),
        ),
        ListTile(
          leading: AppIcon(AppIcons.trash, color: error),
          title: Text('Delete all data', style: TextStyle(color: error)),
          onTap: () => _deleteAll(context, ref),
        ),
      ],
    );
  }

  /// Import and delete-all would orphan the running workout.
  bool _blockedByWorkout(BuildContext context, WidgetRef ref) {
    final blocked = ref.read(liveWorkoutProvider) != null;
    if (blocked) toast(context, BackupBlockedException.message);
    return blocked;
  }

  Future<void> _import(
    BuildContext context,
    WidgetRef ref,
    Future<void> Function(Future<void> Function()) run,
  ) async {
    if (_blockedByWorkout(context, ref)) return;
    final ok = await confirm(
      context,
      title: 'Import backup?',
      message: 'This replaces all current data, including history.',
      action: 'Choose file',
      destructive: true,
    );
    if (!ok) return;
    final file = await FilePicker.pickFile(dialogTitle: 'Choose backup');
    if (file == null || !context.mounted) return;
    await run(() async {
      String result;
      try {
        final size = file.lengthSync() ?? await file.length();
        if (size != null && size > kMaxBackupBytes) {
          throw const BackupFormatException('Backup file is too large.');
        }
        final bytes = await file.readAsBytes();
        await ref.read(backupProvider).import(bytes);
        await resetAppState(ref);
        result = 'Backup imported';
      } on BackupFormatException catch (e) {
        result = e.message;
      } on BackupBlockedException catch (e) {
        result = e.toString();
      } catch (e) {
        result = 'Import failed';
      }
      if (context.mounted) toast(context, result);
    });
  }

  Future<void> _deleteAll(BuildContext context, WidgetRef ref) async {
    if (_blockedByWorkout(context, ref)) return;
    final ok = await confirm(
      context,
      title: 'Delete all data?',
      message:
          'Exercises, templates, history and settings will be removed. '
          'This can’t be undone.',
      action: 'Delete everything',
      destructive: true,
    );
    if (!ok) return;
    try {
      await ref.read(backupProvider).deleteAll();
      await resetAppState(ref);
      if (context.mounted) toast(context, 'All data deleted');
    } on BackupBlockedException catch (e) {
      if (context.mounted) toast(context, e.toString());
    }
  }
}
