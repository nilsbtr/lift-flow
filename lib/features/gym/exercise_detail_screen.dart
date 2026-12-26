import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/database.dart';
import '../../data/exercise_repository.dart';
import '../../data/workout_repository.dart';
import '../../domain/dates.dart';
import '../../domain/equipment.dart';
import '../../domain/records.dart';
import '../../domain/stats.dart';
import '../../providers.dart';
import '../../theme/app_icons.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/adaptive.dart';
import '../../widgets/common.dart';
import '../../widgets/exercise_entry_card.dart';
import '../workout/workout_controller.dart';
import 'exercise_editor_sheet.dart';
import 'exercise_stats.dart';
import 'exercise_trend_card.dart';
import 'rep_max_card.dart';

class ExerciseDetailScreen extends ConsumerWidget {
  const ExerciseDetailScreen({
    super.key,
    required this.exerciseId,
    this.canOpenWorkouts = true,
    this.besideList = false,
  });
  final int exerciseId;

  /// Whether the current route has a nested workout route to link to.
  final bool canOpenWorkouts;

  /// Whether the list it was opened from is beside it on a wide window.
  final bool besideList;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(exerciseProvider(exerciseId));
    final logged = ref.watch(exerciseSessionsProvider(exerciseId));
    final back = !(besideList && WindowSize.of(context).twoPane);
    return KeepWhileLeaving(
      key: ValueKey(exerciseId),
      value: switch ((async.value, logged.value)) {
        (final exercise?, final sessions?) => (exercise, sessions),
        _ => null,
      },
      builder: (_, loaded) => switch (loaded) {
        (final exercise, final sessions) => _ExercisePage(
          exercise,
          sessions,
          back: back,
          canOpenWorkouts: canOpenWorkouts,
        ),
        null => Scaffold(
          appBar: PageBar('', back: back),
          body: async.hasValue && async.value == null
              ? const EmptyState(
                  icon: AppIcons.dumbbell,
                  title: 'Exercise not found',
                )
              : PendingView([
                  exerciseProvider(exerciseId),
                  exerciseSessionsProvider(exerciseId),
                ]),
        ),
      },
    );
  }
}

class _ExercisePage extends ConsumerWidget {
  const _ExercisePage(
    this.exercise,
    this.sessions, {
    required this.back,
    required this.canOpenWorkouts,
  });
  final Exercise exercise;

  /// Newest first.
  final List<ExerciseSession> sessions;
  final bool back;
  final bool canOpenWorkouts;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unit = ref.watch(settingsProvider.select((s) => s.weightUnit));
    final effort = ref.watch(settingsProvider.select((s) => s.effortMode));
    final facts = sessionFacts(exercise, sessions);
    final bests = ExerciseBests();
    facts.forEach(bests.add);
    final trends = sessionTrends(facts);
    final records = sessionRecords(exercise, sessions);
    final maxes = hasRepMaxes(exercise.trackingType, exercise.loadMode)
        ? repMaxes(facts)
        : const <RepMax>[];
    final here = GoRouterState.of(context).matchedLocation;

    const side = EdgeInsets.symmetric(horizontal: Space.lg);
    final header = <Widget>[
      Padding(padding: side, child: _About(exercise)),
      Padding(
        padding: const EdgeInsets.all(Space.lg),
        child: StatTiles(
          exerciseStats(exercise, bests, sessions: sessions.length, unit: unit),
        ),
      ),
      if (sessions.isNotEmpty)
        Padding(
          padding: side,
          child: ExerciseCharts(
            exercise: exercise,
            sessions: sessions,
            unit: unit,
          ),
        ),
      if (maxes.isNotEmpty)
        Padding(
          padding: side.copyWith(top: Space.md),
          child: RepMaxCard(exercise: exercise, rows: maxes, unit: unit),
        ),
      const SectionLabel('History'),
      if (sessions.isEmpty)
        Padding(
          padding: side,
          child: Text(
            'No sets logged yet.',
            style: CardText.of(context).support,
          ),
        ),
    ];

    return Scaffold(
      appBar: PageBar(
        exercise.name,
        back: back,
        actions: [
          IconButton(
            tooltip: 'Edit exercise',
            onPressed: () => _edit(context, ref, exercise),
            icon: const AppIcon(AppIcons.edit),
          ),
          OverflowMenu(
            tooltip: 'Exercise options',
            actions: [
              MenuAction(
                exercise.isArchived ? 'Restore exercise' : 'Archive exercise',
                () => ref
                    .read(exerciseRepoProvider)
                    .setArchived(exercise.id, !exercise.isArchived),
              ),
              // One with sessions could only be archived, which it is.
              if (!exercise.isArchived || sessions.isEmpty)
                MenuAction(
                  'Delete exercise',
                  () => _delete(context, ref, exercise),
                  danger: true,
                ),
            ],
          ),
        ],
      ),
      body: ListView.builder(
        padding: const EdgeInsets.only(bottom: Space.xxl),
        itemCount: header.length + sessions.length,
        itemBuilder: (context, i) {
          if (i < header.length) return header[i];
          final s = sessions[i - header.length];
          return Padding(
            padding: side.copyWith(bottom: Space.sm),
            child: ExerciseEntryCard(
              title: fmtRecentDay(s.workout.startedAt),
              support: s.workout.name,
              exercise: exercise,
              sets: s.sets,
              unit: unit,
              effort: effort,
              trend: trends[s.workout.id],
              records: records,
              note: s.note,
              onTap: canOpenWorkouts
                  ? () => context.go('$here/workout/${s.workout.id}')
                  : null,
            ),
          );
        },
      ),
    );
  }
}

/// What the exercise is, in words.
class _About extends ConsumerWidget {
  const _About(this.exercise);
  final Exercise exercise;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final e = exercise;
    final text = CardText.of(context);
    final custom = ref.watch(customEquipmentProvider);
    final others = [
      for (final g in MuscleGroup.values)
        if (e.secondaryMuscles.contains(g)) g.label,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: Space.xs,
      children: [
        Text(
          [
            e.muscleGroup.label,
            exerciseSubtitle(e, custom),
            if (e.perSide)
              e.trackingType.hasReps ? 'Reps per side' : 'Time per side',
            if (e.perDumbbell) 'Weight per ${e.equipment.label.toLowerCase()}',
            if (e.plateEntry == PlateEntry.oneSide) 'Weight per side',
            if (e.plateEntry == PlateEntry.oneEnd) 'Weight on one end',
            if (e.isArchived) 'Archived',
          ].join(' · '),
          style: text.support,
        ),
        if (others.isNotEmpty)
          Text('Also works ${others.join(', ')}', style: text.support),
        if (e.muscleGroup.isLegacy)
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: Space.sm,
            children: [
              Text(
                'Filed under the old ${e.muscleGroup.label} group.',
                style: text.support.copyWith(
                  color: LiftColors.of(context).rest,
                ),
              ),
              TextButton(
                onPressed: () => _edit(context, ref, e),
                child: const Text('Refile'),
              ),
            ],
          ),
        if (e.notes case final notes? when notes.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: Space.sm),
            child: Text(notes, style: text.body),
          ),
      ],
    );
  }
}

/// Edits the exercise. An open workout has its own copy, which follows.
Future<void> _edit(BuildContext context, WidgetRef ref, Exercise e) async {
  final updated = await showExerciseEditor(context, existing: e);
  if (!context.mounted || updated == null) return;
  final live = ref.read(liveWorkoutProvider);
  if (live == null) return;
  final editor = workoutEditorProvider(live.id);
  if (ref.exists(editor) && ref.read(editor).hasValue) {
    await ref.read(editor.notifier).refreshExercise(updated);
  }
}

Future<void> _delete(BuildContext context, WidgetRef ref, Exercise e) async {
  final repo = ref.read(exerciseRepoProvider);
  if (await repo.isUsed(e.id)) {
    if (!context.mounted) return;
    if (e.isArchived) {
      return toast(context, 'It’s in a workout, so it can’t be deleted');
    }
    final ok = await confirm(
      context,
      title: 'Archive instead?',
      message:
          'This exercise is part of your history, so it can’t be deleted. '
          'Archiving hides it from lists.',
      action: 'Archive',
    );
    if (ok) await repo.setArchived(e.id, true);
    if (ok && context.mounted) Navigator.pop(context);
    return;
  }
  if (!context.mounted) return;
  final ok = await confirm(
    context,
    title: 'Delete ${e.name}?',
    message: 'It will also be removed from your templates.',
    action: 'Delete',
    destructive: true,
  );
  if (!ok) return;
  try {
    await repo.delete(e.id);
    if (context.mounted) Navigator.pop(context);
  } on ExerciseInUseException catch (err) {
    if (context.mounted) toast(context, err.toString());
  }
}
