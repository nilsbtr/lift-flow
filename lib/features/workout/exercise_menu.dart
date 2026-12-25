import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/units.dart';
import '../../providers.dart';
import '../../widgets/common.dart';
import '../gym/exercise_editor_sheet.dart';
import '../gym/exercise_picker_sheet.dart';
import 'workout_controller.dart';

/// Asks for the note of [exercise] in this workout and stores it.
Future<void> editExerciseNote(
  BuildContext context,
  WorkoutEditor editor,
  DraftExercise exercise,
) async {
  final note = await askNote(
    context,
    title: 'Note for this workout',
    hint: 'Only for today, e.g. left knee sore',
    initial: exercise.note ?? '',
  );
  if (note != null) editor.setExerciseNote(exercise.id, note);
}

/// Overflow menu of an exercise in a workout.
class ExerciseMenu extends ConsumerWidget {
  const ExerciseMenu({
    super.key,
    required this.workoutId,
    required this.exercise,
    required this.canLink,
    required this.linked,
  });
  final int workoutId;
  final DraftExercise exercise;

  /// Whether the exercise below can join the superset of this one.
  final bool canLink;

  /// Whether it is in a superset.
  final bool linked;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ex = exercise;
    final editor = ref.read(workoutEditorProvider(workoutId).notifier);

    Future<void> edit() async {
      final updated = await showExerciseEditor(context, existing: ex.exercise);
      if (updated != null) editor.refreshExercise(updated);
    }

    Future<void> setRest() async {
      final rest = await showDialog<({int? seconds})>(
        context: context,
        builder: (_) => _RestDialog(
          exercise: ex.exercise.name,
          current: ex.restSeconds,
          fallback: ref.read(settingsProvider).defaultRestSeconds,
        ),
      );
      if (rest != null) editor.setRest(ex.id, rest.seconds);
    }

    Future<void> replace() async {
      final draft = ref.read(workoutEditorProvider(workoutId)).value;
      final picked = await pickExercise(
        context,
        title: 'Replace ${ex.exercise.name}',
        exclude: {
          for (final e in draft?.exercises ?? const <DraftExercise>[])
            e.exercise.id,
        },
      );
      if (picked == null) return;
      final cleared = await editor.replaceExercise(ex.id, picked);
      if (cleared && context.mounted) {
        toast(context, 'Loads cleared to fit ${picked.name}');
      }
    }

    Future<void> remove() async {
      final hasDone = ex.sets.any((s) => s.isCompleted);
      if (hasDone &&
          !await confirm(
            context,
            title: 'Remove ${ex.exercise.name}?',
            message: 'Its logged sets will be removed.',
            action: 'Remove',
            destructive: true,
          )) {
        return;
      }
      await editor.removeExercise(ex.id);
    }

    return OverflowMenu(
      tooltip: 'Exercise options',
      onCard: true,
      actions: [
        MenuAction('Edit exercise', edit),
        MenuAction(
          ex.note == null ? 'Add note' : 'Edit note',
          () => editExerciseNote(context, editor, ex),
        ),
        MenuAction('Rest time', setRest),
        MenuAction('Replace exercise', replace),
        if (canLink)
          MenuAction(
            linked ? 'Add next to superset' : 'Superset with next',
            () => editor.linkWithNext(ex.id),
          ),
        if (linked)
          MenuAction('Remove from superset', () => editor.unlink(ex.id)),
        MenuAction('Remove exercise', remove, danger: true),
      ],
    );
  }
}

/// Asks for the rest after a set. Pops null on cancel and a null `seconds` to
/// go back to [fallback], the default from settings.
class _RestDialog extends StatefulWidget {
  const _RestDialog({
    required this.exercise,
    required this.current,
    required this.fallback,
  });
  final String exercise;
  final int? current;
  final int fallback;

  @override
  State<_RestDialog> createState() => _RestDialogState();
}

class _RestDialogState extends State<_RestDialog> {
  /// Null for the default.
  late var _rest = widget.current;

  @override
  Widget build(BuildContext context) => InputDialog(
    title: 'Rest after ${widget.exercise}',
    message: _rest == null
        ? 'Default from settings'
        : 'Default is ${fmtClock(widget.fallback)}',
    onSubmit: () => Navigator.pop(context, (seconds: _rest)),
    reset: _rest == null
        ? null
        : DialogAction(
            'Use default',
            onPressed: () => Navigator.pop(context, (seconds: null)),
          ),
    children: [
      RestStepper(
        seconds: _rest ?? widget.fallback,
        onChanged: (v) => setState(() => _rest = v),
        muted: _rest == null,
        large: true,
      ),
    ],
  );
}
