import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/database.dart';
import '../../domain/dates.dart';
import '../../domain/exercise_search.dart';
import '../../domain/units.dart';
import '../../providers.dart';
import '../../theme/app_icons.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/common.dart';
import 'exercise_editor_sheet.dart';
import 'exercise_picker_sheet.dart';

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
    if (list == null) return const SizedBox.shrink();
    if (list.isEmpty) {
      return EmptyState(
        icon: AppIcons.dumbbell,
        title: 'No exercises yet',
        message:
            'Add the exercises you do. You can also create them '
            'on the fly during a workout.',
        action: FilledButton.icon(
          onPressed: () => showExerciseEditor(context),
          icon: const AppIcon(AppIcons.plus),
          label: const Text('Create exercise'),
        ),
      );
    }

    final (grouping, sort) = ref.watch(
      settingsProvider.select((s) => (s.exerciseGrouping, s.exerciseSort)),
    );
    final usage = ref.watch(exerciseUsageProvider).value;
    // Showing the list before its order is known would make it jump.
    if (usage == null && sort != ExerciseSort.name) {
      return const SizedBox.shrink();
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

    List<Exercise> matching(List<Exercise> from) => rankExercises(
      from,
      query: query,
      usage: usage ?? const {},
      custom: custom,
    ).exercises;
    final allArchived =
        ref.watch(archivedExercisesProvider).value ?? const <Exercise>[];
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
    final rows = <Object>[
      for (final s in sections) ...[?s.title, ...s.exercises],
    ];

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
            ExerciseSort.frequent => [
              fmtCount(use.count, 'workout'),
            ],
          },
      ].join(' · ');
    }

    final theme = Theme.of(context);
    return CustomScrollView(
      controller: scroll,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      slivers: [
        // Scrolls away, so a short window keeps its room for the list.
        if (searchField case final field?)
          SliverFloatingHeader(
            child: Material(color: theme.scaffoldBackgroundColor, child: field),
          ),
        if (rows.isEmpty && archived.isEmpty)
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
            return ListTile(
              key: ValueKey(r.id),
              title: Text(r.name),
              subtitle: Text(subtitle(r)),
              trailing: const AppIcon(AppIcons.chevronRight),
              selected: r.id == selectedId,
              selectedColor: theme.colorScheme.onSurface,
              selectedTileColor: theme.colorScheme.primaryContainer,
              onTap: () => open(r),
            );
          },
        ),
        if (archived.isNotEmpty)
          SliverToBoxAdapter(
            child: _ArchivedTile(
              // Starts open for a search and closed again after it.
              key: ValueKey(searching),
              archived: archived,
              expanded: searching,
              selectedId: selectedId,
              onOpen: open,
            ),
          ),
        const SliverToBoxAdapter(child: SizedBox(height: 96)),
      ],
    );
  }
}

class _ArchivedTile extends ConsumerWidget {
  const _ArchivedTile({
    super.key,
    required this.archived,
    required this.expanded,
    required this.selectedId,
    required this.onOpen,
  });
  final List<Exercise> archived;
  final bool expanded;
  final int? selectedId;
  final ValueChanged<Exercise> onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Padding(
    padding: const EdgeInsets.only(top: Space.lg),
    child: ExpansionTile(
      title: Text('Archived (${archived.length})'),
      initiallyExpanded: expanded,
      shape: const Border(),
      collapsedShape: const Border(),
      children: [
        for (final e in archived)
          ListTile(
            title: Text(
              e.name,
              style: TextStyle(color: LiftColors.of(context).muted),
            ),
            trailing: TextButton(
              onPressed: () =>
                  ref.read(exerciseRepoProvider).setArchived(e.id, false),
              child: const Text('Restore'),
            ),
            selected: e.id == selectedId,
            selectedTileColor: Theme.of(context).colorScheme.primaryContainer,
            onTap: () => onOpen(e),
          ),
      ],
    ),
  );
}
