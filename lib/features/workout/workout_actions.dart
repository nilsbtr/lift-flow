import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/database.dart';
import '../../domain/history.dart';
import '../../providers.dart';
import '../../widgets/common.dart';

/// Starts a workout (optionally from a template, or repeating [repeat]),
/// guarding against a live one.
Future<void> startWorkout(
  BuildContext context,
  WidgetRef ref, {
  int? templateId,
  Workout? repeat,
}) async {
  final repo = ref.read(workoutRepoProvider);
  final live = await repo.getLive();
  if (!context.mounted) return;
  if (live != null) {
    // Finishing and discarding stay in the workout, with their questions.
    final resume = await confirm(
      context,
      title: 'Workout in progress',
      message:
          '“${live.name}” is still running. Finish or discard it before you '
          'start another.',
      action: 'Resume',
    );
    if (resume && context.mounted) context.go('/workout');
    return;
  }

  try {
    if (repeat == null) {
      await repo.start(templateId: templateId);
    } else {
      final items = await ref
          .read(templateRepoProvider)
          .itemsFromWorkout(repeat.id);
      await repo.start(
        templateId: repeat.templateId,
        name: repeat.name,
        items: items,
      );
    }
  } on Exception {
    return;
  }
  if (context.mounted) context.go('/workout');
}

/// Asks for the day, then opens an empty past workout in the editor, where the
/// times can be set. It is not live, so this also works during a running one.
Future<void> logPastWorkout(BuildContext context, WidgetRef ref) async {
  final now = DateTime.now();
  final day = await showDatePicker(
    context: context,
    initialDate: now,
    firstDate: DateTime(2000),
    lastDate: now,
    helpText: 'Workout date',
  );
  if (day == null || !context.mounted) return;
  final start = pastWorkoutStart(day, now);
  final id = await ref
      .read(workoutRepoProvider)
      .createPast(
        start,
        start.add(kPastWorkoutLength),
        bodyweightKg: ref.read(settingsProvider).bodyweightKg,
      );
  if (context.mounted) await context.push('/history/log/$id');
}

/// Asks once for the notifications that rest alerts need. Called when the
/// first rest starts, where it is clear what they are for.
Future<void> askForNotifications(WidgetRef ref) async {
  final s = ref.read(settingsProvider);
  if (s.permissionsPrompted) return;
  if (s.restAlerts) await ref.read(notificationsProvider).requestPermission();
  await ref
      .read(settingsProvider.notifier)
      .update(const AppSettingsCompanion(permissionsPrompted: Value(true)));
}
