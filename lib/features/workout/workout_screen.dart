import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/enums.dart';
import '../../data/template_repository.dart';
import '../../domain/finish.dart';
import '../../domain/supersets.dart';
import '../../domain/template_sections.dart';
import '../../domain/units.dart';
import '../../providers.dart';
import '../../router.dart';
import '../../theme/app_icons.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/common.dart';
import '../../widgets/periodic_builder.dart';
import '../../widgets/picker.dart';
import '../gym/exercise_picker_sheet.dart';
import 'bodyweight_field.dart';
import 'exercise_card.dart';
import 'finish_dialogs.dart';
import 'finish_summary_sheet.dart';
import 'note_line.dart';
import 'rest_bar.dart';
import 'workout_actions.dart';
import 'workout_controller.dart';
import 'workout_times_field.dart';

/// `/workout`: resolves the live workout once and keeps its id.
class LiveWorkoutRoute extends ConsumerStatefulWidget {
  const LiveWorkoutRoute({super.key});

  @override
  ConsumerState<LiveWorkoutRoute> createState() => _LiveWorkoutRouteState();
}

class _LiveWorkoutRouteState extends ConsumerState<LiveWorkoutRoute> {
  int? _id;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onShow: () => unawaited(_askIfForgotten()),
    );
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => unawaited(_askIfForgotten()),
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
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
    if (!mounted || (draft.loggedSets > 0 && lastSet == null)) return;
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
    ref.listen(restTimerProvider, (before, rest) {
      if (before == null && rest != null) unawaited(askForNotifications(ref));
    });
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
        body: async.error is StateError
            ? const EmptyState(
                icon: AppIcons.warning,
                title: 'Workout not found',
              )
            : PendingView([provider]),
      );
    }

    final ids = [for (final e in draft.exercises) e.id];
    final spans = supersetSpans([
      for (final e in draft.exercises) e.supersetGroup,
    ]);
    final live = draft.isLive;
    final templates = live || draft.exercises.isNotEmpty
        ? const <TemplateDetail>[]
        : ref.watch(templatesProvider).value ?? const [];
    final note = draft.workout.note;

    final screen = Scaffold(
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
            child: Text(live ? 'Finish' : 'Done'),
          ),
          OverflowMenu(
            tooltip: 'Workout options',
            actions: [
              MenuAction('Rename', () => _rename(context, ref, draft)),
              MenuAction(
                note == null ? 'Add note' : 'Edit note',
                () => _editNote(context, ref, draft),
              ),
              MenuAction(
                live ? 'Discard workout' : 'Delete workout',
                () => _discard(context, ref, live),
                danger: true,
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
              if (draft.exercises.any((e) => e.type == TrackingType.bodyweight))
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
                  action: Column(
                    spacing: Space.sm,
                    children: [
                      FilledButton.icon(
                        onPressed: () => _addExercises(context, ref, draft),
                        icon: const AppIcon(AppIcons.plus),
                        label: const Text('Add exercise'),
                      ),
                      if (!live && templates.isNotEmpty)
                        TextButton(
                          onPressed: () =>
                              _useTemplate(context, ref, templates),
                          child: const Text('Use a template'),
                        ),
                    ],
                  ),
                )
              : OutlinedButton.icon(
                  onPressed: () => _addExercises(context, ref, draft),
                  icon: const AppIcon(AppIcons.plus),
                  label: const Text('Add exercise'),
                ),
        ),
        itemCount: ids.length,
        proxyDecorator: (child, _, animation) => dragProxy(child, animation),
        onReorderStart: dragStarted,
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
    // A live workout goes on when it is left, except for an empty one, which
    // was most likely started by mistake. Edits of a past workout are kept as
    // they are made, so going back means Done: the totals have to follow, and
    // an unchecked set asks first.
    return PopScope(
      canPop: live && draft.exercises.isNotEmpty,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        unawaited(live ? _leaveEmpty(context, ref) : _save(context, ref));
      },
      child: screen,
    );
  }

  Future<void> _leaveEmpty(BuildContext context, WidgetRef ref) async {
    final editor = ref.read(workoutEditorProvider(workoutId).notifier);
    if (editor.isBlank) await editor.discard();
    if (context.mounted) context.go('/');
  }

  Future<void> _useTemplate(
    BuildContext context,
    WidgetRef ref,
    List<TemplateDetail> templates,
  ) async {
    final picked = await pickOption(
      context,
      title: 'Use a template',
      values: templates,
      label: (d) => d.template.name,
      subtitle: (d) => d.items.isEmpty ? null : templateSummary(d.items),
    );
    if (picked == null) return;
    await ref
        .read(workoutEditorProvider(workoutId).notifier)
        .useTemplate(picked);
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

  /// Asks and drops the workout. [unlogged]: it was to be finished, but there
  /// is no set to log.
  Future<void> _discard(
    BuildContext context,
    WidgetRef ref,
    bool live, {
    bool unlogged = false,
  }) async {
    final editor = ref.read(workoutEditorProvider(workoutId).notifier);
    final action = live ? 'Discard' : 'Delete';
    final ok =
        editor.isBlank ||
        await confirm(
          context,
          title: unlogged ? 'Nothing logged yet' : '$action workout?',
          message: unlogged
              ? 'Tick a set to log it. $action this workout?'
              : 'This can’t be undone.',
          action: action,
          destructive: true,
        );
    if (!ok || !context.mounted) return;
    _hideUndo(context);
    await editor.discard();
    if (!context.mounted) return;
    // A past workout's detail page pops itself when this returns true.
    if (live) {
      context.go('/');
    } else {
      context.pop(true);
    }
  }

  /// Saves a past workout and leaves. An empty new one is dropped.
  Future<void> _save(BuildContext context, WidgetRef ref) async {
    final editor = ref.read(workoutEditorProvider(workoutId).notifier)
      ..reopenErased();
    final draft = ref.read(workoutEditorProvider(workoutId)).requireValue;
    if (draft.completedSets == 0 && draft.markableSets == 0) {
      final unlogged = draft.exercises.isNotEmpty;
      return _discard(context, ref, false, unlogged: unlogged);
    }
    if (draft.openSets > 0) {
      final choice = await showFinishDialog(context, draft);
      if (choice == null || !context.mounted) return;
      if (choice == UncheckedChoice.discard) {
        _hideUndo(context);
        await editor.discard();
        if (context.mounted) context.pop(true);
        return;
      }
      if (choice == UncheckedChoice.log) editor.markAllDone();
    }
    _hideUndo(context);
    await editor.finish();
    if (context.mounted) context.pop();
  }

  Future<void> _finish(BuildContext context, WidgetRef ref) async {
    final editor = ref.read(workoutEditorProvider(workoutId).notifier)
      ..reopenErased();
    final draft = ref.read(workoutEditorProvider(workoutId)).requireValue;
    if (!draft.isLive) return _save(context, ref);

    if (draft.completedSets == 0 && draft.markableSets == 0) {
      final unlogged = draft.exercises.isNotEmpty;
      return _discard(context, ref, true, unlogged: unlogged);
    }

    // With every planned set done there is nothing to ask.
    final planDone = draft.workout.templateId != null && draft.openSets == 0;
    final unchecked = planDone
        ? UncheckedChoice.drop
        : await showFinishDialog(context, draft);
    if (unchecked == null || !context.mounted) return;
    if (unchecked == UncheckedChoice.discard) {
      _hideUndo(context);
      await editor.discard();
      if (context.mounted) context.go('/');
      return;
    }
    final now = DateTime.now();
    final started = draft.workout.startedAt;
    final lastSet = staleEnd(draft.lastSetAt, startedAt: started, now: now);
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
    if (unchecked == UncheckedChoice.log) editor.markAllDone();
    await _finishAndSummarize(context, ref, workoutId, endedAt: endedAt);
  }
}

/// For the end of a workout: there is nothing left that Undo could bring back.
void _hideUndo(BuildContext context) =>
    ScaffoldMessenger.of(context).hideCurrentSnackBar();

/// Finishes the live workout, goes home and shows its summary.
Future<void> _finishAndSummarize(
  BuildContext context,
  WidgetRef ref,
  int workoutId, {
  DateTime? endedAt,
}) async {
  _hideUndo(context);
  final saved = await ref
      .read(workoutEditorProvider(workoutId).notifier)
      .finish(endedAt: endedAt);
  if (!context.mounted) return;
  context.go('/');
  final root = rootNavigatorKey.currentContext;
  if (!saved || root == null) return;
  // Loaded first, so the sheet opens once and at its full height.
  final container = ProviderScope.containerOf(root, listen: false);
  final insights = container.listen(
    workoutInsightsProvider(workoutId).future,
    (_, _) {},
  );
  final update = container.listen(
    templateUpdateProvider(workoutId).future,
    (_, _) {},
  );
  try {
    await Future.wait([insights.read(), update.read()])
        .timeout(const Duration(seconds: 1));
  } on Exception {
    // The sheet fills in what is missing.
  }
  if (root.mounted) {
    await showAppSheet<void>(
      root,
      (_) => FinishSummarySheet(workoutId: workoutId),
    );
  }
  insights.close();
  update.close();
}

class _RestButton extends ConsumerWidget {
  const _RestButton({required this.workoutId});
  final int workoutId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rest = ref.watch(restTimerProvider);
    if (rest == null) {
      return IconButton(
        tooltip: 'Start rest timer',
        icon: const AppIcon(AppIcons.timer),
        onPressed: () =>
            ref.read(workoutEditorProvider(workoutId).notifier).startRest(),
      );
    }
    // The rest bar has the timer now. While the keyboard covers it, the time
    // left shows here; a tap closes the keyboard.
    if (MediaQuery.viewInsetsOf(context).bottom == 0) {
      return const SizedBox.shrink();
    }
    return Tooltip(
      message: 'Show rest timer',
      child: TextButton.icon(
        icon: const AppIcon(AppIcons.timer, size: IconSizes.sm),
        onPressed: () => FocusManager.instance.primaryFocus?.unfocus(),
        style: TextButton.styleFrom(
          foregroundColor: LiftColors.of(context).rest,
          textStyle: Theme.of(context).textTheme.titleMedium
              ?.copyWith(fontFeatures: Fonts.tabular),
        ),
        label: PeriodicBuilder(
          period: const Duration(seconds: 1),
          anchor: rest.endsAt,
          builder: (_) => Text(
            fmtClock(rest.remainingSeconds()),
            semanticsLabel: 'Rest, ${rest.remainingSeconds()} seconds left',
          ),
        ),
      ),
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
    // Shrinks at large text sizes: the time at its end matters most.
    Widget sub(String state) => FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Text(
        [?progress, state].join(' · '),
        maxLines: 1,
        style: t.bodySmall?.copyWith(color: muted),
      ),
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
