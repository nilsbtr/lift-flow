import 'package:collection/collection.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/enums.dart';
import '../../domain/units.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import 'chart_style.dart';

/// Share of working sets per muscle group, largest first, with a legend. The
/// smallest are summed up where there are more than the colors can tell apart.
class SplitBar extends StatelessWidget {
  const SplitBar({super.key, required this.split});

  /// Sets per group. Secondary muscles add fractions.
  final Map<MuscleGroup, double> split;

  @override
  Widget build(BuildContext context) {
    final text = CardText.of(context);
    final scheme = Theme.of(context).colorScheme;
    final colors = ChartStyle.of(context).shares;
    final groups = [
      for (final e in split.entries.sortedBy<num>((e) => -e.value))
        if (e.value > 0) (label: e.key.label, sets: e.value),
    ];
    if (groups.isEmpty) return const SizedBox.shrink();
    final single = groups.length <= colors.length
        ? groups.length
        : colors.length - 1;
    final parts = [
      for (final (i, g) in groups.take(single).indexed)
        (label: g.label, sets: g.sets, color: colors[i]),
      if (groups.length > single)
        (
          label: 'Other',
          sets: groups.skip(single).map((g) => g.sets).sum,
          color: colors.last,
        ),
    ];
    return Semantics(
      container: true,
      label: [for (final g in groups) '${g.label} ${fmtNum(g.sets)} sets']
          .join(', '),
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: Radii.pill,
              child: SizedBox(
                height: Space.sm + Space.xs,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 2,
                  children: [
                    for (final p in parts)
                      Expanded(
                        flex: (p.sets * 2).round(),
                        child: ColoredBox(color: p.color),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: Space.sm),
            Wrap(
              spacing: Space.md,
              runSpacing: Space.xs,
              children: [
                for (final p in parts)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: Space.xs,
                    children: [
                      Container(
                        width: Space.sm,
                        height: Space.sm,
                        decoration: BoxDecoration(
                          color: p.color,
                          shape: BoxShape.circle,
                        ),
                      ),
                      Text(
                        p.label,
                        style: text.caption.copyWith(color: scheme.onSurface),
                      ),
                      Text(fmtNum(p.sets), style: text.caption),
                    ],
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
