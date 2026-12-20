import 'package:material_ui/material_ui.dart';

import '../../data/enums.dart';
import '../../domain/muscles.dart';
import '../../widgets/common.dart';
import '../../widgets/picker.dart';

/// Picks the main muscle: a tap chooses it and closes the sheet. Legacy groups
/// are offered only when they are in [current].
Future<MuscleGroup?> pickMainMuscle(
  BuildContext context, {
  MuscleGroup? selected,
  Iterable<MuscleGroup> current = const [],
}) => showAppSheet<MuscleGroup>(
  context,
  (ctx) => PickerSheet(
    title: 'Main muscle',
    message: 'The muscle that does most of the work.',
    children: _regions(
      MuscleGroup.selectableWith(current),
      (g) => PickerTile(
        key: ValueKey(g),
        title: g.label,
        subtitle: muscleHint(g),
        selected: g == selected,
        onTap: () => Navigator.pop(ctx, g),
      ),
    ),
  ),
);

/// Ticks the muscles that help besides [main]. Returns the new set on Done,
/// or null when dismissed.
Future<Set<MuscleGroup>?> pickOtherMuscles(
  BuildContext context, {
  required MuscleGroup? main,
  required Set<MuscleGroup> selected,
}) => showAppSheet<Set<MuscleGroup>>(
  context,
  (_) => _OtherMusclesSheet(main: main, initial: selected),
);

class _OtherMusclesSheet extends StatefulWidget {
  const _OtherMusclesSheet({required this.main, required this.initial});
  final MuscleGroup? main;
  final Set<MuscleGroup> initial;

  @override
  State<_OtherMusclesSheet> createState() => _OtherMusclesSheetState();
}

class _OtherMusclesSheetState extends State<_OtherMusclesSheet> {
  late var _now = widget.initial;

  @override
  Widget build(BuildContext context) => PickerSheet(
    title: 'Also works',
    message: 'Muscles that help. Each counts as half a set in your stats.',
    footer: PickerFooter(
      label: 'Done',
      onPressed: () => Navigator.pop(context, _now),
    ),
    children: _regions(
      [
        for (final g in MuscleGroup.selectableWith(widget.initial))
          if (g != widget.main &&
              g != MuscleGroup.fullBody &&
              g != MuscleGroup.other)
            g,
      ],
      (g) => PickerTile(
        key: ValueKey(g),
        title: g.label,
        subtitle: muscleHint(g),
        selected: _now.contains(g),
        multiple: true,
        onTap: () => setState(
          () => _now = _now.contains(g) ? _now.difference({g}) : {..._now, g},
        ),
      ),
    ),
  );
}

/// [groups] under the headings of their body regions.
List<Widget> _regions(
  List<MuscleGroup> groups,
  Widget Function(MuscleGroup) tile,
) => [
  for (final (region, all) in muscleRegions)
    if (all.any(groups.contains)) ...[
      SectionLabel(region),
      for (final g in all)
        if (groups.contains(g)) tile(g),
    ],
];
