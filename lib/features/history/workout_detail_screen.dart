import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/database.dart';
import '../../data/workout_repository.dart';
import '../../domain/dates.dart';
import '../../domain/stats.dart';
import '../../domain/supersets.dart';
import '../../domain/units.dart';
import '../../providers.dart';
import '../../theme/app_icons.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/adaptive.dart';
import '../../widgets/common.dart';
import '../../widgets/exercise_entry_card.dart';
import '../workout/workout_actions.dart';
import 'session_card.dart';

class WorkoutDetailScreen extends ConsumerWidget {
  const WorkoutDetailScreen({
    super.key,
    required this.workoutId,
    this.besideList = false,
  });
  final int workoutId;

  /// Whether the list it was opened from is beside it on a wide window.
  final bool besideList;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(workoutDetailProvider(workoutId));
    final back = !(besideList && WindowSize.of(context).twoPane);
    return KeepWhileLeaving(
      key: ValueKey(workoutId),
      value: async.value,
      builder: (_, loaded) => loaded == null
          ? Scaffold(
              appBar: PageBar('', back: back),
              body: async.hasValue
                  ? const EmptyState(
                      icon: AppIcons.history,
                      title: 'Workout not found',
                    )
                  : PendingView([workoutDetailProvider(workoutId)]),
            )
          : _WorkoutPage(loaded, back: back),
    );
  }
}

class _WorkoutPage extends ConsumerWidget {
  const _WorkoutPage(this.loaded, {required this.back});
  final LoadedWorkout loaded;
  final bool back;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final w = loaded.workout;
    final insights = ref.watch(workoutInsightsProvider(w.id)).value;
    final unit = ref.watch(settingsProvider.select((s) => s.weightUnit));
    final effort = ref.watch(settingsProvider.select((s) => s.effortMode));
    // Shown under History and Progress; links stay in whichever tab it's in.
    final here = GoRouterState.of(context).matchedLocation;
    final spans = supersetSpans([
      for (final ex in loaded.exercises) ex.row.supersetGroup,
    ]);
    bool linked(int i) {
      final span = spans[i];
      return span != null && span.index < span.count - 1;
    }

    SessionTrend? trend(int exerciseId) =>
        switch (insights?.lifts[exerciseId]) {
          final l? => (metric: l.metric, value: l.value, delta: l.delta),
          null => null,
        };

    final text = CardText.of(context);
    final end = w.endedAt ?? w.startedAt;
    final records = insights?.prs.values.fold(0, (n, k) => n + k.length) ?? 0;

    return Scaffold(
      appBar: PageBar(
        w.name,
        back: back,
        actions: [
          IconButton(
            tooltip: 'Edit workout',
            onPressed: () async {
              final deleted = await context.push<bool>('$here/edit');
              if ((deleted ?? false) && context.mounted) Navigator.pop(context);
            },
            icon: const AppIcon(AppIcons.edit),
          ),
          OverflowMenu(
            tooltip: 'Workout options',
            actions: [
              MenuAction(
                'Do again',
                () => startWorkout(context, ref, repeat: w),
              ),
              MenuAction('Save as template', () async {
                final items = await ref
                    .read(templateRepoProvider)
                    .itemsFromWorkout(w.id);
                if (!context.mounted) return;
                await context.push('/gym/template/new', extra: items);
              }),
              MenuAction(
                'Delete workout',
                () => _delete(context, ref, w),
                danger: true,
              ),
            ],
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.xxl),
        children: [
          Wrap(
            spacing: Space.sm,
            runSpacing: Space.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                metaLine([
                  fmtDay(w.startedAt),
                  '${fmtTime(context, w.startedAt)}–${fmtTime(context, end)}',
                  if (w.bodyweightKg case final kg?)
                    'BW ${fmtWeight(kg, unit)} ${unit.label}',
                ]),
                style: text.support,
              ),
              if (records > 0) RecordsTag(records),
            ],
          ),
          if (w.note case final note?)
            Padding(
              padding: const EdgeInsets.only(top: Space.sm),
              child: Text(note, style: text.body),
            ),
          const SizedBox(height: Space.lg),
          StatTiles([
            (fmtDuration(workoutDuration(w)), 'Duration'),
            ('${w.totalSets}', plural(w.totalSets, 'Set')),
            if (w.totalVolumeKg > 0)
              (fmtVolume(w.totalVolumeKg, unit), 'Volume'),
          ]),
          const SizedBox(height: Space.lg),
          SessionCard(workout: loaded),
          const SizedBox(height: Space.sm),
          for (final (i, ex) in loaded.exercises.indexed) ...[
            Padding(
              // Cards of a superset are joined instead of spaced.
              padding: EdgeInsets.only(bottom: linked(i) ? 0 : Space.sm),
              child: ExerciseEntryCard(
                title: ex.exercise.name,
                exercise: ex.exercise,
                sets: ex.sets,
                unit: unit,
                effort: effort,
                trend: trend(ex.exercise.id),
                records: insights?.records ?? const {},
                tag: switch (spans[i]) {
                  final span? => SupersetTag(span),
                  null => null,
                },
                note: ex.row.note,
                onTap: () => context.go('$here/exercise/${ex.exercise.id}'),
              ),
            ),
            if (linked(i)) const SupersetLink(),
          ],
        ],
      ),
    );
  }
}

Future<void> _delete(BuildContext context, WidgetRef ref, Workout w) async {
  final ok = await confirm(
    context,
    title: 'Delete workout?',
    message: 'This can’t be undone.',
    action: 'Delete',
    destructive: true,
  );
  if (!ok) return;
  await ref.read(workoutRepoProvider).deleteWorkout(w.id);
  if (context.mounted) Navigator.pop(context);
}
