import 'package:material_ui/material_ui.dart';

import '../../data/enums.dart';
import '../../domain/loading.dart';
import '../../domain/units.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/bar_view.dart';
import '../../widgets/common.dart';
import 'workout_controller.dart';

/// Where the plates go, e.g. "Per side".
String plateSide(BarSetup bar) => bar.oneEnd ? 'One end' : 'Per side';

/// Pictures what to load for the next open set of [exercise]. Empty when all
/// sets are done or the next one has no known weight.
class NextLoad extends StatelessWidget {
  const NextLoad({
    super.key,
    required this.exercise,
    required this.bar,
    required this.unit,
  });

  final DraftExercise exercise;
  final BarSetup bar;
  final WeightUnit unit;

  @override
  Widget build(BuildContext context) {
    final i = exercise.nextOpen;
    final kg = i == null ? null : exercise.loadAt(i);
    if (i == null || kg == null) return const SizedBox.shrink();
    final text = CardText.of(context);
    final labels = setLabels(exercise.sets.map((s) => s.setType));
    final set = setSemantics(exercise.sets[i].setType, labels[i]);
    final weight = '${fmtWeight(kg, unit)} ${unit.label}';
    final total = bar.entry.toTotal(kg, bar.barKg);
    final load = bar.load(kg);
    // What is left over has its own line: it isn't always per side.
    final left = load.remainderKg > 0
        ? '${fmtWeight(load.remainderKg, unit)} ${unit.label} left over'
              '${bar.entry == PlateEntry.oneSide ? ' per side' : ''}'
        : null;
    final plates = fmtPlates(
      left == null ? load : PlateLoad(load.perSide, 0),
      unit,
      hasBar: bar.barKg > 0,
    );
    final what = [
      switch (bar.entry) {
        PlateEntry.oneSide => '$set · $weight per side',
        PlateEntry.oneEnd => '$set · $weight on one end',
        PlateEntry.total => '$set · $weight',
      },
      if (bar.entry == PlateEntry.oneSide)
        '${fmtWeight(total, unit)} ${unit.label} total',
    ].join(' · ');
    return Semantics(
      container: true,
      label: ['Next: $what', '${plateSide(bar)}: $plates', ?left].join('. '),
      excludeSemantics: true,
      child: Container(
        margin: const EdgeInsets.fromLTRB(
          Space.md,
          Space.xs,
          Space.md,
          Space.sm,
        ),
        padding: const EdgeInsets.symmetric(
          horizontal: Space.md,
          vertical: Space.sm,
        ),
        decoration: BoxDecoration(
          color: LiftColors.of(context).raised,
          borderRadius: Radii.smAll,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Next · $what', style: text.caption),
            const SizedBox(height: Space.sm),
            AnimatedSwitcher(
              duration: Motion.of(context, Motion.medium),
              child: BarView(
                key: ValueKey(load.perSide.join(' ')),
                load: load,
                unit: unit,
                oneEnd: bar.oneEnd,
                curved: bar.curved,
              ),
            ),
            const SizedBox(height: Space.sm),
            Text(
              load.perSide.isEmpty || bar.oneEnd ? plates : '$plates each side',
              textAlign: TextAlign.center,
              style: text.item,
            ),
            if (left != null)
              Text(left, textAlign: TextAlign.center, style: text.caption),
          ],
        ),
      ),
    );
  }
}
