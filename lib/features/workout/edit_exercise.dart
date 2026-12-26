import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/database.dart';
import '../../providers.dart';
import '../gym/exercise_editor_sheet.dart';
import 'workout_controller.dart';

/// Opens the editor of [exercise]. The live workout, and the one that is open
/// with [workoutId], have their own copy of its sets: they store it first,
/// because the editor may convert what is stored, and follow before it closes,
/// so nobody types over a set that still has its old numbers.
Future<void> editExercise(
  BuildContext context,
  WidgetRef ref,
  Exercise exercise, {
  int? workoutId,
}) async {
  final open = [
    for (final id in {?ref.read(liveWorkoutProvider)?.id, ?workoutId})
      if (workoutEditorProvider(id) case final editor
          when ref.exists(editor) && ref.read(editor).hasValue)
        ref.read(editor.notifier),
  ];
  for (final editor in open) {
    await editor.writeOut();
  }
  if (!context.mounted) return;
  await showExerciseEditor(
    context,
    existing: exercise,
    onSaved: (updated) async {
      for (final editor in open) {
        await editor.refreshExercise(updated);
      }
    },
  );
}
