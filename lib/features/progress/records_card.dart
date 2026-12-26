import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/database.dart';
import '../../domain/dates.dart';
import '../../domain/equipment.dart';
import '../../domain/records.dart';
import '../../domain/stats.dart';
import '../../domain/units.dart';
import '../../providers.dart';
import '../../theme/app_icons.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/charts/chart_card.dart';
import '../../widgets/common.dart';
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

    Widget row(PrEvent ev) {
      final e = byId[ev.exerciseId]!;
      final kind = _headline(e, ev.values);
      final value = fmtMetric(
        _metricOf(kind),
        ev.values[kind]!,
        unit,
        distance: e.distanceIn(unit),
      );
      final more = ev.values.length - 1;
      return MetricRow(
        leading: AppIcon(
          AppIcons.trophySolid,
          size: IconSizes.sm,
          color: LiftColors.of(context).record,
        ),
        title: e.name,
        caption:
            '${kind.label} ${metaLine([value, if (more > 0) '+$more more'])}',
        valueCaption: fmtRecentDate(ev.date),
        onTap: () => context.go('/progress/exercise/${ev.exerciseId}'),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: Space.md),
      child: ChartCard(
        title: 'Records',
        caption: 'Latest personal record per exercise',
        flush: true,
        child: Column(children: [for (final ev in latest) row(ev)]),
      ),
    );
  }
}
