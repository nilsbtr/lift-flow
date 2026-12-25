import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/database.dart';
import '../../providers.dart';
import '../../theme/app_icons.dart';
import '../../theme/tokens.dart';
import '../../widgets/adaptive.dart';
import '../../widgets/common.dart';
import '../../widgets/control_tile.dart';
import '../../widgets/picker.dart';
import 'exercise_editor_sheet.dart';
import 'exercise_list.dart';
import 'template_list.dart';

enum GymTab { exercises, templates }

/// Search state of the exercise list. It outlives the screen, which is rebuilt
/// when the window crosses the list-detail breakpoint.
class _ExerciseSearch {
  String query = '';
  bool searching = false;
}

final _exerciseSearchProvider = Provider((ref) {
  ref.watch(dataResetProvider);
  return _ExerciseSearch();
});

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
  _ExerciseSearch get _search => ref.read(_exerciseSearchProvider);
  late final TextEditingController _query;
  final _scroll = ScrollController();

  /// The lists with content under the app bar they share.
  final _scrolled = <GymTab>{};

  @override
  void initState() {
    super.initState();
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

  Widget _tab(GymTab tab, Widget list) => TickerMode(
    enabled: tab == widget.tab,
    // Closes the keyboard when the templates cover the search field.
    child: ExcludeFocus(
      excluding: tab != widget.tab,
      child: NotificationListener<ScrollMetricsNotification>(
        onNotification: (n) => n.depth == 0 && _onScroll(tab, n.metrics),
        child: NotificationListener<ScrollUpdateNotification>(
          onNotification: (n) => n.depth == 0 && _onScroll(tab, n.metrics),
          child: list,
        ),
      ),
    ),
  );

  bool _onScroll(GymTab tab, ScrollMetrics metrics) {
    final scrolled = metrics.extentBefore > 0;
    if (scrolled != _scrolled.contains(tab)) {
      setState(() => scrolled ? _scrolled.add(tab) : _scrolled.remove(tab));
    }
    return false;
  }

  Future<void> _pickGrouping() async {
    // Read before the sheet: a resize meanwhile replaces this screen.
    final settings = ref.read(settingsProvider.notifier);
    final current = ref.read(settingsProvider).exerciseGrouping;
    final picked = await pickOption(
      context,
      title: 'Group by',
      values: ExerciseGrouping.values,
      label: (g) => g.label,
      selected: (g) => g == current,
    );
    if (picked == null) return;
    await settings.update(
      AppSettingsCompanion(exerciseGrouping: Value(picked)),
    );
  }

  Future<void> _pickSort() async {
    final settings = ref.read(settingsProvider.notifier);
    final current = ref.read(settingsProvider).exerciseSort;
    final picked = await pickOption(
      context,
      title: 'Sort by',
      values: ExerciseSort.values,
      label: (s) => s.label,
      selected: (s) => s == current,
    );
    if (picked == null) return;
    await settings.update(AppSettingsCompanion(exerciseSort: Value(picked)));
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(dataResetProvider, (_, _) => setState(_query.clear));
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
    return SearchBack(
      isOpen: _search.searching && tab == GymTab.exercises && !isEmpty,
      onClose: _toggleSearch,
      child: Scaffold(
        appBar: AppBar(
          // By itself it would keep the state of the list that scrolled last.
          notificationPredicate: (_) => false,
          backgroundColor: appBarColor(
            context,
            scrolled: _scrolled.contains(tab),
          ),
          title: const Text('Gym'),
          actions: [
            if (tab == GymTab.exercises && !isEmpty) ...[
              SearchToggle(isOpen: _search.searching, onPressed: _toggleSearch),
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
              padding: const EdgeInsets.fromLTRB(
                Space.lg,
                0,
                Space.lg,
                Space.md,
              ),
              // The same place and width beside the exercise and over the
              // templates, so it doesn't jump away when tapped.
              child: Container(
                alignment: Alignment.centerLeft,
                child: SizedBox(
                  width: WindowSize.of(context).twoPane
                      ? listPaneWidth(context) - 2 * Space.lg
                      : double.infinity,
                  child: SegmentedButton<GymTab>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(
                        value: GymTab.exercises,
                        label: SegmentLabel('Exercises'),
                      ),
                      ButtonSegment(
                        value: GymTab.templates,
                        label: SegmentLabel('Templates'),
                      ),
                    ],
                    selected: {tab},
                    onSelectionChanged: (s) => context.go(
                      s.first == GymTab.templates
                          ? '/gym?tab=templates'
                          : '/gym',
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        body: IndexedStack(
          index: tab.index,
          children: [
            _tab(
              GymTab.exercises,
              ExerciseList(
                selectedId: widget.selectedId,
                scroll: _scroll,
                query: _search.query.trim(),
                searchField: _search.searching
                    ? SearchField(
                        controller: _query,
                        hintText: 'Search exercises',
                        onChanged: _setQuery,
                        onClose: _toggleSearch,
                      )
                    : null,
                onCloseSearch: _toggleSearch,
              ),
            ),
            _tab(GymTab.templates, const TemplateList()),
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
      ),
    );
  }
}
