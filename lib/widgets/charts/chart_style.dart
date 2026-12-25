import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';

/// Colors and text shared by every chart.
@immutable
class ChartStyle {
  const ChartStyle({
    required this.line,
    required this.weak,
    required this.grid,
    required this.guide,
    required this.surface,
    required this.record,
    required this.goal,
    required this.muted,
    required this.empty,
    required this.band,
    required this.label,
    required this.tooltip,
    required this.tooltipColor,
    required this.ramp,
    required this.shares,
  });

  factory ChartStyle.of(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final lift = LiftColors.of(context);
    final t = theme.textTheme;
    Color tone(double a) =>
        Color.alphaBlend(scheme.primary.withValues(alpha: a), scheme.surface);
    return ChartStyle(
      line: scheme.primary,
      weak: tone(0.5),
      grid: scheme.outline.withValues(alpha: 0.6),
      guide: lift.muted.withValues(alpha: 0.6),
      surface: scheme.surface,
      record: lift.record,
      goal: lift.done,
      muted: lift.muted,
      empty: lift.raised,
      band: Color.alphaBlend(lift.muted.withValues(alpha: 0.18), lift.raised),
      label: t.labelSmall!.copyWith(
        color: lift.muted,
        letterSpacing: 0,
        fontFeatures: Fonts.tabular,
      ),
      tooltip: t.labelMedium!.copyWith(
        color: scheme.onInverseSurface,
        letterSpacing: 0,
      ),
      tooltipColor: scheme.inverseSurface,
      // The first step has to stand out from a day without training.
      ramp: [lift.raised, tone(0.45), tone(0.62), tone(0.8), scheme.primary],
      shares: [
        scheme.primary,
        tone(0.72),
        tone(0.5),
        tone(0.34),
        lift.muted.withValues(alpha: 0.4),
      ],
    );
  }

  final Color line;

  /// For a value below its target.
  final Color weak;
  final Color grid;

  /// Scrub guide line.
  final Color guide;

  /// Card background, used to punch out dots.
  final Color surface;
  final Color record;
  final Color goal;
  final Color muted;

  /// Placeholder fill for empty bars and rest days.
  final Color empty;

  /// The part of [empty] to aim for.
  final Color band;
  final TextStyle label;
  final TextStyle tooltip;
  final Color tooltipColor;

  /// Tonal steps from empty (0) to full (4).
  final List<Color> ramp;

  /// The parts of a whole, largest first; the last stands for all the rest.
  /// Status colors stay out of it, as no share is better than another.
  final List<Color> shares;

  @override
  bool operator ==(Object other) =>
      other is ChartStyle &&
      other.line == line &&
      other.grid == grid &&
      other.surface == surface &&
      other.record == record &&
      other.label == label;

  @override
  int get hashCode => Object.hash(line, grid, surface, record, label);
}

/// One semantics node that describes the whole chart in words.
class ChartSemantics extends StatelessWidget {
  const ChartSemantics({
    super.key,
    required this.label,
    this.points = 0,
    this.at = 0,
    this.describe,
    this.onStep,
    this.onOpen,
    required this.child,
  });

  final String label;

  /// How many points there are to go through, oldest first, and the one it is
  /// [at]. [describe] says what a point is and [onStep] goes to it.
  final int points;
  final int at;
  final String Function(int)? describe;
  final ValueChanged<int>? onStep;

  /// Opens the point it is [at].
  final VoidCallback? onOpen;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final step = points == 0 || describe == null ? null : onStep;
    String? say(int i) =>
        step == null || i < 0 || i >= points ? null : describe!(i);
    return Semantics(
      container: true,
      label: label,
      value: say(at),
      increasedValue: say(at + 1),
      decreasedValue: say(at - 1),
      onIncrease: say(at + 1) == null ? null : () => step!(at + 1),
      onDecrease: say(at - 1) == null ? null : () => step!(at - 1),
      onTap: onOpen,
      child: ExcludeSemantics(child: RepaintBoundary(child: child)),
    );
  }
}
