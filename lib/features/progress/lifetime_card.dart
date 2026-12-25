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

class LifetimeCard extends ConsumerWidget {
  const LifetimeCard(this.history, {super.key});
  final List<Workout> history;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unit = ref.watch(settingsProvider.select((s) => s.weightUnit));
    final stats = periodStats(history);
    return Padding(
      padding: const EdgeInsets.only(bottom: Space.md),
      child: ChartCard(
        title: 'Lifetime',
        action: CardLink(
          'Year in review',
          onPressed: () =>
              showAppSheet<void>(context, (_) => _YearSheet(history)),
        ),
        child: _StatGrid(_periodRows(stats, unit)),
      ),
    );
  }
}

List<(String, String)> _periodRows(PeriodStats s, WeightUnit unit) => [
  (fmtCompact(s.workouts.toDouble()), 'Workouts'),
  (fmtCompact(s.sets.toDouble()), 'Sets'),
  ('${fmtCompact(kgToUnit(s.volumeKg, unit))} ${unit.label}', 'Volume'),
  (_hours(s.time), 'Time'),
];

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

class _YearSheet extends ConsumerStatefulWidget {
  const _YearSheet(this.history);
  final List<Workout> history;

  @override
  ConsumerState<_YearSheet> createState() => _YearSheetState();
}

class _YearSheetState extends ConsumerState<_YearSheet> {
  int? _year;

  @override
  Widget build(BuildContext context) {
    final years = workoutYears(widget.history);
    final year = _year ?? years.firstOrNull ?? DateTime.now().year;
    final unit = ref.watch(settingsProvider.select((s) => s.weightUnit));
    // Counted like in the history.
    final content = ref.watch(workoutContentProvider).value;
    final records = content == null
        ? null
        : [
            for (final w in widget.history)
              if (w.startedAt.year == year) content[w.id]?.records ?? 0,
          ].sum;
    final stats = periodStats(widget.history, year: year);
    return AppSheet(
      title: 'Year in review',
      message: years.length > 1 ? null : '$year',
      inset: true,
      children: [
        if (years.length > 1)
          ChipChoice(
            values: years,
            selected: year,
            label: (y) => '$y',
            onSelected: (y) => setState(() => _year = y),
          ),
        const SizedBox(height: Space.sm),
        _StatGrid([
          ..._periodRows(stats, unit),
          ('${stats.days}', 'Training days'),
          ('${records ?? '–'}', 'Records'),
        ]),
      ],
    );
  }
}
