import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/equipment.dart';
import '../../domain/stats.dart';
import '../../providers.dart';
import '../../theme/tokens.dart';
import '../../widgets/charts/chart_card.dart';
import '../../widgets/charts/sparkline.dart';
import '../../widgets/common.dart';
import 'progress_providers.dart';

class TopLiftsCard extends ConsumerWidget {
  const TopLiftsCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lifts = ref.watch(topLiftsProvider);
    final unit = ref.watch(settingsProvider.select((s) => s.weightUnit));
    if (lifts == null || lifts.isEmpty) return const SizedBox.shrink();

    Widget row(TopLift l) {
      final distance = l.exercise.distanceIn(unit);
      final last = l.series.last.value;
      final change = last - l.series.first.value;
      return MetricRow(
        title: l.exercise.name,
        caption: l.metric.label,
        chart: l.series.length > 1
            ? Sparkline([for (final p in l.series) p.value])
            : null,
        value: fmtMetric(l.metric, last, unit, distance: distance),
        valueCaption: change.abs() < 1e-6
            ? null
            : fmtMetricDelta(l.metric, change, unit, distance: distance),
        onTap: () => context.go('/progress/exercise/${l.exercise.id}'),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: Space.md),
      child: ChartCard(
        title: 'Top lifts',
        caption: 'Last 6 months',
        flush: true,
        child: Column(children: [for (final l in lifts) row(l)]),
      ),
    );
  }
}
