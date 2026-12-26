import 'package:collection/collection.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/database.dart';
import '../../domain/stats.dart';
import '../../domain/units.dart';
import '../../providers.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/charts/chart_card.dart';
import '../../widgets/common.dart';
import '../../widgets/text_metrics.dart';

String _hours(Duration d) => d.inHours >= 1 ? '${d.inHours} h' : fmtDuration(d);

/// What all workouts add up to, or those of one year.
class TotalsCard extends ConsumerStatefulWidget {
  const TotalsCard(this.history, {super.key});
  final List<Workout> history;

  @override
  ConsumerState<TotalsCard> createState() => _TotalsCardState();
}

class _TotalsCardState extends ConsumerState<TotalsCard> {
  /// Null for all time.
  int? _year;

  @override
  Widget build(BuildContext context) {
    final years = workoutYears(widget.history);
    // Its last workout may be gone.
    final year = years.contains(_year) ? _year : null;
    final unit = ref.watch(settingsProvider.select((s) => s.weightUnit));
    // Counted like in the history.
    final content = ref.watch(workoutContentProvider).value;
    final records = content == null
        ? null
        : [
            for (final w in widget.history)
              if (year == null || w.startedAt.year == year)
                content[w.id]?.records ?? 0,
          ].sum;
    final s = periodStats(widget.history, year: year);
    return Padding(
      padding: const EdgeInsets.only(bottom: Space.md),
      child: ChartCard(
        title: 'Totals',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _StatGrid([
              (fmtCompact(s.workouts.toDouble()), 'Workouts'),
              (fmtCompact(s.sets.toDouble()), 'Sets'),
              (
                '${fmtCompact(kgToUnit(s.volumeKg, unit))} ${unit.label}',
                'Volume',
              ),
              (_hours(s.time), 'Time'),
              ('${s.days}', 'Training days'),
              ('${records ?? '–'}', 'Records'),
            ]),
            // In the first year both are the same.
            if (years.length > 1) ...[
              const SizedBox(height: Space.md),
              ChipChoice<int?>(
                values: [null, ...years],
                selected: year,
                label: (y) => y == null ? 'All time' : '$y',
                onSelected: (y) => setState(() => _year = y),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Value and label pairs in two columns, or one below the other where a value
/// needs the room.
class _StatGrid extends StatelessWidget {
  const _StatGrid(this.stats);
  final List<(String, String)> stats;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final widest = textWidth(
        context,
        stats.map((s) => s.$1),
        CardText.of(context).stat,
      );
      final columns = 2 * widest + Space.md <= box.maxWidth ? 2 : 1;
      return Column(
        spacing: Space.md,
        children: [
          for (final row in stats.slices(columns))
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: Space.md,
              children: [
                for (final (value, label) in row)
                  Expanded(child: StatText(value, label: label)),
                if (row.length < columns) const Spacer(),
              ],
            ),
        ],
      );
    },
  );
}
