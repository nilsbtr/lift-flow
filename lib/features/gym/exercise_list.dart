import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/database.dart';
import '../../data/exercise_repository.dart';
import '../../domain/dates.dart';
import '../../domain/equipment.dart';
import '../../domain/exercise_catalog.dart';
import '../../domain/exercise_search.dart';
import '../../domain/units.dart';
import '../../providers.dart';
import '../../theme/app_icons.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/adaptive.dart';
import '../../widgets/common.dart';
import '../../widgets/picker.dart';
import 'exercise_editor_screen.dart';
import 'exercise_picker_sheet.dart';

/// Offers the suggestions and creating one. Picking stores them, so there is
/// nothing left to do with the result.
Future<void> addExercises(BuildContext context, WidgetRef ref) =>
    showExercisePicker(
      context,
      exclude: {
        for (final e in ref.read(exercisesProvider).value ?? const <Exercise>[])
          e.id,
      },
    );

class ExerciseList extends ConsumerWidget {
  const ExerciseList({
    super.key,
    required this.selectedId,
    required this.scroll,
    required this.query,
    required this.searchField,
    required this.onCloseSearch,
  });
  final int? selectedId;
  final ScrollController scroll;
  final String query;

  /// Null while the search is closed.
  final Widget? searchField;
  final VoidCallback onCloseSearch;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(exercisesProvider).value;
    if (list == null) return PendingView([exercisesProvider]);
    final allArchived =
        ref.watch(archivedExercisesProvider).value ?? const <Exercise>[];
    if (list.isEmpty && allArchived.isEmpty) {
      return EmptyState(
        icon: AppIcons.dumbbell,
        title: 'No exercises yet',
        message:
            'Pick the ones you do or create your own. You can also add them '
            'during a workout.',
        action: FilledButton.icon(
          onPressed: () => addExercises(context, ref),
          icon: const AppIcon(AppIcons.plus),
          label: const Text('Add exercises'),
        ),
      );
    }

    final (grouping, sort) = ref.watch(
      settingsProvider.select((s) => (s.exerciseGrouping, s.exerciseSort)),
    );
    final usage = ref.watch(exerciseUsageProvider).value;
    // Showing the list before its order is known would make it jump.
    if (usage == null && sort != ExerciseSort.name) {
      return PendingView([exerciseUsageProvider]);
    }
    final custom = ref.watch(customEquipmentProvider);
    final searching = query.isNotEmpty;

    void open(Exercise e) {
      FocusScope.of(context).unfocus();
      context.go('/gym/exercise/${e.id}');
    }

    Future<void> create() async {
      final created = await showExerciseEditor(context, initialName: query);
      if (created != null && context.mounted) onCloseSearch();
    }

    // The row moves up to the user’s own exercises.
    Future<void> adopt(Exercise e) async {
      try {
        await ref.read(exerciseRepoProvider).adopt(e);
        if (context.mounted) toast(context, '${e.name} added');
      } on DuplicateNameException {
        // Tapped twice.
      }
    }

    List<Exercise> matching(List<Exercise> from) => rankExercises(
      from,
      query: query,
      usage: usage ?? const {},
      custom: custom,
    ).exercises;
    final archived = searching ? matching(allArchived) : allArchived;
    final sections = searching
        ? [(title: null, exercises: matching(list))]
        : exerciseSections(
            list,
            grouping: grouping,
            sort: sort,
            usage: usage ?? const {},
            custom: custom,
          );
    final suggestions = searching
        ? matching(suggestedExercises([...list, ...allArchived]))
        : const <Exercise>[];
    final rows = <Object>[
      for (final s in sections) ...[?s.title, ...s.exercises],
      if (suggestions.isNotEmpty) ...['Suggestions', ...suggestions],
    ];
    final noMatch = rows.isEmpty && archived.isEmpty;
    final name = exerciseKey(query);
    final canCreate =
        name.isNotEmpty &&
        !noMatch &&
        ![
          ...list,
          ...allArchived,
          ...suggestions,
        ].any((e) => exerciseKey(e.name) == name);

    String subtitle(Exercise e) {
      final use = usage?[e.id];
      return [
        if (searching || grouping != ExerciseGrouping.muscle)
          e.muscleGroup.label,
        exerciseSubtitle(e, custom),
        if (!searching)
          ...switch (sort) {
            ExerciseSort.name => const <String>[],
            _ when use == null => ['Never logged'],
            ExerciseSort.recent => [relativeDay(use.lastUsed)],
            ExerciseSort.frequent => [fmtCount(use.count, 'workout')],
          },
      ].join(' · ');
    }

    return CustomScrollView(
      controller: scroll,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      slivers: [
        // Scrolls away, so a short window keeps its room for the list.
        if (searchField case final field?)
          SliverFloatingHeader(
            child: ListenableBuilder(
              listenable: scroll,
              builder: (context, child) => Material(
                color: appBarColor(
                  context,
                  scrolled: scroll.hasClients && scroll.offset > 0,
                ),
                child: child,
              ),
              child: field,
            ),
          ),
        if (noMatch)
          SliverFillRemaining(
            hasScrollBody: false,
            child: EmptyState(
              icon: AppIcons.search,
              title: 'No matching exercises',
              message: 'Try a name, muscle or equipment.',
              action: OutlinedButton(
                onPressed: create,
                child: Text('Create “$query”'),
              ),
            ),
          ),
        SliverList.builder(
          itemCount: rows.length,
          itemBuilder: (context, i) {
            final r = rows[i];
            if (r is! Exercise) return SectionLabel(r as String);
            return _Row(
              key: ValueKey(r.id),
              title: r.name,
              subtitle: subtitle(r),
              trailing: r.isSuggestion
                  ? Semantics(label: 'Add', child: const AppIcon(AppIcons.plus))
                  : const RowChevron(),
              selected: r.id == selectedId,
              onTap: () => r.isSuggestion ? adopt(r) : open(r),
            );
          },
        ),
        if (archived.isNotEmpty)
          _Archived(
            // Starts open for a search and closed again after it.
            key: ValueKey(searching),
            exercises: archived,
            subtitle: subtitle,
            open: searching || list.isEmpty,
            selectedId: selectedId,
            onOpen: open,
          ),
        if (canCreate)
          SliverToBoxAdapter(
            child: PickerAction(label: 'Create “$query”', onTap: create),
          ),
        const SliverToBoxAdapter(child: SizedBox(height: Space.fab)),
      ],
    );
  }
}

/// A line of the list. Its rounded ground shows which one is open beside it.
class _Row extends StatelessWidget {
  const _Row({
    super.key,
    required this.title,
    this.subtitle,
    required this.trailing,
    this.selected = false,
    this.muted = false,
    required this.onTap,
  });
  final String title;
  final String? subtitle;
  final Widget trailing;
  final bool selected;
  final bool muted;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Space.sm),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: Space.sm),
        shape: const RoundedRectangleBorder(borderRadius: Radii.smAll),
        title: Text(
          title,
          style: muted ? TextStyle(color: LiftColors.of(context).muted) : null,
        ),
        subtitle: switch (subtitle) {
          final s? => Text(s),
          null => null,
        },
        trailing: trailing,
        selected: selected,
        selectedColor: scheme.onSurface,
        selectedTileColor: scheme.primaryContainer,
        onTap: onTap,
      ),
    );
  }
}

/// The archived exercises, folded away below the others.
class _Archived extends ConsumerStatefulWidget {
  const _Archived({
    super.key,
    required this.exercises,
    required this.subtitle,
    required this.open,
    required this.selectedId,
    required this.onOpen,
  });
  final List<Exercise> exercises;
  final String Function(Exercise) subtitle;
  final bool open;
  final int? selectedId;
  final ValueChanged<Exercise> onOpen;

  @override
  ConsumerState<_Archived> createState() => _ArchivedState();
}

class _ArchivedState extends ConsumerState<_Archived> {
  late bool _open = widget.open;

  @override
  Widget build(BuildContext context) => SliverMainAxisGroup(
    slivers: [
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.only(top: Space.lg),
          child: MergeSemantics(
            child: Semantics(
              expanded: _open,
              child: _Row(
                title: 'Archived (${widget.exercises.length})',
                trailing: ExpandChevron(open: _open),
                onTap: () => setState(() => _open = !_open),
              ),
            ),
          ),
        ),
      ),
      SliverReveal(
        open: _open,
        sliver: SliverList.builder(
          itemCount: widget.exercises.length,
          itemBuilder: (context, i) {
            final e = widget.exercises[i];
            return _Row(
              key: ValueKey(e.id),
              title: e.name,
              subtitle: widget.subtitle(e),
              muted: true,
              trailing: TextButton(
                // In line with the chevrons.
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.only(left: Space.md),
                  alignment: Alignment.centerRight,
                ),
                onPressed: () =>
                    ref.read(exerciseRepoProvider).setArchived(e.id, false),
                child: Text('Restore', semanticsLabel: 'Restore ${e.name}'),
              ),
              selected: e.id == widget.selectedId,
              onTap: () => widget.onOpen(e),
            );
          },
        ),
      ),
    ],
  );
}
