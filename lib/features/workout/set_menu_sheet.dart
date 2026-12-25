import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../data/enums.dart';
import '../../domain/loading.dart';
import '../../domain/set_plan.dart';
import '../../theme/app_icons.dart';
import '../../theme/tokens.dart';
import '../../widgets/bar_view.dart';
import '../../widgets/common.dart';
import '../../widgets/set_type.dart';
import 'workout_controller.dart';

enum _SetAction { note, delete }

/// Set type, note and delete for one set of [exercise]. With a [bar], it shows
/// the plates for the weight of the set. Only the types that fit the exercise
/// are offered, see [setTypeChoices].
Future<void> showSetMenu(
  BuildContext context, {
  required WorkoutEditor editor,
  required DraftExercise exercise,
  required int setId,
  BarSetup? bar,
  WeightUnit unit = WeightUnit.kg,
}) async {
  final index = exercise.sets.indexWhere((s) => s.id == setId);
  if (index < 0) return;
  final set = exercise.sets[index];
  final label = setLabels(exercise.sets.map((s) => s.setType))[index];
  final kg = exercise.loadAt(index);
  final note = set.note;
  final result = await showAppSheet<Object>(
    context,
    (ctx) => SetMenuSheet(
      title: setSemantics(set.setType, label),
      type: set.setType,
      choices: setTypeChoices(exercise.exercise, set.setType),
      tracking: exercise.type,
      actions: [
        if (bar != null && kg != null) _Plates(bar, kg, unit),
        SetMenuAction(
          icon: AppIcons.note,
          title: note == null ? 'Add note' : 'Edit note',
          subtitle: note == null
              ? null
              : Text(note, maxLines: 2, overflow: TextOverflow.ellipsis),
          onTap: () => Navigator.pop(ctx, _SetAction.note),
        ),
        SetMenuAction(
          icon: AppIcons.trash,
          title: 'Delete set',
          danger: true,
          onTap: () => Navigator.pop(ctx, _SetAction.delete),
        ),
      ],
    ),
  );
  if (!context.mounted) return;
  switch (result) {
    case final SetType type:
      editor.setType(exercise.id, setId, type);
    case _SetAction.note:
      final note = await askNote(
        context,
        title: 'Set note',
        hint: 'Grip, tempo, how it felt…',
        initial: set.note ?? '',
      );
      if (note != null) editor.setNote(exercise.id, setId, note);
    case _SetAction.delete:
      removeSetWithUndo(context, editor, exercise.id, setId);
  }
}

/// Removes a set and offers Undo.
void removeSetWithUndo(
  BuildContext context,
  WorkoutEditor editor,
  int exerciseId,
  int setId,
) => _offerUndo(
  context,
  editor,
  message: 'Set deleted',
  settled: editor.removeSet(exerciseId, setId),
  commit: () => editor.commitDelete(setId: setId),
);

/// Removes an exercise with its sets and offers Undo.
void removeExerciseWithUndo(
  BuildContext context,
  WorkoutEditor editor,
  DraftExercise ex,
) => _offerUndo(
  context,
  editor,
  message: '${ex.exercise.name} removed',
  settled: editor.removeExercise(ex.id),
  commit: () => editor.commitDelete(exerciseId: ex.id),
);

/// Says [message] with an Undo button that runs [undo].
ScaffoldFeatureController<SnackBar, SnackBarClosedReason> offerUndo(
  BuildContext context,
  String message,
  void Function() undo,
) => (ScaffoldMessenger.of(context)..hideCurrentSnackBar()).showSnackBar(
  SnackBar(
    content: Text(message, maxLines: 2, overflow: TextOverflow.ellipsis),
    duration: const Duration(seconds: 4),
    persist: false,
    action: SnackBarAction(label: 'Undo', onPressed: undo),
  ),
);

/// The delete is written when the snackbar closes, or earlier if the workout
/// is finished or left.
void _offerUndo(
  BuildContext context,
  WorkoutEditor editor, {
  required String message,
  required Future<void> settled,
  required Future<void> Function() commit,
}) {
  final messenger = ScaffoldMessenger.of(context);
  var open = true;
  final bar = offerUndo(context, message, editor.undoDelete);
  unawaited(
    bar.closed.then((_) {
      open = false;
      return commit();
    }),
  );
  // Undo must not outlive the delete, e.g. after Finish.
  unawaited(
    settled.then((_) {
      if (open && messenger.mounted) messenger.hideCurrentSnackBar();
    }),
  );
}

/// Asks for a note. Returns null on cancel and '' to remove the note.
Future<String?> askNote(
  BuildContext context, {
  required String title,
  required String hint,
  String initial = '',
}) {
  final ctrl = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: ctrl,
        autofocus: true,
        maxLength: 200,
        minLines: 1,
        maxLines: 3,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(hintText: hint, counterText: ''),
      ),
      actions: [
        if (initial.isNotEmpty)
          TextButton(
            onPressed: () => Navigator.pop(ctx, ''),
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(ctx).colorScheme.error,
            ),
            child: const Text('Remove'),
          ),
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
          child: const Text('Save'),
        ),
      ],
    ),
  );
}

class _Plates extends StatelessWidget {
  const _Plates(this.bar, this.kg, this.unit);
  final BarSetup bar;
  final double kg;
  final WeightUnit unit;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SetMenuAction(
        icon: AppIcons.dumbbell,
        title: bar.oneEnd ? 'Plates on one end' : 'Plates per side',
        subtitle: Text(bar.describe(kg, unit)),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: Space.lg,
          vertical: Space.xs,
        ),
        child: Center(
          child: BarView(
            load: bar.load(kg),
            unit: unit,
            oneEnd: bar.oneEnd,
            curved: bar.curved,
          ),
        ),
      ),
    ],
  );
}
