import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../data/enums.dart';
import '../../domain/units.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../text_metrics.dart';
import 'chart_style.dart';

/// Weekly sets per muscle group against a target band.
class BalanceBars extends StatelessWidget {
  const BalanceBars({
    super.key,
    required this.sets,
    this.low = 10,
    this.high = 20,
  });

  /// Working sets per week.
  final Map<MuscleGroup, double> sets;
  final double low;
  final double high;

  /// Always listed. Other groups, including the legacy arms and legs, only
  /// show up when they have sets.
  static const _main = [
    MuscleGroup.chest,
    MuscleGroup.back,
    MuscleGroup.shoulders,
    MuscleGroup.biceps,
    MuscleGroup.triceps,
    MuscleGroup.core,
    MuscleGroup.quads,
    MuscleGroup.hamstrings,
    MuscleGroup.glutes,
    MuscleGroup.calves,
  ];

  @override
  Widget build(BuildContext context) {
    final text = CardText.of(context);
    final style = ChartStyle.of(context);
    final groups = [
      for (final g in MuscleGroup.values)
        if (_main.contains(g) || (sets[g] ?? 0) > 0) g,
    ];
    final top = math.max(high * 1.2, sets.values.fold(0.0, math.max));
    String shownOf(MuscleGroup g) =>
        fmtNum(((sets[g] ?? 0) * 10).roundToDouble() / 10);
    final labelW = textWidth(context, groups.map((g) => g.label), text.item);
    final valueW = textWidth(context, groups.map(shownOf), text.value);
    Widget rows({required bool stacked}) => Column(
      children: [
        for (final g in groups)
          Builder(
            builder: (context) {
              final v = sets[g] ?? 0;
              final shown = shownOf(g);
              final where = v < low
                  ? 'below target'
                  : v > high
                  ? 'above target'
                  : 'on target';
              final label = Text(g.label, style: text.item);
              final value = Text(
                shown,
                textAlign: TextAlign.end,
                style: text.value,
              );
              final bar = LayoutBuilder(
                builder: (context, c) {
                  final w = c.maxWidth;
                  return SizedBox(
                    height: Space.sm,
                    child: Stack(
                      children: [
                        Positioned.fill(child: _Pill(color: style.empty)),
                        Positioned(
                          left: w * low / top,
                          width: w * (high - low) / top,
                          top: 0,
                          bottom: 0,
                          child: ColoredBox(color: style.band),
                        ),
                        if (v > 0)
                          Positioned(
                            left: 0,
                            top: 0,
                            bottom: 0,
                            width: math.max(Space.sm, w * v / top),
                            child: _Pill(
                              color: v < low ? style.ramp[2] : style.line,
                            ),
                          ),
                        // Cut into the bar, so the target shows at any value.
                        for (final edge in [low, high])
                          Positioned(
                            left: w * edge / top - 1,
                            width: 2,
                            top: 0,
                            bottom: 0,
                            child: ColoredBox(color: style.surface),
                          ),
                      ],
                    ),
                  );
                },
              );
              return Semantics(
                container: true,
                label: '${g.label}: $shown sets a week, $where',
                child: ExcludeSemantics(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: Space.xs),
                    child: stacked
                        ? Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            spacing: Space.xs,
                            children: [
                              Row(
                                children: [
                                  Expanded(child: label),
                                  value,
                                ],
                              ),
                              bar,
                            ],
                          )
                        : Row(
                            spacing: Space.md,
                            children: [
                              SizedBox(width: labelW, child: label),
                              Expanded(child: bar),
                              SizedBox(width: valueW, child: value),
                            ],
                          ),
                  ),
                ),
              );
            },
          ),
      ],
    );
    // Labels get their own line where they would leave the bar too short.
    return LayoutBuilder(
      builder: (context, c) => rows(
        stacked: c.maxWidth - labelW - valueW - Space.md * 2 < c.maxWidth * 0.4,
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.color});
  final Color color;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(color: color, borderRadius: Radii.pill),
  );
}
