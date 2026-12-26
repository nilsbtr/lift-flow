import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/units.dart';
import '../../providers.dart';
import '../../widgets/common.dart';
import '../../widgets/picker.dart';
import '../gym/exercise_editor_sheet.dart';
import '../gym/exercise_picker_sheet.dart';
import 'set_menu_sheet.dart';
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
    final provider = workoutEditorProvider(workoutId);
    final editor = ref.read(provider.notifier);

    Future<void> edit() async {
      // The editor looks at what is stored.
      editor.flush();
      final updated = await showExerciseEditor(context, existing: ex.exercise);
      if (updated != null) await editor.refreshExercise(updated);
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
      final draft = ref.read(provider).value;
      final picked = await pickExercise(
        context,
        title: 'Replace ${ex.exercise.name}',
        // Mostly its equipment is taken, so the same muscle comes first.
        group: ex.exercise.muscleGroup,
        exclude: {
          for (final e in draft?.exercises ?? const <DraftExercise>[])
            e.exercise.id,
        },
      );
      if (picked == null || !context.mounted) return;
      final now = ref.read(provider).value?.byId(ex.id);
      if (now == null) return;
      // A done set is what was lifted, so who changes it has to say so.
      final done = [
        for (final (i, s) in now.sets.indexed)
          if (s.isCompleted || (draft?.isEntered(now, i) ?? false)) s,
      ].length;
      var openOnly = false;
      if ((draft?.isLive ?? false) && done > 0 && done < now.sets.length) {
        final choice = await pickOption(
          context,
          title: 'Replace with ${picked.name}',
          values: const [true, false],
          label: (open) => open ? 'Only the open sets' : 'All sets',
          subtitle: (open) => open
              ? '${done == 1 ? 'The done set stays' : 'The $done done sets stay'} '
                    'with ${ex.exercise.name}'
              : 'If it was ${picked.name} from the start',
        );
        if (choice == null) return;
        openOnly = choice;
      }
      final result = await editor.replaceExercise(
        ex.id,
        picked,
        openOnly: openOnly,
      );
      if (result == null || !context.mounted) return;
      final bar = toastUndo(
        context,
        result.cleared
            ? 'Loads cleared to fit ${picked.name}'
            : 'Replaced with ${picked.name}',
        onUndo: result.undo,
      );
      // Undo brings the old sets back, so it must not outlive a change to them.
      final sets = ref.listenManual(
        provider.select(
          (d) => Object.hashAll([
            for (final e in d.value?.exercises ?? const <DraftExercise>[])
              ...e.sets,
          ]),
        ),
        (_, _) => bar.close(),
      );
      unawaited(bar.closed.then((_) => sets.close()));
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
        MenuAction(
          'Remove exercise',
          () => removeExerciseWithUndo(context, editor, ex),
          danger: true,
        ),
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
