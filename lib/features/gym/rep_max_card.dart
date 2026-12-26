import 'package:material_ui/material_ui.dart';

import '../../data/database.dart';
import '../../domain/dates.dart';
import '../../domain/records.dart';
import '../../domain/units.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/charts/chart_card.dart';
import '../../widgets/text_metrics.dart';

/// Best load at each rep count the exercise has been done for.
class RepMaxCard extends StatelessWidget {
  const RepMaxCard({
    super.key,
    required this.exercise,
    required this.rows,
    required this.unit,
  });
  final Exercise exercise;
  final List<RepMax> rows;
  final WeightUnit unit;

  @override
  Widget build(BuildContext context) {
    final text = CardText.of(context);
    final weights = exercise.trackingType == TrackingType.weights;

    // Large text leaves no room for the date beside the load.
    final stacked = textScaleOf(context) > 1.3;

    String load(double kg) {
      final v = fmtLoad(
        type: exercise.trackingType,
        mode: exercise.loadMode,
        loadKg: kg,
        unit: unit,
      );
      return weights || kg != 0 ? '$v ${unit.label}' : v;
    }

    Widget row(
      String reps,
      String best,
      String when, {
      TextStyle? item,
      TextStyle? value,
      TextStyle? caption,
    }) => ConstrainedBox(
      constraints: const BoxConstraints(minHeight: kCompactTap),
      child: Row(
        spacing: Space.sm,
        children: [
          Expanded(flex: 2, child: Text(reps, style: item ?? text.label)),
          Expanded(
            flex: stacked ? 6 : 3,
            child: stacked && caption != null
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(best, style: value),
                      Text(when, style: caption),
                      const SizedBox(height: Space.sm),
                    ],
                  )
                : Text(best, style: value ?? text.label),
          ),
          if (!stacked)
            Expanded(
              flex: 3,
              child: Text(
                when,
                style: caption ?? text.label,
                textAlign: TextAlign.end,
              ),
            ),
        ],
      ),
    );

    return ChartCard(
      title: 'Rep maxes',
      caption: 'Best ${weights ? 'weight' : 'load'} for an exact rep count.',
      child: Column(
        children: [
          row('REPS', weights ? 'WEIGHT' : 'LOAD', 'DATE'),
          for (final r in rows)
            row(
              '${r.reps}',
              noBreak(load(r.loadKg)),
              noBreak(fmtRecentDate(r.date)),
              item: text.item,
              value: text.value,
              caption: text.caption,
            ),
        ],
      ),
    );
  }
}
