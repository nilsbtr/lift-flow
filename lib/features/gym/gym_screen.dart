import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/database.dart';
import '../../data/exercise_repository.dart';
import '../../data/template_repository.dart';
import '../../domain/exercise_catalog.dart';
import '../../domain/exercise_search.dart';
import '../../domain/units.dart';
import '../../providers.dart';
import '../../theme/app_icons.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/common.dart';
import '../../widgets/picker.dart';
import 'exercise_editor_sheet.dart';
import 'exercise_picker_sheet.dart';
import 'template_folders.dart';

enum GymTab { exercises, templates }

/// Search state of the exercise list. It outlives the screen, which is rebuilt
/// when the window crosses the list-detail breakpoint.
class _ExerciseSearch {
  String query = '';
  bool searching = false;
}

final _exerciseSearchProvider = Provider((ref) => _ExerciseSearch());

/// The segment lives in the URL (`/gym?tab=templates`) so links and the
/// restored tab stack land on the right list.
class GymScreen extends ConsumerStatefulWidget {
  const GymScreen({super.key, this.tab = GymTab.exercises, this.selectedId});
  final GymTab tab;

  /// The exercise open in the detail pane beside the list, if any.
  final int? selectedId;

  @override
  ConsumerState<GymScreen> createState() => _GymScreenState();
}

class _GymScreenState extends ConsumerState<GymScreen> {
  late final _ExerciseSearch _search;
  late final TextEditingController _query;
  final _scroll = ScrollController();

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
    // The field and the best matches are at the top.
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _toggleSearch() {
    _search.searching = !_search.searching;
    _query.clear();
    _setQuery('');
  }

  Future<void> _pickGrouping() async {
    final current = ref.read(settingsProvider).exerciseGrouping;
    final picked = await pickOption(
      context,
      title: 'Group by',
      values: ExerciseGrouping.values,
      label: (g) => g.label,
      selected: (g) => g == current,
    );
    if (picked == null || !mounted) return;
    await ref
        .read(settingsProvider.notifier)
        .update(AppSettingsCompanion(exerciseGrouping: Value(picked)));
  }

  Future<void> _pickSort() async {
    final current = ref.read(settingsProvider).exerciseSort;
    final picked = await pickOption(
      context,
      title: 'Sort by',
      values: ExerciseSort.values,
      label: (s) => s.label,
      selected: (s) => s == current,
    );
    if (picked == null || !mounted) return;
    await ref
        .read(settingsProvider.notifier)
        .update(AppSettingsCompanion(exerciseSort: Value(picked)));
  }

  @override
  Widget build(BuildContext context) {
    final tab = widget.tab;
    // Search results are in order of their match.
    final canArrange = _search.query.trim().isEmpty;
    // The empty state has its own create button.
    final isEmpty = switch (tab) {
      GymTab.exercises =>
        (ref.watch(exercisesProvider).value ?? const []).isEmpty &&
            (ref.watch(archivedExercisesProvider).value ?? const []).isEmpty,
      GymTab.templates => ref.watch(templatesProvider).value?.isEmpty ?? true,
    };
    return Scaffold(
      appBar: AppBar(
        title: const Text('Gym'),
        actions: [
          if (tab == GymTab.exercises && !isEmpty) ...[
            IconButton(
              tooltip: _search.searching ? 'Close search' : 'Search',
              onPressed: _toggleSearch,
              icon: AppIcon(
                _search.searching ? AppIcons.close : AppIcons.search,
              ),
            ),
            IconButton(
              tooltip: 'Group by',
              onPressed: canArrange ? _pickGrouping : null,
              icon: const AppIcon(AppIcons.layers),
            ),
            IconButton(
              tooltip: 'Sort by',
              onPressed: canArrange ? _pickSort : null,
              icon: const AppIcon(AppIcons.sort),
            ),
          ],
        ],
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
              child: _ExerciseList(
                selectedId: widget.selectedId,
                scroll: _scroll,
                query: _search.query.trim(),
                searchField: _search.searching
                    ? SearchField(
                        controller: _query,
                        hintText: 'Search exercises',
                        onChanged: _setQuery,
                      )
                    : null,
                onCloseSearch: _toggleSearch,
              ),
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
                  ? _addExercises(context, ref)
                  : context.push('/gym/template/new'),
              icon: const AppIcon(AppIcons.plus),
              label: Text(tab == GymTab.exercises ? 'Exercise' : 'Template'),
            ),
    );
  }
}

/// Offers the suggestions and creating one. Picking stores them, so there is
/// nothing left to do with the result.
Future<void> _addExercises(BuildContext context, WidgetRef ref) =>
    showExercisePicker(
      context,
      exclude: {
        for (final e in ref.read(exercisesProvider).value ?? const <Exercise>[])
          e.id,
      },
    );

/// Shrinks instead of wrapping: the app bar has no room for a second line.
class _SegmentLabel extends StatelessWidget {
  const _SegmentLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) =>
      FittedBox(fit: BoxFit.scaleDown, child: Text(text, softWrap: false));
}

class _ExerciseList extends ConsumerWidget {
  const _ExerciseList({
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
          onPressed: () => _addExercises(context, ref),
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

    // The row moves up to the user’s own exercises.
    Future<void> adopt(Exercise e) async {
      try {
        await ref.read(exerciseRepoProvider).adopt(e);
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
            ExerciseSort.frequent => [
              use.count == 1 ? '1 workout' : '${use.count} workouts',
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
            return ListTile(
              key: ValueKey(r.id),
              title: Text(r.name),
              subtitle: Text(subtitle(r)),
              trailing: r.isSuggestion
                  ? Semantics(label: 'Add', child: const AppIcon(AppIcons.plus))
                  : const AppIcon(AppIcons.chevronRight),
              selected: r.id == selectedId,
              selectedColor: theme.colorScheme.onSurface,
              selectedTileColor: theme.colorScheme.primaryContainer,
              onTap: () => r.isSuggestion ? adopt(r) : open(r),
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
        if (canCreate)
          SliverToBoxAdapter(
            child: PickerAction(label: 'Create “$query”', onTap: create),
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
