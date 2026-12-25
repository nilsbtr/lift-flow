import 'package:material_ui/material_ui.dart';

import '../../data/enums.dart';
import '../../domain/loading.dart';
import '../../domain/units.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/bar_view.dart';
import '../../widgets/common.dart';
import '../../widgets/set_type.dart';
import 'workout_controller.dart';

/// Where the plates go, e.g. "Per side".
String plateSide(BarSetup bar) => bar.oneEnd ? 'One end' : 'Per side';

/// Pictures what to load for the set at [index] of [exercise]. Empty without
/// one or when its weight isn’t known.
class NextLoad extends StatelessWidget {
  const NextLoad({
    super.key,
    required this.exercise,
    required this.index,
    required this.bar,
    required this.unit,
  });

  final DraftExercise exercise;
  final int? index;
  final BarSetup bar;
  final WeightUnit unit;

  @override
  Widget build(BuildContext context) {
    final i = index;
    final kg = i == null ? null : exercise.loadAt(i);
    return Reveal(
      child: i == null || kg == null ? null : _picture(context, i, kg),
    );
  }

  Widget _picture(BuildContext context, int i, double kg) {
    final text = CardText.of(context);
    final labels = setLabels(exercise.sets.map((s) => s.setType));
    final set = setSemantics(exercise.sets[i].setType, labels[i]);
    final next = i == exercise.nextOpen ? 'Next: ' : '';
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
    // The picture says the rest.
    final detail = switch (load) {
      _ when left != null => left,
      _ when load.perSide.isEmpty => plates,
      _ when bar.entry == PlateEntry.oneSide =>
        '${fmtWeight(total, unit)} ${unit.label} total',
      _ => weight,
    };
    return Semantics(
      container: true,
      label: ['$next$what', '${plateSide(bar)}: $plates', ?left].join('. '),
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          Space.lg,
          Space.xs,
          Space.lg,
          Space.sm,
        ),
        // The rows below move smoothly when the plates need another line.
        child: AnimatedSize(
          duration: Motion.of(context, Motion.medium),
          curve: Motion.curve,
          alignment: Alignment.topCenter,
          child: LayoutBuilder(
            builder: (context, box) => Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: Space.md,
              runSpacing: Space.xs,
              children: [
                Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('$next$set', style: text.caption),
                    Text(detail, style: text.item),
                    // Squeezed plates may be too narrow for their labels.
                    if (BarView.widthOf(context, load, oneEnd: bar.oneEnd) >
                        box.maxWidth)
                      Text(plates, style: text.caption),
                  ],
                ),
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
              ],
            ),
          ),
        ),
      ),
    );
  }
}
