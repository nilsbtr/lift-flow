import 'package:material_ui/material_ui.dart';

import '../data/database.dart';
import '../domain/set_plan.dart';
import '../domain/units.dart';
import '../theme/app_theme.dart';
import '../theme/tokens.dart';
import 'set_list.dart';
import 'set_type.dart';

/// The planned sets of one exercise, one line per run of equal sets. It reads
/// like a [SetList]: the labels of the run, e.g. "1–3", the target, and how
/// many sets of which type at the end.
class PlanList extends StatelessWidget {
  const PlanList({
    super.key,
    required this.exercise,
    required this.sets,
    required this.unit,
  });

  final Exercise exercise;
  final List<SetPlan> sets;
  final WeightUnit unit;

  @override
  Widget build(BuildContext context) {
    final text = CardText.of(context);
    final labels = setLabels(sets.map((s) => s.type));

    Widget line(({int start, int end}) run) {
      final p = sets[run.start];
      final n = run.end - run.start;
      final target = fmtPlan(p, exercise, unit);
      final typed = p.type != SetType.normal;
      final (first, last) = (labels[run.start], labels[run.end - 1]);
      final side = [
        if (typed && n > 1) '$n $kTimes ${p.type.label}',
        if (typed && n == 1) p.type.label,
        if (!typed && n > 1) '$n sets',
      ].join();
      return Semantics(
        label: [
          if (typed) p.type.label,
          if (n == 1) '1 set' else '$n sets',
          target.isEmpty ? 'no target' : target,
        ].join(', '),
        excludeSemantics: true,
        child: Row(
          children: [
            SetPill(first == last ? first : '$first–$last', type: p.type),
            const SizedBox(width: Space.md),
            Expanded(
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: Space.sm,
                children: [
                  target.isEmpty
                      ? Text('No target', style: text.support)
                      : Text(
                          target,
                          // Warm-ups step back, as in a SetList.
                          style: p.type.isWarmup
                              ? text.item.copyWith(color: text.support.color)
                              : text.item,
                        ),
                  if (side.isNotEmpty) Text(side, style: text.caption),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.xs,
      children: [for (final run in planRuns(sets)) line(run)],
    );
  }
}
