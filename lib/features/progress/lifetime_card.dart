import 'package:collection/collection.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/database.dart';
import '../../domain/stats.dart';
import '../../domain/units.dart';
import '../../providers.dart';
import '../../theme/tokens.dart';
import '../../widgets/charts/chart_card.dart';
import '../../widgets/common.dart';
import 'progress_providers.dart';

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
        action: TextButton(
          onPressed: () =>
              showAppSheet<void>(context, (_) => _YearSheet(history)),
          child: const Text('Year in review'),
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

/// Value and label pairs in two columns.
class _StatGrid extends StatelessWidget {
  const _StatGrid(this.stats);
  final List<(String, String)> stats;

  @override
  Widget build(BuildContext context) {
    Widget cell((String, String)? s) => Expanded(
      child: s == null
          ? const SizedBox.shrink()
          : StatText(s.$1, label: s.$2),
    );
    return Column(
      spacing: Space.md,
      children: [
        for (var i = 0; i < stats.length; i += 2)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              cell(stats[i]),
              cell(i + 1 < stats.length ? stats[i + 1] : null),
            ],
          ),
      ],
    );
  }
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
    final records = ref.watch(prHistoryProvider).value;
    final stats = periodStats(widget.history, year: year);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Year in review', style: Theme.of(context).textTheme.titleLarge),
          if (years.length > 1) ...[
            const SizedBox(height: Space.md),
            ChipChoice(
              values: years,
              selected: year,
              label: (y) => '$y',
              onSelected: (y) => setState(() => _year = y),
            ),
          ],
          const SizedBox(height: Space.lg),
          _StatGrid([
            ..._periodRows(stats, unit),
            ('${stats.days}', 'Training days'),
            (
              records == null
                  ? '–'
                  : '${records.where((r) => r.date.year == year).length}',
              'Records',
            ),
          ]),
        ],
      ),
    );
  }
}
