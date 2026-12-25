import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../providers.dart';
import '../../widgets/common.dart';
import '../workout/workout_controller.dart';

/// Saves a JSON backup through the system file picker and records the date.
/// Shared by Settings and the Home nudge.
Future<void> exportBackup(BuildContext context, WidgetRef ref) async {
  try {
    final bytes = await ref.read(backupProvider).export();
    final name =
        'lift_flow_${DateFormat('yyyyMMdd_HHmm').format(DateTime.now())}.json';
    final uri = await FilePicker.saveFile(
      dialogTitle: 'Save backup',
      fileName: name,
      bytes: bytes,
      mimeType: 'application/json',
    );
    if (uri == null) return;
    await ref.read(settingsProvider.notifier).markBackedUp();
    if (context.mounted) toast(context, 'Backup saved');
  } catch (e) {
    if (context.mounted) toast(context, 'Export failed');
  }
}

/// Saves every completed set as a CSV file. It isn't a backup, so the backup
/// date stays as it is.
Future<void> exportSetsCsv(BuildContext context, WidgetRef ref) async {
  try {
    final unit = ref.read(settingsProvider).weightUnit;
    final bytes = await ref.read(backupProvider).exportCsv(unit);
    final stamp = DateFormat('yyyyMMdd_HHmm').format(DateTime.now());
    final uri = await FilePicker.saveFile(
      dialogTitle: 'Save sets',
      fileName: 'lift_flow_sets_$stamp.csv',
      bytes: bytes,
      mimeType: 'text/csv',
    );
    if (uri != null && context.mounted) toast(context, 'Sets saved');
  } catch (e) {
    if (context.mounted) toast(context, 'Export failed');
  }
}

/// Drops what the app kept in memory about the old data, after an import or
/// delete-all. Streams over the database update by themselves; the rest
/// doesn't: workout editors, a running set stopwatch, the asked-about-forgotten
/// set, searches and filters, the rest timer (and its notifications) and the
/// settings, whose startup copy is stale. The reminders follow the settings
/// that came with the file.
Future<void> resetAppState(WidgetRef ref) async {
  ref.read(restTimerProvider.notifier).skip();
  ref.invalidate(workoutEditorProvider);
  ref.invalidate(setStopwatchProvider);
  ref.invalidate(forgottenAskedProvider);
  ref.read(dataResetProvider.notifier).bump();
  unawaited(ref.read(notificationsProvider).clear());
  await ref.read(settingsProvider.notifier).reload();
  await ref.read(customEquipmentProvider.notifier).reload();
  await ref.read(settingsProvider.notifier).syncReminders();
}
