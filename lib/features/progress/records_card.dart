import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/database.dart';
import '../../domain/dates.dart';
import '../../domain/records.dart';
import '../../domain/stats.dart';
import '../../providers.dart';
import '../../theme/app_icons.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/charts/chart_card.dart';
import 'progress_providers.dart';

class RecordsCard extends ConsumerWidget {
  const RecordsCard({super.key});

  static const _count = 5;

  static TrendMetric _metricOf(PrKind k) => switch (k) {
    PrKind.heaviest => TrendMetric.heaviest,
    PrKind.e1rm => TrendMetric.e1rm,
    PrKind.bestLoad => TrendMetric.bestLoad,
    PrKind.mostReps => TrendMetric.reps,
    PrKind.longestTime => TrendMetric.time,
    PrKind.longestDistance => TrendMetric.distance,
    PrKind.bestPace => TrendMetric.pace,
  };

  /// The record kind to headline for an exercise, by its usual metrics.
  static PrKind _headline(Exercise e, Map<PrKind, double> v) {
    for (final m in metricsFor(e.trackingType, e.loadMode)) {
      for (final k in v.keys) {
        if (_metricOf(k) == m) return k;
      }
    }
    return v.keys.first;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final events = ref.watch(prHistoryProvider).value;
    final exercises = ref.watch(exercisesProvider).value;
    final unit = ref.watch(settingsProvider.select((s) => s.weightUnit));
    if (events == null || exercises == null) return const SizedBox.shrink();
    final byId = {for (final e in exercises) e.id: e};
    // Newest first, one row per exercise.
    final seen = <int>{};
    final latest = [
      for (final ev in events)
        if (byId.containsKey(ev.exerciseId) && seen.add(ev.exerciseId)) ev,
    ].take(_count).toList();
    if (latest.isEmpty) return const SizedBox.shrink();
    final text = CardText.of(context);
    final lift = LiftColors.of(context);

    return Padding(
      padding: const EdgeInsets.only(bottom: Space.md),
      child: ChartCard(
        title: 'Records',
        caption: 'Latest personal record per exercise',
        child: Column(
          children: [
            for (final ev in latest)
              InkWell(
                borderRadius: Radii.mdAll,
                onTap: () => context.go('/progress/exercise/${ev.exerciseId}'),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: kMinTap),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: Space.xs),
                    child: Builder(
                      builder: (context) {
                        final e = byId[ev.exerciseId]!;
                        final kind = _headline(e, ev.values);
                        final more = ev.values.length - 1;
                        return Row(
                          children: [
                            AppIcon(
                              AppIcons.trophySolid,
                              size: IconSizes.sm,
                              color: lift.record,
                            ),
                            const SizedBox(width: Space.md),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(e.name, style: text.item),
                                  Text(
                                    '${kind.label} '
                                    '${fmtMetric(_metricOf(kind), ev.values[kind]!, unit, mode: e.loadMode)}'
                                    '${more > 0 ? ' · +$more more' : ''}',
                                    style: text.caption,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: Space.md),
                            Text(
                              fmtRecentDate(ev.date),
                              style: text.caption,
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
