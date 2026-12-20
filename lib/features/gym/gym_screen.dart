import 'dart:async';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/database.dart';
import '../../data/template_repository.dart';
import '../../domain/exercise_search.dart';
import '../../domain/units.dart';
import '../../providers.dart';
import '../../theme/app_icons.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/common.dart';
import 'exercise_editor_sheet.dart';
import 'exercise_picker_sheet.dart';
import 'template_folders.dart';

enum GymTab { exercises, templates }

/// The segment lives in the URL (`/gym?tab=templates`) so links and the
/// restored tab stack land on the right list.
class GymScreen extends ConsumerWidget {
  const GymScreen({super.key, this.tab = GymTab.exercises, this.selectedId});
  final GymTab tab;

  /// The exercise open in the detail pane beside the list, if any.
  final int? selectedId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // The empty state has its own create button.
    final isEmpty =
        switch (tab) {
          GymTab.exercises => ref.watch(exercisesProvider).value?.isEmpty,
          GymTab.templates => ref.watch(templatesProvider).value?.isEmpty,
        } ??
        true;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Gym'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(kMinTap + Space.md),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.md),
            child: SizedBox(
              width: double.infinity,
              child: SegmentedButton<GymTab>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(
                    value: GymTab.exercises,
                    label: _SegmentLabel('Exercises'),
                  ),
                  ButtonSegment(
                    value: GymTab.templates,
                    label: _SegmentLabel('Templates'),
                  ),
                ],
                selected: {tab},
                onSelectionChanged: (s) => context.go(
                  s.first == GymTab.templates ? '/gym?tab=templates' : '/gym',
                ),
              ),
            ),
          ),
        ),
      ),
      body: IndexedStack(
        index: tab.index,
        children: [
          TickerMode(
            enabled: tab == GymTab.exercises,
            // Closes the keyboard when the templates cover the search field.
            child: ExcludeFocus(
              excluding: tab != GymTab.exercises,
              child: _ExerciseList(selectedId: selectedId),
            ),
          ),
          TickerMode(
            enabled: tab == GymTab.templates,
            child: const _TemplateList(),
          ),
        ],
      ),
      floatingActionButton: isEmpty
          ? null
          : FloatingActionButton.extended(
              heroTag: 'gym-fab',
              onPressed: () => tab == GymTab.exercises
                  ? showExerciseEditor(context)
                  : context.push('/gym/template/new'),
              icon: const AppIcon(AppIcons.plus),
              label: Text(tab == GymTab.exercises ? 'Exercise' : 'Template'),
            ),
    );
  }
}

/// Shrinks instead of wrapping: the app bar has no room for a second line.
class _SegmentLabel extends StatelessWidget {
  const _SegmentLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) =>
      FittedBox(fit: BoxFit.scaleDown, child: Text(text, softWrap: false));
}

/// The search text. It outlives the list, which is rebuilt when the window
/// crosses the list-detail breakpoint.
class _ExerciseSearch {
  String query = '';
}

final _exerciseSearchProvider = Provider((ref) => _ExerciseSearch());

class _ExerciseList extends ConsumerStatefulWidget {
  const _ExerciseList({this.selectedId});
  final int? selectedId;

  @override
  ConsumerState<_ExerciseList> createState() => _ExerciseListState();
}

class _ExerciseListState extends ConsumerState<_ExerciseList> {
  late final _ExerciseSearch _search;
  late final TextEditingController _query;
  final _scroll = ScrollController();

  // Not lazily: the fields stay unused, until dispose, while there is no list.
  @override
  void initState() {
    super.initState();
    _search = ref.read(_exerciseSearchProvider);
    _query = TextEditingController(text: _search.query);
  }

  @override
  void dispose() {
    _query.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _setQuery(String text) {
    setState(() => _search.query = text);
    // The best matches are at the top.
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _clear() {
    _query.clear();
    _setQuery('');
  }

  Future<void> _create(String name) async {
    final created = await showExerciseEditor(context, initialName: name);
    if (created != null && mounted) _clear();
  }

  void _open(Exercise e) {
    FocusScope.of(context).unfocus();
    context.go('/gym/exercise/${e.id}');
  }

  @override
  Widget build(BuildContext context) {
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
    final query = _query.text.trim();
    final searching = query.isNotEmpty;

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
              use.count == 1 ? '1 workout' : '${use.count} workouts',
            ],
          },
      ].join(' · ');
    }

    final theme = Theme.of(context);
    return CustomScrollView(
      controller: _scroll,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      slivers: [
        // Scrolls away, so a short window keeps its room for the list.
        SliverFloatingHeader(
          child: Material(
            color: theme.scaffoldBackgroundColor,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                Space.lg,
                0,
                Space.sm,
                Space.sm,
              ),
              child: Row(
                spacing: Space.xs,
                children: [
                  Expanded(
                    child: TextField(
                      controller: _query,
                      textInputAction: TextInputAction.search,
                      onChanged: _setQuery,
                      decoration: InputDecoration(
                        hintText: 'Search exercises',
                        prefixIcon: const AppIcon(AppIcons.search),
                        suffixIcon: _query.text.isEmpty
                            ? null
                            : IconButton(
                                tooltip: 'Clear search',
                                onPressed: _clear,
                                icon: const AppIcon(AppIcons.close),
                              ),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Group and sort',
                    // Search results are in order of their match.
                    onPressed: searching
                        ? null
                        : () => showAppSheet<void>(
                            context,
                            (_) => const _ExerciseViewSheet(),
                          ),
                    icon: const AppIcon(AppIcons.sliders),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (rows.isEmpty && archived.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: EmptyState(
              icon: AppIcons.search,
              title: 'No matching exercises',
              message: 'Try a name, muscle or equipment.',
              action: OutlinedButton(
                onPressed: () => _create(query),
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
              selected: r.id == widget.selectedId,
              selectedColor: theme.colorScheme.onSurface,
              selectedTileColor: theme.colorScheme.primaryContainer,
              onTap: () => _open(r),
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
              selectedId: widget.selectedId,
              onOpen: _open,
            ),
          ),
        const SliverToBoxAdapter(child: SizedBox(height: 96)),
      ],
    );
  }
}

/// How the exercise list is grouped and sorted. Changes apply right away.
class _ExerciseViewSheet extends ConsumerWidget {
  const _ExerciseViewSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (grouping, sort) = ref.watch(
      settingsProvider.select((s) => (s.exerciseGrouping, s.exerciseSort)),
    );
    void update(AppSettingsCompanion changes) =>
        unawaited(ref.read(settingsProvider.notifier).update(changes));
    return SingleChildScrollView(
      padding: const EdgeInsets.only(bottom: Space.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          const SectionLabel('Group by'),
          RadioGroup<ExerciseGrouping>(
            groupValue: grouping,
            onChanged: (v) =>
                update(AppSettingsCompanion(exerciseGrouping: Value(v!))),
            child: Column(
              children: [
                for (final g in ExerciseGrouping.values)
                  RadioListTile(value: g, title: Text(g.label)),
              ],
            ),
          ),
          const SectionLabel('Sort by'),
          RadioGroup<ExerciseSort>(
            groupValue: sort,
            onChanged: (v) =>
                update(AppSettingsCompanion(exerciseSort: Value(v!))),
            child: Column(
              children: [
                for (final s in ExerciseSort.values)
                  RadioListTile(value: s, title: Text(s.label)),
              ],
            ),
          ),
        ],
      ),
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

class _TemplateList extends ConsumerStatefulWidget {
  const _TemplateList();

  @override
  ConsumerState<_TemplateList> createState() => _TemplateListState();
}

class _TemplateListState extends ConsumerState<_TemplateList> {
  List<TemplateDetail>? _optimistic;

  /// Reorders within one section; templates elsewhere keep their place.
  void _reorder(
    List<TemplateDetail> all,
    List<TemplateDetail> section,
    int from,
    int to,
  ) {
    final moved = [...section];
    moved.insert(to, moved.removeAt(from));
    final ids = reorderWithin(
      [for (final d in all) d.template.id],
      [for (final d in section) d.template.id],
      [for (final d in moved) d.template.id],
    );
    final byId = {for (final d in all) d.template.id: d};
    setState(() => _optimistic = [for (final id in ids) byId[id]!]);
    ref.read(templateRepoProvider).reorder(ids).whenComplete(() {
      if (mounted) setState(() => _optimistic = null);
    });
  }

  Widget _section(
    List<TemplateDetail> all,
    List<TemplateDetail> section, {
    bool inFolder = false,
  }) => SliverReorderableList(
    itemCount: section.length,
    onReorderItem: (from, to) => _reorder(all, section, from, to),
    proxyDecorator: (child, _, animation) => AnimatedBuilder(
      animation: animation,
      builder: (context, child) => Material(
        elevation: Curves.easeInOut.transform(animation.value) * 6,
        // A row has no ground of its own once it leaves its folder.
        color: inFolder ? LiftColors.of(context).raised : Colors.transparent,
        borderRadius: inFolder ? Radii.smAll : null,
        child: child,
      ),
      child: child,
    ),
    itemBuilder: (context, i) {
      final d = section[i];
      return Padding(
        key: ValueKey(d.template.id),
        padding: EdgeInsets.only(bottom: inFolder ? 0 : Space.sm),
        child: TemplateCard(
          detail: d,
          inFolder: inFolder,
          onTap: () => context.push('/gym/template/${d.template.id}'),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              TemplateMenu(template: d.template),
              ReorderableDragStartListener(
                index: i,
                child: Padding(
                  padding: const EdgeInsets.all(Space.md),
                  child: AppIcon(
                    AppIcons.drag,
                    color: LiftColors.of(context).muted,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );

  @override
  Widget build(BuildContext context) {
    final stream = ref.watch(templatesProvider).value;
    if (stream == null) return const SizedBox.shrink();
    final templates = _optimistic ?? stream;
    if (templates.isEmpty) {
      return EmptyState(
        icon: AppIcons.notepad,
        title: 'No templates yet',
        message:
            'A template is a reusable workout, like “Push” or “Legs”. '
            'Start it from Home with one tap.',
        action: FilledButton.icon(
          onPressed: () => context.push('/gym/template/new'),
          icon: const AppIcon(AppIcons.plus),
          label: const Text('Create template'),
        ),
      );
    }
    final folders = ref.watch(templateFoldersProvider).value ?? const [];
    final sections = groupTemplates(templates, folders);
    final text = CardText.of(context);
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(Space.lg, Space.sm, Space.lg, 0),
          sliver: _section(templates, sections.unfiled),
        ),
        for (final s in sections.folders)
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.sm),
            sliver: DecoratedSliver(
              decoration: folderDecoration(context),
              sliver: SliverMainAxisGroup(
                slivers: [
                  SliverToBoxAdapter(
                    child: FolderHeader(
                      section: s,
                      onToggle: () => toggleFolder(ref, s.folder),
                      trailing: FolderMenu(folder: s.folder, folders: folders),
                    ),
                  ),
                  if (!s.folder.isCollapsed) ...[
                    if (s.templates.isEmpty)
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(
                            FolderHeader.textInset,
                            0,
                            Space.lg,
                            Space.md,
                          ),
                          child: Text(
                            'Move templates here from their menu.',
                            style: text.support,
                          ),
                        ),
                      )
                    else
                      _section(templates, s.templates, inFolder: true),
                    const SliverToBoxAdapter(child: SizedBox(height: Space.xs)),
                  ],
                ],
              ),
            ),
          ),
        const SliverToBoxAdapter(child: SizedBox(height: 96)),
      ],
    );
  }
}

class TemplateCard extends StatelessWidget {
  const TemplateCard({
    super.key,
    required this.detail,
    this.onTap,
    this.trailing,
    this.caption,
    this.inFolder = false,
  });

  final TemplateDetail detail;
  final VoidCallback? onTap;
  final Widget? trailing;
  final String? caption;

  /// A row of its folder's card instead of a card of its own.
  final bool inFolder;

  @override
  Widget build(BuildContext context) {
    final names = templateSummary(detail.items);
    final content = Row(
      children: [
        Expanded(
          child: CardHeading(
            detail.template.name,
            support: detail.items.isEmpty ? 'No exercises' : names,
            supportLines: 2,
            caption: caption,
          ),
        ),
        if (trailing case final t?) ...[const SizedBox(width: Space.sm), t],
      ],
    );
    const padding = EdgeInsets.fromLTRB(Space.lg, Space.md, Space.sm, Space.md);
    if (!inFolder) {
      return FlatCard(onTap: onTap, padding: padding, child: content);
    }
    return Material(
      type: MaterialType.transparency,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          const Divider(indent: Space.lg, endIndent: Space.lg),
          InkWell(
            onTap: onTap,
            child: Padding(padding: padding, child: content),
          ),
        ],
      ),
    );
  }
}
