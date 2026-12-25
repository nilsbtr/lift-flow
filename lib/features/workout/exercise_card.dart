import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/enums.dart';
import '../../domain/loading.dart';
import '../../domain/set_plan.dart';
import '../../domain/supersets.dart';
import '../../domain/units.dart';
import '../../providers.dart';
import '../../theme/app_icons.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/common.dart';
import '../../widgets/set_actions.dart';
import '../gym/exercise_editor_sheet.dart';
import '../gym/exercise_picker_sheet.dart';
import 'next_load.dart';
import 'note_line.dart';
import 'set_columns.dart';
import 'set_menu_hint.dart';
import 'set_menu_sheet.dart';
import 'set_row.dart';
import 'workout_controller.dart';

/// Asks for the rest after a set of one exercise. Returns null on cancel and
/// a null `seconds` to go back to [fallback], the default from settings.
Future<({int? seconds})?> _askRest(
  BuildContext context, {
  required String exercise,
  required int? current,
  required int fallback,
}) {
  var seconds = current ?? fallback;
  return showDialog<({int? seconds})>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('Rest after $exercise'),
      content: StatefulBuilder(
        builder: (ctx, setState) => Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            IconButton(
              tooltip: 'Shorter',
              onPressed: seconds > 15
                  ? () => setState(() => seconds -= 15)
                  : null,
              icon: const AppIcon(AppIcons.minus),
            ),
            SizedBox(
              width: 72,
              child: Text(
                fmtClock(seconds),
                textAlign: TextAlign.center,
                style: Theme.of(ctx).textTheme.headlineSmall
                    ?.copyWith(fontFeatures: Fonts.tabular),
              ),
            ),
            IconButton(
              tooltip: 'Longer',
              onPressed: seconds < 600
                  ? () => setState(() => seconds += 15)
                  : null,
              icon: const AppIcon(AppIcons.plus),
            ),
          ],
        ),
      ),
      actions: [
        if (current != null)
          TextButton(
            onPressed: () => Navigator.pop(ctx, (seconds: null)),
            child: Text('Use default (${fmtClock(fallback)})'),
          ),
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(ctx, (seconds: seconds)),
          child: const Text('Save'),
        ),
      ],
    ),
  );
}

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

  WorkoutEditor get _editor =>
      ref.read(workoutEditorProvider(widget.workoutId).notifier);

  Future<void> _editNote(DraftExercise ex) async {
    final note = await askNote(
      context,
      title: 'Note for this workout',
      hint: 'Only for today, e.g. left knee sore',
      initial: ex.note ?? '',
    );
    if (note != null) _editor.setExerciseNote(ex.id, note);
  }

  Future<void> _replace(DraftExercise ex) async {
    final draft = ref.read(workoutEditorProvider(widget.workoutId)).value;
    final picked = await pickExercise(
      context,
      title: 'Replace ${ex.exercise.name}',
      exclude: {
        for (final e in draft?.exercises ?? const <DraftExercise>[])
          e.exercise.id,
      },
    );
    if (picked == null) return;
    final cleared = await _editor.replaceExercise(ex.id, picked);
    if (cleared && mounted) {
      toast(context, 'Loads cleared to fit ${picked.name}');
    }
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
    if (ex == null) return const SizedBox.shrink();

    // Collapses when the last set is completed and opens again as soon as a
    // set is open. A past workout starts expanded, since it is there to edit.
    final allDone = ex.sets.isNotEmpty && ex.sets.every((s) => s.isCompleted);
    if (allDone != _allDone) {
      _collapsed = allDone && (live || _allDone != null);
      _allDone = allDone;
    }
    final collapsed = _collapsed;
    final records = ex.records(bodyweight);
    final text = CardText.of(context);
    final lift = LiftColors.of(context);
    final scheme = Theme.of(context).colorScheme;
    final editor = ref.read(provider.notifier);
    final shared = ex.sharedTarget;
    final target = fmtPlan(shared, ex.exercise, unit);
    final plates = ref.watch(settingsProvider.select((s) => s.plates));
    final barKg = ex.barKg;
    final bar = ex.type == TrackingType.weights && barKg != null
        ? BarSetup(
            barKg,
            parsePlates(plates, unit),
            entry: ex.exercise.plateEntry,
            curved: ex.exercise.equipment == Equipment.szBar,
          )
        : null;
    final warmups = ex.warmups();
    final increase = ex.increaseKg;
    final superset = widget.superset;
    final meta = [
      if (target.isNotEmpty) 'Target $target',
      if (ex.restSeconds case final rest?) 'Rest ${fmtClock(rest)}',
    ].join(' · ');

    final header = Padding(
      padding: const EdgeInsets.only(top: Space.xs),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            ex.exercise.name,
            style: text.title.copyWith(color: scheme.primary),
          ),
          if (superset != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Tag(
                '${supersetLabel(superset.count)} · '
                '${superset.index + 1} of ${superset.count}',
                color: scheme.primary,
              ),
            ),
          if (meta.isNotEmpty) Text(meta, style: text.support),
          if (increase != null)
            Text(
              'Every set reached '
              '${shared.repsMax == null ? 'its top reps' : '${shared.repsMax} reps'} '
              'last time. '
              'Try +${fmtWeight(increase, unit)} ${unit.label}.',
              style: text.support.copyWith(color: scheme.primary),
            ),
          if (ex.exercise.notes case final notes? when notes.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(notes, style: text.support),
            ),
          if (ex.note case final note?)
            NoteLine(
              note,
              semanticsHint: 'Edit note',
              onTap: () => _editNote(ex),
            ),
        ],
      ),
    );

    return Material(
      color: scheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: Radii.mdAll,
        side: BorderSide(color: scheme.outline),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.lg, Space.sm, 0, 0),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: live
                      ? InkWell(
                          borderRadius: Radii.smAll,
                          onTap: () =>
                              context.go('/workout/exercise/${ex.exercise.id}'),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(
                              minHeight: kMinTap,
                            ),
                            child: header,
                          ),
                        )
                      : header,
                ),
                PopupMenuButton<String>(
                  icon: AppIcon(AppIcons.more, color: lift.muted),
                  tooltip: 'Exercise options',
                  onSelected: (v) async {
                    if (v == 'edit') {
                      final updated = await showExerciseEditor(
                        context,
                        existing: ex.exercise,
                      );
                      if (updated != null) editor.refreshExercise(updated);
                    } else if (v == 'note') {
                      await _editNote(ex);
                    } else if (v == 'rest') {
                      final rest = await _askRest(
                        context,
                        exercise: ex.exercise.name,
                        current: ex.restSeconds,
                        fallback: ref.read(settingsProvider).defaultRestSeconds,
                      );
                      if (rest != null) editor.setRest(ex.id, rest.seconds);
                    } else if (v == 'replace') {
                      await _replace(ex);
                    } else if (v == 'link') {
                      await editor.linkWithNext(ex.id);
                    } else if (v == 'unlink') {
                      await editor.unlink(ex.id);
                    } else if (v == 'remove') {
                      final hasDone = ex.sets.any((s) => s.isCompleted);
                      if (hasDone &&
                          !(context.mounted &&
                              await confirm(
                                context,
                                title: 'Remove ${ex.exercise.name}?',
                                message: 'Its logged sets will be removed.',
                                action: 'Remove',
                                destructive: true,
                              ))) {
                        return;
                      }
                      await editor.removeExercise(ex.id);
                    }
                  },
                  itemBuilder: (_) => [
                    const PopupMenuItem(
                      value: 'edit',
                      child: Text('Edit exercise'),
                    ),
                    PopupMenuItem(
                      value: 'note',
                      child: Text(ex.note == null ? 'Add note' : 'Edit note'),
                    ),
                    const PopupMenuItem(
                      value: 'rest',
                      child: Text('Rest time'),
                    ),
                    const PopupMenuItem(
                      value: 'replace',
                      child: Text('Replace exercise'),
                    ),
                    if (widget.canLink)
                      PopupMenuItem(
                        value: 'link',
                        child: Text(
                          superset == null
                              ? 'Superset with next'
                              : 'Add next to superset',
                        ),
                      ),
                    if (superset != null)
                      const PopupMenuItem(
                        value: 'unlink',
                        child: Text('Remove from superset'),
                      ),
                    PopupMenuItem(
                      value: 'remove',
                      child: Text(
                        'Remove',
                        style: TextStyle(color: scheme.error),
                      ),
                    ),
                  ],
                ),
                ReorderableDragStartListener(
                  index: widget.index,
                  child: Padding(
                    padding: const EdgeInsets.all(Space.md),
                    child: AppIcon(AppIcons.drag, color: lift.muted),
                  ),
                ),
              ],
            ),
          ),
          AnimatedSize(
            duration: Motion.of(context, Motion.medium),
            curve: Motion.curve,
            alignment: Alignment.topCenter,
            child: collapsed
                ? _DoneSummary(
                    exercise: ex,
                    unit: unit,
                    record: records.isNotEmpty,
                    onTap: () => setState(() => _collapsed = false),
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SizedBox(height: Space.xs),
                      if (widget.index == 0) const SetMenuHint(),
                      if (bar != null && live)
                        NextLoad(exercise: ex, bar: bar, unit: unit),
                      SetHeader(exercise: ex, unit: unit, effort: effort),
                      const SizedBox(height: Space.xs),
                      for (var i = 0; i < ex.sets.length; i++)
                        Dismissible(
                          key: ValueKey(ex.sets[i].id),
                          direction: DismissDirection.endToStart,
                          background: Container(
                            color: scheme.error.withValues(alpha: 0.9),
                            alignment: Alignment.centerRight,
                            padding: const EdgeInsets.only(right: Space.xl),
                            child: AppIcon(
                              AppIcons.trash,
                              color: scheme.onError,
                            ),
                          ),
                          onDismissed: (_) => removeSetWithUndo(
                            context,
                            editor,
                            ex.id,
                            ex.sets[i].id,
                          ),
                          child: SetRow(
                            key: ValueKey('row-${ex.sets[i].id}'),
                            workoutId: workoutId,
                            exercise: ex,
                            index: i,
                            unit: unit,
                            effort: effort,
                            records: records[ex.sets[i].id] ?? const {},
                            bar: bar,
                            pictured: live && i == ex.nextOpen,
                            showTarget: !ex.sets[i].plan.sameTarget(shared),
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
                    ],
                  ),
          ),
        ],
      ),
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
    final n = exercise.sets.length;
    final sets = [
      for (final s in exercise.sets)
        fmtSet(
          type: exercise.type,
          mode: exercise.mode,
          loadKg: s.loadKg,
          reps: s.reps,
          durationSeconds: s.durationSeconds,
          distanceM: s.distanceM,
          unit: unit,
        ),
    ].join(', ');
    return Semantics(
      button: true,
      hint: 'Show sets',
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            Space.lg,
            Space.sm,
            Space.lg,
            Space.md,
          ),
          child: Row(
            children: [
              AppIcon(
                AppIcons.checkSolid,
                size: IconSizes.sm,
                color: lift.done,
              ),
              const SizedBox(width: Space.sm),
              Expanded(
                child: Text(
                  '${fmtCount(n, 'set')} done · $sets',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodyMedium
                      ?.copyWith(color: lift.muted),
                ),
              ),
              if (record) ...[
                const SizedBox(width: Space.sm),
                AppIcon(
                  AppIcons.trophySolid,
                  size: IconSizes.sm,
                  color: lift.record,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
