import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/finish.dart';
import '../../domain/supersets.dart';
import '../../domain/units.dart';
import '../../providers.dart';
import '../../router.dart';
import '../../theme/app_icons.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/common.dart';
import '../../widgets/periodic_builder.dart';
import '../gym/exercise_picker_sheet.dart';
import '../history/workout_times_field.dart';
import 'bodyweight_field.dart';
import 'exercise_card.dart';
import 'finish_dialogs.dart';
import 'finish_summary_sheet.dart';
import 'note_line.dart';
import 'rest_bar.dart';
import 'workout_controller.dart';



/// `/workout`: resolves the live workout once and keeps its id.
class LiveWorkoutRoute extends ConsumerStatefulWidget {
  const LiveWorkoutRoute({super.key});

  @override
  ConsumerState<LiveWorkoutRoute> createState() => _LiveWorkoutRouteState();
}

class _LiveWorkoutRouteState extends ConsumerState<LiveWorkoutRoute> {
  int? _id;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => unawaited(_askIfForgotten()),
    );
  }

  /// Once per app session, asks about a workout that has run for hours.
  Future<void> _askIfForgotten() async {
    final id = _id;
    final live = ref.read(liveWorkoutProvider);
    final asked = ref.read(forgottenAskedProvider);
    if (!mounted || id == null || live?.id != id || asked.contains(id)) return;
    if (!looksForgotten(live!.startedAt, DateTime.now())) return;
    asked.add(id);
    final draft = await ref.read(workoutEditorProvider(id).future);
    final lastSet = draft.lastSetAt;
    if (!mounted || (draft.completedSets > 0 && lastSet == null)) return;
    final choice = await askForgotten(
      context,
      running: DateTime.now().difference(live.startedAt),
      lastSetAt: lastSet,
    );
    if (!mounted) return;
    switch (choice) {
      case ForgottenChoice.endAtLastSet:
        await _finishAndSummarize(context, ref, id, endedAt: lastSet);
      case ForgottenChoice.discard:
        await ref.read(workoutEditorProvider(id).notifier).discard();
        if (mounted) context.go('/');
      case ForgottenChoice.keepGoing || null:
    }
  }

  @override
  Widget build(BuildContext context) {
    _id ??= ref.watch(liveWorkoutProvider)?.id;
    final id = _id;
    if (id == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const EmptyState(
          icon: AppIcons.dumbbell,
          title: 'No workout running',
          message: 'Start one from Home.',
        ),
      );
    }
    return WorkoutScreen(workoutId: id);
  }
}

class WorkoutScreen extends ConsumerWidget {
  const WorkoutScreen({super.key, required this.workoutId});
  final int workoutId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = workoutEditorProvider(workoutId);
    final async = ref.watch(provider);
    final draft = async.value;

    if (draft == null) {
      return Scaffold(
        appBar: AppBar(),
        body: async.hasError
            ? const EmptyState(
                icon: AppIcons.warning,
                title: 'Workout not found',
              )
            : const SizedBox.shrink(),
      );
    }

    final ids = [for (final e in draft.exercises) e.id];
    final spans = supersetSpans([
      for (final e in draft.exercises) e.supersetGroup,
    ]);
    final live = draft.isLive;
    final note = draft.workout.note;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: _Title(workoutId: workoutId),
        actions: [
          if (live) _RestButton(workoutId: workoutId),
          FilledButton(
            onPressed: () => _finish(context, ref),
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, kCompactTap),
              padding: const EdgeInsets.symmetric(horizontal: Space.lg),
            ),
            child: Text(live ? 'Finish' : 'Save'),
          ),
          PopupMenuButton<String>(
            icon: const AppIcon(AppIcons.more),
            onSelected: (v) async {
              if (v == 'rename') await _rename(context, ref, draft);
              if (v == 'note' && context.mounted) {
                await _editNote(context, ref, draft);
              }
              if (v == 'discard' && context.mounted) {
                await _discard(context, ref, live);
              }
            },
            itemBuilder: (_) => [
              const PopupMenuItem(value: 'rename', child: Text('Rename')),
              PopupMenuItem(
                value: 'note',
                child: Text(note == null ? 'Add note' : 'Edit note'),
              ),
              PopupMenuItem(
                value: 'discard',
                child: Text(
                  live ? 'Discard workout' : 'Delete workout',
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            ],
          ),
        ],
      ),
      bottomNavigationBar: live ? const RestBar() : null,
      body: ReorderableListView.builder(
        padding: const EdgeInsets.fromLTRB(Space.md, Space.sm, Space.md, 120),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        buildDefaultDragHandles: false,
        header: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (note != null)
              Padding(
                padding: const EdgeInsets.only(bottom: Space.sm),
                child: NoteLine(
                  note,
                  semanticsHint: 'Edit workout note',
                  onTap: () => _editNote(context, ref, draft),
                ),
              ),
            if (!live) ...[
              WorkoutTimesField(workoutId: workoutId),
              BodyweightField(workoutId: workoutId),
            ],
          ],
        ),
        footer: Padding(
          padding: const EdgeInsets.only(top: Space.sm),
          child: ids.isEmpty
              ? EmptyState(
                  icon: AppIcons.addExercise,
                  title: 'Add your first exercise',
                  action: FilledButton.icon(
                    onPressed: () => _addExercises(context, ref, draft),
                    icon: const AppIcon(AppIcons.plus),
                    label: const Text('Add exercise'),
                  ),
                )
              : OutlinedButton.icon(
                  onPressed: () => _addExercises(context, ref, draft),
                  icon: const AppIcon(AppIcons.plus),
                  label: const Text('Add exercise'),
                ),
        ),
        itemCount: ids.length,
        onReorderItem: (from, to) =>
            ref.read(provider.notifier).reorder(from, to),
        itemBuilder: (context, i) {
          final span = spans[i];
          final linked = span != null && span.index < span.count - 1;
          return Padding(
            key: ValueKey(ids[i]),
            padding: EdgeInsets.only(bottom: linked ? 0 : Space.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ExerciseCard(
                  workoutId: workoutId,
                  exerciseId: ids[i],
                  index: i,
                  superset: span,
                  canLink: i < ids.length - 1 && !linked,
                ),
                if (linked) const SupersetLink(),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _addExercises(
    BuildContext context,
    WidgetRef ref,
    WorkoutDraft draft,
  ) async {
    final picked = await showExercisePicker(
      context,
      exclude: {for (final e in draft.exercises) e.exercise.id},
    );
    if (picked == null || picked.isEmpty) return;
    await ref
        .read(workoutEditorProvider(workoutId).notifier)
        .addExercises(picked);
  }

  Future<void> _rename(
    BuildContext context,
    WidgetRef ref,
    WorkoutDraft draft,
  ) async {
    final name = await promptText(
      context,
      title: 'Rename workout',
      initial: draft.workout.name,
      action: 'Save',
    );
    if (name == null || name.isEmpty) return;
    await ref.read(workoutEditorProvider(workoutId).notifier).rename(name);
  }

  Future<void> _editNote(
    BuildContext context,
    WidgetRef ref,
    WorkoutDraft draft,
  ) async {
    final note = await askNote(
      context,
      title: 'Workout note',
      hint: 'How it went, how you felt…',
      initial: draft.workout.note ?? '',
    );
    if (note == null) return;
    await ref
        .read(workoutEditorProvider(workoutId).notifier)
        .setWorkoutNote(note);
  }

  Future<void> _discard(BuildContext context, WidgetRef ref, bool live) async {
    final ok = await confirm(
      context,
      title: live ? 'Discard workout?' : 'Delete workout?',
      message: 'This can’t be undone.',
      action: live ? 'Discard' : 'Delete',
      destructive: true,
    );
    if (!ok) return;
    await ref.read(workoutEditorProvider(workoutId).notifier).discard();
    if (!context.mounted) return;
    // A past workout's detail page pops itself when this returns true.
    if (live) {
      context.go('/');
    } else {
      context.pop(true);
    }
  }

  Future<void> _finish(BuildContext context, WidgetRef ref) async {
    final editor = ref.read(workoutEditorProvider(workoutId).notifier);
    final draft = ref.read(workoutEditorProvider(workoutId)).requireValue;
    final completed = draft.completedSets;

    if (!draft.isLive) {
      if (completed == 0) {
        await _discard(context, ref, false);
        return;
      }
      await editor.finish();
      if (context.mounted) context.pop();
      return;
    }

    if (completed == 0 && draft.markableSets == 0) {
      final ok = await confirm(
        context,
        title: 'Nothing logged yet',
        message: 'Complete a set with ✓ to log it. Discard this workout?',
        action: 'Discard',
        destructive: true,
      );
      if (!ok) return;
      await editor.discard();
      if (context.mounted) context.go('/');
      return;
    }

    if (!await showFinishDialog(context, workoutId) || !context.mounted) return;
    final latest = ref.read(workoutEditorProvider(workoutId)).requireValue;
    final now = DateTime.now();
    final started = latest.workout.startedAt;
    final lastSet = staleEnd(latest.lastSetAt, startedAt: started, now: now);
    DateTime? endedAt;
    if (lastSet != null) {
      final choice = await askEndTime(
        context,
        startedAt: started,
        lastSetAt: lastSet,
        now: now,
      );
      if (choice == null || !context.mounted) return;
      if (choice == EndChoice.lastSet) endedAt = lastSet;
    }
    await _finishAndSummarize(context, ref, workoutId, endedAt: endedAt);
  }
}

/// Finishes the live workout, goes home and shows its summary.
Future<void> _finishAndSummarize(
  BuildContext context,
  WidgetRef ref,
  int workoutId, {
  DateTime? endedAt,
}) async {
  final saved = await ref
      .read(workoutEditorProvider(workoutId).notifier)
      .finish(endedAt: endedAt);
  if (!context.mounted) return;
  context.go('/');
  if (!saved) return;
  WidgetsBinding.instance.addPostFrameCallback((_) {
    final root = rootNavigatorKey.currentContext;
    if (root == null) return;
    showAppSheet<void>(root, (_) => FinishSummarySheet(workoutId: workoutId));
  });
}

class _RestButton extends ConsumerWidget {
  const _RestButton({required this.workoutId});
  final int workoutId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final running = ref.watch(restTimerProvider.select((r) => r != null));
    return IconButton(
      tooltip: running ? 'Restart rest timer' : 'Start rest timer',
      icon: AppIcon(
        AppIcons.timer,
        color: running ? LiftColors.of(context).rest : null,
      ),
      onPressed: () =>
          ref.read(workoutEditorProvider(workoutId).notifier).startRest(),
    );
  }
}

class _Title extends ConsumerWidget {
  const _Title({required this.workoutId});
  final int workoutId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final w = ref.watch(
      workoutEditorProvider(workoutId).select((a) => a.value?.workout),
    );
    final (done, total) = ref.watch(
      workoutEditorProvider(
        workoutId,
      ).select((a) => (a.value?.completedSets ?? 0, a.value?.totalSets ?? 0)),
    );
    if (w == null) return const SizedBox.shrink();
    final t = Theme.of(context).textTheme;
    final muted = LiftColors.of(context).muted;
    final progress = total == 0 ? null : '$done / $total sets';
    Text sub(String state) => Text(
      [?progress, state].join(' · '),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: t.bodySmall?.copyWith(color: muted),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(w.name, maxLines: 1, overflow: TextOverflow.ellipsis),
        if (w.endedAt == null)
          PeriodicBuilder(
            period: const Duration(minutes: 1),
            anchor: w.startedAt,
            builder: (_) =>
                sub(fmtDuration(DateTime.now().difference(w.startedAt))),
          )
        else
          sub('Editing'),
      ],
    );
  }
}
