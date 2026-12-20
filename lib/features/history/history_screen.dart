import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/database.dart';
import '../../domain/exercise_search.dart';
import '../../domain/history.dart';
import '../../providers.dart';
import '../../theme/app_icons.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/common.dart';
import '../../widgets/picker.dart';
import '../gym/exercise_picker_sheet.dart';
import '../gym/template_folders.dart';
import '../workout/workout_actions.dart';
import 'month_calendar.dart';
import 'workout_day_sheet.dart';
import 'workout_summary.dart';

/// Finished workouts that include an exercise; follows the history.
final _exerciseWorkoutsProvider = FutureProvider.autoDispose
    .family<Set<int>, int>((ref, exerciseId) {
      ref.watch(historyProvider);
      return ref.read(workoutRepoProvider).workoutIdsWithExercise(exerciseId);
    });

/// Search and view state. It outlives the screen, which is rebuilt when the
/// window crosses the list-detail breakpoint.
class _HistoryView {
  String query = '';
  bool searching = false;
  bool calendar = false;
}

final _historyViewProvider = Provider((ref) => _HistoryView());

class _Filter<T> extends Notifier<T?> {
  @override
  T? build() => null;

  void set(T? value) => state = value;
}

/// The filters are providers, so a pick lands even if the screen that opened
/// the sheet was rebuilt by a resize in the meantime.
final _templateFilterProvider =
    NotifierProvider<_Filter<WorkoutTemplate>, WorkoutTemplate?>(
      _Filter<WorkoutTemplate>.new,
    );
final _exerciseFilterProvider = NotifierProvider<_Filter<Exercise>, Exercise?>(
  _Filter<Exercise>.new,
);

class HistoryScreen extends ConsumerStatefulWidget {
  const HistoryScreen({super.key, this.selectedId});

  /// The workout open in the detail pane beside the list, if any.
  final int? selectedId;

  @override
  ConsumerState<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends ConsumerState<HistoryScreen> {
  late final _view = ref.read(_historyViewProvider);
  late final TextEditingController _query = TextEditingController(
    text: _view.query,
  )..addListener(() => _view.query = _query.text);

  bool get _searching => _view.searching;
  set _searching(bool v) => _view.searching = v;
  bool get _calendar => _view.calendar;
  set _calendar(bool v) => _view.calendar = v;

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  void _clearFilters() {
    setState(_query.clear);
    ref.read(_templateFilterProvider.notifier).set(null);
    ref.read(_exerciseFilterProvider.notifier).set(null);
  }

  Future<void> _pickTemplate() async {
    final filter = ref.read(_templateFilterProvider.notifier);
    final current = ref.read(_templateFilterProvider)?.id;
    final all = ref.read(templatesProvider).value ?? const [];
    final picked = await pickOption(
      context,
      title: 'Template',
      values: all,
      label: (d) => d.template.name,
      subtitle: (d) => d.items.isEmpty ? null : templateSummary(d.items),
      selected: (d) => d.template.id == current,
      empty: 'No templates yet.',
    );
    if (picked != null) filter.set(picked.template);
  }

  Future<void> _pickExercise() async {
    final filter = ref.read(_exerciseFilterProvider.notifier);
    final current = ref.read(_exerciseFilterProvider)?.id;
    final picked = await showAppSheet<Exercise>(
      context,
      (_) => _ExerciseFilterSheet(selectedId: current),
    );
    if (picked != null) filter.set(picked);
  }

  @override
  Widget build(BuildContext context) {
    final all = ref.watch(historyProvider).value;
    final firstDay = ref.watch(
      settingsProvider.select((s) => s.firstDayOfWeek),
    );
    final template = ref.watch(_templateFilterProvider);
    final exercise = ref.watch(_exerciseFilterProvider);
    final exerciseIds = exercise == null
        ? null
        : ref.watch(_exerciseWorkoutsProvider(exercise.id)).value;
    final list = all == null || (exercise != null && exerciseIds == null)
        ? null
        : filterHistory(
            all,
            query: _query.text,
            templateId: template?.id,
            exerciseWorkoutIds: exerciseIds,
          );
    // Renamed since it was picked: the chip follows.
    final templateName = template == null
        ? null
        : ref
                  .watch(templatesProvider)
                  .value
                  ?.where((d) => d.template.id == template.id)
                  .firstOrNull
                  ?.template
                  .name ??
              template.name;
    final exerciseName = exercise == null
        ? null
        : (ref.watch(exerciseProvider(exercise.id)).value ?? exercise).name;

    Widget body;
    if (list == null) {
      body = const SizedBox.shrink();
    } else if (all!.isEmpty) {
      body = EmptyState(
        icon: AppIcons.history,
        title: 'No workouts yet',
        message: 'Finished workouts show up here.',
        action: OutlinedButton(
          onPressed: () => logPastWorkout(context, ref),
          child: const Text('Log past workout'),
        ),
      );
    } else if (_calendar) {
      body = MonthCalendar(
        workouts: list,
        firstDay: firstDay,
        onTapDay: (day) => showWorkoutDaySheet(
          context,
          day: day,
          history: list,
          workoutPath: (id) => '/history/$id',
        ),
      );
    } else if (list.isEmpty) {
      body = EmptyState(
        icon: AppIcons.search,
        title: 'No matching workouts',
        message: 'Try another name or clear the filters.',
        action: TextButton(
          onPressed: _clearFilters,
          child: const Text('Clear filters'),
        ),
      );
    } else {
      final monthFmt = DateFormat('MMMM y');
      final rows = <Object>[];
      String? month;
      for (final w in list) {
        final m = monthFmt.format(w.startedAt);
        if (m != month) {
          rows.add(m);
          month = m;
        }
        rows.add(w);
      }
      body = ListView.builder(
        padding: const EdgeInsets.only(bottom: Space.xxl),
        itemCount: rows.length,
        itemBuilder: (context, i) {
          final r = rows[i];
          if (r is String) return SectionLabel(r);
          final w = r as Workout;
          return Padding(
            key: ValueKey(w.id),
            padding: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.sm),
            child: WorkoutSummaryCard(
              workout: w,
              selected: w.id == widget.selectedId,
              onTap: () => context.go('/history/${w.id}'),
            ),
          );
        },
      );
    }

    final hasHistory = all?.isNotEmpty ?? false;
    return Scaffold(
      appBar: AppBar(
        title: const Text('History'),
        actions: [
          if (hasHistory) ...[
            IconButton(
              tooltip: _searching ? 'Close search' : 'Search',
              onPressed: () => setState(() {
                // The filters have their own chips and stay.
                if (_searching) _query.clear();
                _searching = !_searching;
              }),
              icon: AppIcon(_searching ? AppIcons.close : AppIcons.search),
            ),
            IconButton(
              tooltip: _calendar ? 'Show list' : 'Show calendar',
              onPressed: () => setState(() => _calendar = !_calendar),
              icon: AppIcon(_calendar ? AppIcons.list : AppIcons.calendar),
            ),
          ],
          IconButton(
            tooltip: 'Log past workout',
            onPressed: () => logPastWorkout(context, ref),
            icon: const AppIcon(AppIcons.plus),
          ),
        ],
      ),
      body: Column(
        children: [
          if (_searching && hasHistory)
            SearchField(
              controller: _query,
              hintText: 'Search by name',
              onChanged: (_) => setState(() {}),
            ),
          if (hasHistory)
            Container(
              alignment: Alignment.centerLeft,
              padding: const EdgeInsets.symmetric(horizontal: Space.lg),
              child: Wrap(
                spacing: Space.sm,
                children: [
                  _FilterChip(
                    label: 'Template',
                    value: templateName,
                    onTap: _pickTemplate,
                    onClear: () =>
                        ref.read(_templateFilterProvider.notifier).set(null),
                  ),
                  _FilterChip(
                    label: 'Exercise',
                    value: exerciseName,
                    onTap: _pickExercise,
                    onClear: () =>
                        ref.read(_exerciseFilterProvider.notifier).set(null),
                  ),
                ],
              ),
            ),
          Expanded(child: body),
        ],
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.value,
    required this.onTap,
    required this.onClear,
  });
  final String label;
  final String? value;
  final VoidCallback onTap;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) => value == null
      ? ActionChip(label: Text(label), onPressed: onTap)
      : InputChip(
          label: Text(value!, maxLines: 1, overflow: TextOverflow.ellipsis),
          selected: true,
          onPressed: onTap,
          onDeleted: onClear,
          deleteButtonTooltipMessage: 'Clear $label',
        );
}

/// Picks the exercise to filter by, archived ones included. A tap chooses it
/// and closes the sheet. Ranked and searched like the exercise picker.
class _ExerciseFilterSheet extends ConsumerStatefulWidget {
  const _ExerciseFilterSheet({required this.selectedId});
  final int? selectedId;

  @override
  ConsumerState<_ExerciseFilterSheet> createState() =>
      _ExerciseFilterSheetState();
}

class _ExerciseFilterSheetState extends ConsumerState<_ExerciseFilterSheet> {
  final _query = TextEditingController();
  final _scroll = ScrollController();

  @override
  void dispose() {
    _query.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final active = ref.watch(exercisesProvider).value;
    final archived = ref.watch(archivedExercisesProvider).value;
    final usage = ref.watch(exerciseUsageProvider).value;
    final custom = ref.watch(customEquipmentProvider);
    final q = _query.text.trim();
    // Showing the list before its order is known would make it jump.
    final all = active == null || archived == null || usage == null
        ? null
        : [...active, ...archived];
    final rows = all == null
        ? const <Object>[]
        : rankedRows(
            rankExercises(all, query: q, usage: usage ?? {}, custom: custom),
          );
    return SearchPickerSheet(
      title: 'Exercise',
      controller: _scroll,
      search: SearchField(
        controller: _query,
        // The list is right there; the keyboard would cover it.
        autofocus: false,
        hintText: 'Search exercises',
        onChanged: (_) {
          setState(() {});
          if (_scroll.hasClients) _scroll.jumpTo(0);
        },
      ),
      slivers: [
        if (all != null && all.isEmpty)
          const SliverToBoxAdapter(
            child: PickerNote('Nothing to choose from yet.'),
          )
        else if (all != null && rows.isEmpty)
          SliverToBoxAdapter(child: PickerNote('No exercises match “$q”')),
        SliverList.builder(
          itemCount: rows.length,
          itemBuilder: (context, i) => switch (rows[i]) {
            final Exercise e => PickerTile(
              key: ValueKey(e.id),
              title: e.name,
              subtitle: [
                exerciseDetail(e, custom),
                if (e.isArchived) 'Archived',
              ].join(' · '),
              selected: e.id == widget.selectedId,
              onTap: () => Navigator.pop(context, e),
            ),
            final label => SectionLabel(label as String),
          },
        ),
      ],
    );
  }
}

class WorkoutSummaryCard extends StatelessWidget {
  const WorkoutSummaryCard({
    super.key,
    required this.workout,
    this.selected = false,
    this.onTap,
  });

  final Workout workout;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final text = CardText.of(context);
    final muted = LiftColors.of(context).muted;
    final w = workout;
    return FlatCard(
      onTap: onTap,
      color: selected ? Theme.of(context).colorScheme.primaryContainer : null,
      child: Row(
        children: [
          SizedBox(
            width: 44,
            // Shrinks rather than break a word or number at large text sizes.
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Column(
                children: [
                  Text(
                    DateFormat('EEE').format(w.startedAt).toUpperCase(),
                    style: text.label,
                  ),
                  Text('${w.startedAt.day}', style: text.stat),
                ],
              ),
            ),
          ),
          const SizedBox(width: Space.md),
          Expanded(child: WorkoutSummary(workout: w)),
          AppIcon(AppIcons.chevronRight, color: muted),
        ],
      ),
    );
  }
}
