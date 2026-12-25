import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/stats.dart';
import '../../providers.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/charts/chart_card.dart';
import '../../widgets/charts/sparkline.dart';
import 'progress_providers.dart';

class TopLiftsCard extends ConsumerWidget {
  const TopLiftsCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lifts = ref.watch(topLiftsProvider);
    final unit = ref.watch(settingsProvider.select((s) => s.weightUnit));
    if (lifts == null || lifts.isEmpty) return const SizedBox.shrink();
    final text = CardText.of(context);

    return Padding(
      padding: const EdgeInsets.only(bottom: Space.md),
      child: ChartCard(
        title: 'Top lifts',
        caption: 'Last 6 months',
        child: Column(
          children: [
            for (final l in lifts)
              InkWell(
                borderRadius: Radii.mdAll,
                onTap: () => context.go('/progress/exercise/${l.exercise.id}'),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: kMinTap),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: Space.xs),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(l.exercise.name, style: text.item),
                              Text(l.metric.label, style: text.caption),
                            ],
                          ),
                        ),
                        if (l.series.length > 1) ...[
                          const SizedBox(width: Space.md),
                          Sparkline([for (final p in l.series) p.value]),
                        ],
                        const SizedBox(width: Space.md),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              fmtMetric(
                                l.metric,
                                l.series.last.value,
                                unit,
                                mode: l.exercise.loadMode,
                              ),
                              style: text.value,
                            ),
                            if (l.series.length > 1)
                              Text(
                                fmtMetricDelta(
                                  l.metric,
                                  l.series.last.value - l.series.first.value,
                                  unit,
                                  mode: l.exercise.loadMode,
                                ),
                                style: text.caption,
                              ),
                          ],
                        ),
                      ],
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
