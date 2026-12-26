import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/enums.dart';
import '../../domain/equipment.dart';
import '../../domain/loading.dart';
import '../../domain/set_plan.dart';
import '../../domain/units.dart';
import '../../providers.dart';
import '../../theme/app_icons.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/common.dart';
import '../../widgets/set_actions.dart';
import 'exercise_menu.dart';
import 'next_load.dart';
import 'note_line.dart';
import 'set_columns.dart';
import 'set_menu_hint.dart';
import 'set_menu_sheet.dart';
import 'set_row.dart';
import 'workout_controller.dart';

/// An exercise of a workout with its sets.
class ExerciseCard extends ConsumerStatefulWidget {
  const ExerciseCard({
    super.key,
    required this.workoutId,
    required this.exerciseId,
    required this.index,
    this.superset,
    this.canLink = false,
  });

  final int workoutId;
  final int exerciseId;
  final int index;

  /// Its place in a superset, if it is in one.
  final ({int index, int count})? superset;

  /// Whether the exercise below can be linked to this one.
  final bool canLink;

  @override
  ConsumerState<ExerciseCard> createState() => _ExerciseCardState();
}

class _ExerciseCardState extends ConsumerState<ExerciseCard> {
  bool? _allDone;
  bool _collapsed = false;

  /// The set (id) with the cursor.
  int? _typingIn;

  void _onTyping(int setId, bool typing) {
    if (typing == (_typingIn == setId)) return;
    // The next row may have the focus already.
    setState(() => _typingIn = typing ? setId : null);
  }

  @override
  Widget build(BuildContext context) {
    final workoutId = widget.workoutId;
    final provider = workoutEditorProvider(workoutId);
    final ex = ref.watch(
      provider.select((a) => a.value?.byId(widget.exerciseId)),
    );
    final live = ref.watch(provider.select((a) => a.value?.isLive ?? true));
    final unit = ref.watch(settingsProvider.select((s) => s.weightUnit));
    final effort = ref.watch(settingsProvider.select((s) => s.effortMode));
    final bodyweight = live
        ? ref.watch(settingsProvider.select((s) => s.bodyweightKg))
        : ref.watch(provider.select((a) => a.value?.bodyweightKg));
    final plates = ref.watch(settingsProvider.select((s) => s.plates));
    if (ex == null) return const SizedBox.shrink();

    // Collapses when the last set is completed and opens again as soon as a
    // set is open. A past workout starts expanded, since it is there to edit.
    final allDone = ex.sets.isNotEmpty && ex.sets.every((s) => s.isCompleted);
    if (allDone != _allDone) {
      _collapsed = allDone && (live || _allDone != null);
      _allDone = allDone;
    }
    final records = ex.records(bodyweight);
    final editor = ref.read(provider.notifier);
    final shared = ex.sharedTarget;
    final barKg = ex.barKg;
    final bar = ex.type == TrackingType.weights && barKg != null
        ? BarSetup(
            barKg,
            parsePlates(plates, unit),
            entry: ex.exercise.plateEntry,
            curved: ex.exercise.equipment == Equipment.szBar,
          )
        : null;
    // While typing in an open set, its plates are what counts.
    final typingIn = ex.sets.indexWhere(
      (s) => s.id == _typingIn && !s.isCompleted,
    );
    final pictured = typingIn < 0 ? ex.nextOpen : typingIn;
    final warmups = ex.warmups();

    return FlatCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _Header(
                  exercise: ex,
                  unit: unit,
                  superset: widget.superset,
                  onTap: live
                      ? () => context.go('/workout/exercise/${ex.exercise.id}')
                      : null,
                  onNote: () => editExerciseNote(context, editor, ex),
                ),
              ),
              ExerciseMenu(
                workoutId: workoutId,
                exercise: ex,
                canLink: widget.canLink,
                linked: widget.superset != null,
              ),
              DragHandle(index: widget.index),
            ],
          ),
          Reveal(
            child: !_collapsed
                ? null
                : _DoneSummary(
                    exercise: ex,
                    unit: unit,
                    record: records.isNotEmpty,
                    onTap: () => setState(() => _collapsed = false),
                  ),
          ),
          Reveal(
            child: _collapsed
                ? null
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (bar != null && live)
                        NextLoad(
                          exercise: ex,
                          index: pictured,
                          bar: bar,
                          unit: unit,
                        ),
                      SetHeader(exercise: ex, unit: unit, effort: effort),
                      const SizedBox(height: Space.xs),
                      for (final (i, set) in ex.sets.indexed)
                        SwipeToDelete(
                          key: ValueKey(set.id),
                          onDelete: () =>
                              removeSetWithUndo(context, editor, ex.id, set.id),
                          child: SetRow(
                            key: ValueKey('row-${set.id}'),
                            workoutId: workoutId,
                            exercise: ex,
                            index: i,
                            unit: unit,
                            effort: effort,
                            records: records[set.id] ?? const {},
                            bar: bar,
                            pictured: live && i == pictured,
                            onTyping: (typing) => _onTyping(set.id, typing),
                            showTarget: !set.plan.sameTarget(shared),
                          ),
                        ),
                      SetActions(
                        onAdd: () => editor.addSet(ex.id),
                        onWarmup: () => editor.addWarmups(ex.id),
                        showWarmup: warmups.isNotEmpty,
                        warmupTooltip: [
                          for (final w in warmups)
                            '${fmtWeight(w.loadKg, unit)} $kTimes ${w.reps}',
                        ].join(', '),
                        trailing: allDone
                            ? TextButton(
                                onPressed: () =>
                                    setState(() => _collapsed = true),
                                child: const Text('Hide sets'),
                              )
                            : null,
                      ),
                      // Comes with the first ✓, so it must not move the sets.
                      SetMenuHint(
                        due:
                            widget.index == 0 &&
                            ex.sets.any((s) => s.isCompleted),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

/// Name, superset, target and notes. A tap opens the exercise, where that is
/// possible, and the name then has the color of a link.
class _Header extends StatelessWidget {
  const _Header({
    required this.exercise,
    required this.unit,
    required this.superset,
    required this.onTap,
    required this.onNote,
  });
  final DraftExercise exercise;
  final WeightUnit unit;
  final ({int index, int count})? superset;
  final VoidCallback? onTap;
  final VoidCallback onNote;

  @override
  Widget build(BuildContext context) {
    final ex = exercise;
    final text = CardText.of(context);
    final primary = Theme.of(context).colorScheme.primary;
    final shared = ex.sharedTarget;
    final target = fmtPlan(shared, ex.exercise, unit);
    final meta = [
      if (target.isNotEmpty) 'Target $target',
      if (ex.restSeconds case final rest?) 'Rest ${fmtClock(rest)}',
    ].join(' · ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InkWell(
          onTap: onTap,
          child: Padding(
            // The first line is level with the buttons beside it.
            padding: const EdgeInsets.fromLTRB(Space.lg, Space.md, 0, Space.sm),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 2,
              children: [
                Text(
                  ex.exercise.name,
                  style: onTap == null
                      ? text.title
                      : text.title.copyWith(color: primary),
                ),
                if (superset case final s?) SupersetTag(s),
                if (meta.isNotEmpty) Text(meta, style: text.support),
                if (ex.increaseKg case final increase?)
                  Text(
                    'Every set reached '
                    '${shared.repsMax == null ? 'its top reps' : '${shared.repsMax} reps'} '
                    'last time. '
                    'Try +${fmtWeight(increase, unit)} ${unit.label}.',
                    style: text.support.copyWith(color: primary),
                  ),
                if (ex.exercise.notes case final notes? when notes.isNotEmpty)
                  Text(notes, style: text.support),
              ],
            ),
          ),
        ),
        if (ex.note case final note?)
          Padding(
            padding: const EdgeInsets.only(left: Space.lg),
            child: NoteLine(note, semanticsHint: 'Edit note', onTap: onNote),
          ),
      ],
    );
  }
}

/// What a collapsed exercise card shows instead of its sets.
class _DoneSummary extends StatelessWidget {
  const _DoneSummary({
    required this.exercise,
    required this.unit,
    required this.record,
    required this.onTap,
  });

  final DraftExercise exercise;
  final WeightUnit unit;
  final bool record;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final lift = LiftColors.of(context);
    final sets = [
      for (final s in exercise.sets)
        fmtSet(
          type: exercise.type,
          loadKg: s.loadKg,
          reps: s.reps,
          durationSeconds: s.durationSeconds,
          distanceM: s.distanceM,
          distanceUnit: exercise.exercise.distanceIn(unit),
          unit: unit,
        ),
    ].join(', ');
    return Semantics(
      button: true,
      hint: 'Show sets',
      child: CardRow(
        onTap: onTap,
        child: Row(
          spacing: Space.sm,
          children: [
            AppIcon(AppIcons.checkSolid, size: IconSizes.sm, color: lift.done),
            Expanded(
              child: Text(
                '${fmtCount(exercise.sets.length, 'set')} done · $sets',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: CardText.of(context).support,
              ),
            ),
            if (record)
              AppIcon(
                AppIcons.trophySolid,
                size: IconSizes.sm,
                color: lift.record,
              ),
            const RowChevron(),
          ],
        ),
      ),
    );
  }
}
