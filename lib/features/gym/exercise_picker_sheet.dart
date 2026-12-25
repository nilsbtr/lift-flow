import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/database.dart';
import '../../domain/equipment.dart';
import '../../domain/exercise_catalog.dart';
import '../../domain/exercise_search.dart';
import '../../providers.dart';
import '../../theme/tokens.dart';
import '../../widgets/common.dart';
import '../../widgets/picker.dart';
import 'exercise_editor_sheet.dart';

/// Multi-select exercise picker. Returns the chosen exercises in tap order,
/// or null when dismissed. It also offers the exercises of `exerciseCatalog`,
/// which are stored once they are chosen.
Future<List<Exercise>?> showExercisePicker(
  BuildContext context, {
  Set<int> exclude = const {},
  String title = 'Add exercises',
}) => showAppSheet<List<Exercise>>(
  context,
  (_) => ExercisePickerSheet(exclude: exclude, title: title),
);

/// Picks one exercise: a tap chooses it and closes the sheet.
Future<Exercise?> pickExercise(
  BuildContext context, {
  Set<int> exclude = const {},
  String title = 'Choose exercise',
}) async => (await showAppSheet<List<Exercise>>(
  context,
  (_) => ExercisePickerSheet(exclude: exclude, title: title, single: true),
))?.firstOrNull;

class ExercisePickerSheet extends ConsumerStatefulWidget {
  const ExercisePickerSheet({
    super.key,
    this.exclude = const {},
    this.title = 'Add exercises',
    this.single = false,
  });

  /// Already in the workout or template: shown for a search, but not offered.
  final Set<int> exclude;
  final String title;

  /// A tap picks the exercise instead of ticking it.
  final bool single;

  @override
  ConsumerState<ExercisePickerSheet> createState() =>
      _ExercisePickerSheetState();
}

class _ExercisePickerSheetState extends ConsumerState<ExercisePickerSheet> {
  final _query = TextEditingController();
  final _focus = FocusNode();
  final _scroll = ScrollController();
  final List<Exercise> _selected = [];
  MuscleGroup? _group;
  bool _focusDecided = false;
  bool _closing = false;

  @override
  void dispose() {
    _query.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _search(String _) {
    setState(() {});
    // The best matches are at the top.
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  /// Closes with [chosen], storing the suggestions among them first.
  Future<void> _choose(List<Exercise> chosen) async {
    if (_closing) return;
    _closing = true;
    final stored = [
      for (final e in chosen)
        e.isSuggestion ? await ref.read(exerciseRepoProvider).adopt(e) : e,
    ];
    if (mounted) Navigator.pop(context, stored);
  }

  void _toggle(Exercise e) {
    if (widget.single) return unawaited(_choose([e]));
    setState(() {
      final i = _selected.indexWhere((x) => x.id == e.id);
      if (i >= 0) {
        _selected.removeAt(i);
      } else {
        _selected.add(e);
      }
    });
  }

  Future<void> _create() async {
    final created = await showExerciseEditor(
      context,
      initialName: _query.text.trim(),
    );
    if (created == null || !mounted) return;
    // On its own there is nothing left to confirm.
    if (widget.single || _selected.isEmpty) {
      return Navigator.pop(context, [created]);
    }
    setState(() {
      _selected.add(created);
      _query.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final all = ref.watch(exercisesProvider).value;
    final archived =
        ref.watch(archivedExercisesProvider).value ?? const <Exercise>[];
    final usage = ref.watch(exerciseUsageProvider).value;
    final custom = ref.watch(customEquipmentProvider);
    final q = _query.text.trim();
    final available = [
      for (final e in all ?? const <Exercise>[])
        if (!widget.exclude.contains(e.id)) e,
    ];
    final suggested = all == null
        ? const <Exercise>[]
        : suggestedExercises([...all, ...archived]);
    final groups = {
      for (final e in [...available, ...suggested]) e.muscleGroup,
    };
    // A filter whose exercises are all gone no longer applies.
    final group = groups.contains(_group) ? _group : null;
    final ranked = rankExercises(
      available,
      query: q,
      group: group,
      usage: usage ?? const {},
      custom: custom,
    );
    // In the order of the catalogue, the main lifts of each muscle first.
    final suggestions = q.isEmpty
        ? [
            for (final e in suggested)
              if (group == null || e.muscleGroup == group) e,
          ]
        : rankExercises(suggested, query: q, group: group).exercises;
    final matches = ranked.exercises.length + suggestions.length;
    List<Exercise> found(List<Exercise> from) => q.isEmpty
        ? const []
        : rankExercises(from, query: q, custom: custom).exercises;
    // Matches the search finds but doesn't offer, so it never comes up blank.
    final hidden = group == null || q.isEmpty
        ? 0
        : found([...available, ...suggested]).length - matches;
    final added = found([
      for (final e in all ?? const <Exercise>[])
        if (widget.exclude.contains(e.id)) e,
    ]);
    final shelved = found(archived);
    final name = exerciseKey(q);
    final taken = [
      ...?all,
      ...archived,
      ...suggested,
    ].any((e) => name.isNotEmpty && exerciseKey(e.name) == name);
    final canCreate = all != null && (q.isEmpty ? available.isEmpty : !taken);

    // The keyboard would cover the recent exercises, which are one tap away.
    if (!_focusDecided && all != null && usage != null) {
      _focusDecided = true;
      if (available.isNotEmpty && ranked.recent == 0) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _focus.requestFocus();
        });
      }
    }

    final rows = [
      ...rankedRows(ranked),
      if (suggestions.isNotEmpty) ...['Suggestions', ...suggestions],
    ];
    final create = PickerAction(
      label: q.isEmpty ? 'Create exercise' : 'Create “$q”',
      onTap: _create,
    );
    return SearchPickerSheet(
      title: widget.title,
      controller: _scroll,
      search: SearchField(
        controller: _query,
        focusNode: _focus,
        autofocus: false,
        hintText: 'Search or create exercise',
        textCapitalization: TextCapitalization.words,
        onChanged: _search,
      ),
      slivers: [
        if (groups.length > 1)
          SliverToBoxAdapter(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(
                Space.lg,
                0,
                Space.lg,
                Space.sm,
              ),
              child: Row(
                spacing: Space.sm,
                children: [
                  ChoiceChip(
                    label: const Text('All'),
                    selected: group == null,
                    onSelected: (_) => setState(() => _group = null),
                  ),
                  for (final g in MuscleGroup.values)
                    if (groups.contains(g))
                      ChoiceChip(
                        label: Text(g.label),
                        selected: group == g,
                        onSelected: (_) => setState(() => _group = g),
                      ),
                ],
              ),
            ),
          ),
        if (canCreate && q.isEmpty) SliverToBoxAdapter(child: create),
        SliverList.builder(
          itemCount: rows.length,
          itemBuilder: (context, i) => switch (rows[i]) {
            final Exercise e => PickerTile(
              key: ValueKey(e.id),
              title: e.name,
              subtitle: exerciseDetail(e, custom),
              selected: _selected.any((x) => x.id == e.id),
              multiple: !widget.single,
              onTap: () => _toggle(e),
            ),
            final label => SectionLabel(label as String),
          },
        ),
        SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Below the matches: what is there is better than a new one.
              if (canCreate && q.isNotEmpty) create,
              if (hidden > 0)
                PickerNote(
                  hidden == 1
                      ? '1 more in another muscle group'
                      : '$hidden more in other muscle groups',
                  action: TextButton(
                    onPressed: () => setState(() => _group = null),
                    child: const Text('Show all'),
                  ),
                )
              else if (q.isNotEmpty && matches == 0)
                PickerNote(
                  added.isEmpty && shelved.isEmpty
                      ? 'No exercises match “$q”'
                      : 'Nothing else matches “$q”',
                ),
              if (q.isEmpty &&
                  all != null &&
                  all.isNotEmpty &&
                  available.isEmpty &&
                  suggestions.isEmpty)
                const PickerNote('All your exercises are already added.'),
              if (added.isNotEmpty) ...[
                const SectionLabel('Already added'),
                for (final e in added)
                  _Unavailable(e, detail: exerciseDetail(e, custom)),
              ],
              if (shelved.isNotEmpty) ...[
                const SectionLabel('Archived'),
                for (final e in shelved)
                  _Unavailable(e, detail: 'Restore it in Gym to use it'),
              ],
            ],
          ),
        ),
      ],
      footer: widget.single
          ? null
          : PickerFooter(
              label: _selected.isEmpty
                  ? 'Select exercises'
                  : 'Add ${_selected.length}',
              onPressed: _selected.isEmpty ? null : () => _choose(_selected),
            ),
    );
  }
}

/// A match that can't be picked here, and why.
class _Unavailable extends StatelessWidget {
  const _Unavailable(this.exercise, {required this.detail});
  final Exercise exercise;
  final String detail;

  @override
  Widget build(BuildContext context) => ListTile(
    key: ValueKey(exercise.id),
    enabled: false,
    title: Text(exercise.name),
    subtitle: Text(detail),
  );
}

/// The rows of a ranked list: its exercises, with a heading above the recent
/// ones and above the rest when there are both.
List<Object> rankedRows(RankedExercises ranked) => [
  for (final (i, e) in ranked.exercises.indexed) ...[
    if (ranked.recent > 0 && i == 0) 'Recent',
    if (ranked.recent > 0 && i == ranked.recent) 'All exercises',
    e,
  ],
];

/// Muscle, equipment and type of an exercise in a picker, e.g.
/// "Chest · Barbell".
String exerciseDetail(Exercise e, [CustomEquipmentById custom = const {}]) =>
    '${e.muscleGroup.label} · ${exerciseSubtitle(e, custom)}';

/// Equipment and type for a list subtitle, e.g. "Barbell", "Bodyweight" or
/// "Kettlebell · Distance + weight".
String exerciseSubtitle(Exercise e, [CustomEquipmentById custom = const {}]) =>
    [
      if (e.equipment != Equipment.none) equipmentLabel(e, custom),
      if (e.equipment == Equipment.none ||
          e.trackingType != TrackingType.weights)
        exerciseTypeLabel(e),
    ].join(' · ');

String exerciseTypeLabel(Exercise e) => switch ((e.trackingType, e.loadMode)) {
  (TrackingType.weights, _) => 'Weights',
  (TrackingType.duration, LoadMode.none) => 'Time',
  (TrackingType.duration, _) => 'Time + weight',
  (TrackingType.distance, LoadMode.none) => 'Distance',
  (TrackingType.distance, _) => 'Distance + weight',
  (_, LoadMode.none) => 'Bodyweight',
  (_, LoadMode.added) => 'Bodyweight + weight',
  (_, LoadMode.assisted) => 'Assisted bodyweight',
};
