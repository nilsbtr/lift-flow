import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/database.dart';
import '../../providers.dart';
import '../../theme/app_icons.dart';
import '../../theme/tokens.dart';
import '../../widgets/common.dart';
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
    final isEmpty =
        switch (tab) {
          GymTab.exercises => ref.watch(exercisesProvider).value?.isEmpty,
          GymTab.templates => ref.watch(templatesProvider).value?.isEmpty,
        } ??
        true;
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
              child: ExerciseList(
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
            child: const TemplateList(),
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
