import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/database.dart';
import '../../data/template_repository.dart';
import '../../domain/dates.dart';
import '../../domain/history.dart';
import '../../domain/template_sections.dart';
import '../../providers.dart';
import '../../theme/app_icons.dart';
import '../../theme/tokens.dart';
import '../../widgets/adaptive.dart';
import '../../widgets/common.dart';
import '../../widgets/picker.dart';
import '../workout/workout_actions.dart';
import 'exercise_filter_sheet.dart';
import 'month_calendar.dart';
import 'workout_day_sheet.dart';
import 'workout_summary_card.dart';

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

final _historyViewProvider = Provider((ref) {
  ref.watch(dataResetProvider);
  return _HistoryView();
});

class _Filter<T> extends Notifier<T?> {
  @override
  T? build() {
    ref.watch(dataResetProvider);
    return null;
  }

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
  _HistoryView get _view => ref.read(_historyViewProvider);
  late final TextEditingController _query = TextEditingController(
    text: _view.query,
  )..addListener(() => _view.query = _query.text);

  /// Whether results are hidden behind the header.
  bool _scrolled = false;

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

  void _toggleSearch() => setState(() {
    // The filters have their own chips and stay.
    if (_searching) _query.clear();
    _searching = !_searching;
  });

  Future<void> _pickTemplate(List<TemplateDetail> all) async {
    final filter = ref.read(_templateFilterProvider.notifier);
    final current = ref.read(_templateFilterProvider)?.id;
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
      (_) => ExerciseFilterSheet(selectedId: current),
    );
    if (picked != null) filter.set(picked);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(dataResetProvider, (_, _) => setState(_query.clear));
    final all = ref.watch(historyProvider).value;
    final templates = ref.watch(templatesProvider).value;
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
        : templates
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
      body = PendingView([
        historyProvider,
        if (exercise != null) _exerciseWorkoutsProvider(exercise.id),
      ]);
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
    } else {
      final rows = <Object>[];
      String? month;
      for (final w in list) {
        final m = fmtMonth(w.startedAt);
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
    final headColor = appBarColor(context, scrolled: _scrolled);
    final calendar = _calendar;
    return SearchBack(
      isOpen: _searching && hasHistory,
      onClose: _toggleSearch,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('History'),
          // The search and the filters below it change their color with it.
          notificationPredicate: (_) => false,
          backgroundColor: headColor,
          actions: [
            if (hasHistory) ...[
              SearchToggle(isOpen: _searching, onPressed: _toggleSearch),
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
        body: CustomMultiChildLayout(
          delegate: _HeadedLayout(),
          children: [
            LayoutId(
              id: _Part.head,
              child: Material(
                color: headColor,
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Reveal(
                        child: _searching && hasHistory
                            ? SearchField(
                                controller: _query,
                                hintText: 'Search by name',
                                onChanged: (_) => setState(() {}),
                                onClose: _toggleSearch,
                              )
                            : null,
                      ),
                      if (hasHistory)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(
                            Space.lg,
                            0,
                            Space.lg,
                            Space.sm,
                          ),
                          child: ChipWrap(
                            children: [
                              _FilterChip(
                                label: 'Template',
                                value: templateName,
                                onTap: templates == null
                                    ? null
                                    : () => _pickTemplate(templates),
                                onClear: () => ref
                                    .read(_templateFilterProvider.notifier)
                                    .set(null),
                              ),
                              _FilterChip(
                                label: 'Exercise',
                                value: exerciseName,
                                onTap: _pickExercise,
                                onClear: () => ref
                                    .read(_exerciseFilterProvider.notifier)
                                    .set(null),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            LayoutId(
              id: _Part.results,
              child: ScrollEdge(
                // Wide windows keep the header in the color of the page.
                top: WindowSize.of(context) != WindowSize.compact,
                bottom: false,
                child: AnimatedSwitcher(
                  duration: Motion.of(context, Motion.medium),
                  switchInCurve: Motion.curve,
                  switchOutCurve: Motion.curve.flipped,
                  child: ScrolledListener(
                    key: ValueKey(calendar),
                    onChanged: (scrolled) {
                      // The view that fades out has no say.
                      if (calendar != _calendar || scrolled == _scrolled) {
                        return;
                      }
                      setState(() => _scrolled = scrolled);
                    },
                    child: body,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

enum _Part { head, results }

/// The search and filters above the results. They scroll by themselves rather
/// than take more than half of a short window.
class _HeadedLayout extends MultiChildLayoutDelegate {
  @override
  void performLayout(Size size) {
    final head = layoutChild(
      _Part.head,
      BoxConstraints.tightFor(width: size.width)
          .copyWith(maxHeight: size.height / 2),
    );
    positionChild(_Part.head, Offset.zero);
    layoutChild(
      _Part.results,
      BoxConstraints.tight(Size(size.width, size.height - head.height)),
    );
    positionChild(_Part.results, Offset(0, head.height));
  }

  @override
  bool shouldRelayout(_HeadedLayout old) => false;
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
  final VoidCallback? onTap;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) => value == null
      ? ActionChip(label: Text(label), onPressed: onTap)
      : InputChip(
          label: Text(value!, maxLines: 1, overflow: TextOverflow.ellipsis),
          selected: true,
          onPressed: onTap,
          onDeleted: onClear,
          deleteIcon: const AppIcon(AppIcons.close, size: IconSizes.xs),
          deleteButtonTooltipMessage: 'Clear $label',
        );
}
