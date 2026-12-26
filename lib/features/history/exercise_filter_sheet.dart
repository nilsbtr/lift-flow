import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/database.dart';
import '../../domain/equipment.dart';
import '../../domain/exercise_search.dart';
import '../../providers.dart';
import '../../widgets/common.dart';
import '../../widgets/picker.dart';

/// Picks the exercise to filter by, archived ones included. A tap chooses it
/// and closes the sheet. Ranked and searched like the exercise picker.
class ExerciseFilterSheet extends ConsumerStatefulWidget {
  const ExerciseFilterSheet({super.key, required this.selectedId});
  final int? selectedId;

  @override
  ConsumerState<ExerciseFilterSheet> createState() =>
      _ExerciseFilterSheetState();
}

class _ExerciseFilterSheetState extends ConsumerState<ExerciseFilterSheet> {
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
        if (all == null)
          SliverFillRemaining(
            child: PendingView([
              exercisesProvider,
              archivedExercisesProvider,
              exerciseUsageProvider,
            ]),
          )
        else if (all.isEmpty)
          const SliverToBoxAdapter(
            child: PickerNote('Nothing to choose from yet.'),
          )
        else if (rows.isEmpty)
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
