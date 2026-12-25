import 'package:collection/collection.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/database.dart';
import '../../domain/dates.dart';
import '../../domain/stats.dart';
import '../../domain/units.dart';
import '../../providers.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/bodyweight_dialog.dart';
import '../../widgets/charts/chart_card.dart';
import '../../widgets/charts/trend_chart.dart';
import '../../widgets/common.dart';
import 'bodyweight_entries_sheet.dart';

class BodyweightCard extends ConsumerWidget {
  const BodyweightCard(this.entries, {super.key});

  /// Oldest first.
  final List<BodyweightEntry> entries;

  Future<void> _log(BuildContext context, WidgetRef ref) async {
    final settings = ref.read(settingsProvider);
    final w = await askBodyweight(
      context,
      unit: settings.weightUnit,
      initialKg: settings.bodyweightKg,
      taken: {for (final e in entries) e.date},
    );
    if (w != null) {
      await ref
          .read(settingsProvider.notifier)
          .logBodyweight(w.kg, date: w.date);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unit = ref.watch(settingsProvider.select((s) => s.weightUnit));
    final text = CardText.of(context);
    String kg(double v) => '${fmtWeight(v, unit)} ${unit.label}';
    final last = entries.lastOrNull;
    final avgs = bodyweightAverages(entries);

    return ChartCard(
      title: 'Body weight',
      action: TextButton(
        onPressed: () => _log(context, ref),
        child: const Text('Log'),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (last == null)
            Text(
              'Log your weight to see how it changes.',
              style: text.support,
            )
          else
            StatText(
              kg(last.kg),
              label: entries.length < 2
                  ? fmtDay(last.date)
                  : '${fmtDelta(kgToUnit(avgs.last - avgs.first, unit))} '
                        '${unit.label} since ${fmtShortDate(entries.first.date)}'
                        ' · 7-day avg',
            ),
          if (entries.length >= 2) ...[
            const SizedBox(height: Space.md),
            TrendChart(
              points: [
                for (final e in entries)
                  TrendPoint(e.date, kgToUnit(e.kg, unit)),
              ],
              showRecords: false,
              average: [for (final a in avgs) kgToUnit(a, unit)],
              tooltip: (i) =>
                  '${kg(entries[i].kg)}\n7-day avg ${kg(avgs[i])}\n'
                  '${fmtShortDate(entries[i].date)}',
              semanticLabel:
                  'Body weight, ${entries.length} entries. Latest ${kg(last!.kg)}, '
                  '7-day average ${kg(avgs.last)}.',
            ),
            Padding(
              padding: const EdgeInsets.only(top: Space.sm),
              child: Text(
                'Dots are weigh-ins. The line is the 7-day average.',
                style: text.caption,
              ),
            ),
          ],
          if (entries.isNotEmpty)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () => showAppSheet<void>(
                  context,
                  (_) => const BodyweightEntriesSheet(),
                ),
                child: Text('All entries (${entries.length})'),
              ),
            ),
        ],
      ),
    );
  }
}
