import 'package:material_ui/material_ui.dart';

import '../domain/units.dart';
import '../theme/app_icons.dart';
import '../theme/app_theme.dart';
import '../theme/tokens.dart';
import 'text_metrics.dart';

/// A value between a minus and a plus button. A null callback is the end of
/// the range.
class ValueStepper extends StatelessWidget {
  const ValueStepper({
    super.key,
    required this.label,
    required this.value,
    required this.onLess,
    required this.onMore,
    required this.lessTooltip,
    required this.moreTooltip,
    this.muted = false,
    this.large = false,
  });

  /// The space around the icons in their buttons, see
  /// [ControlTile.controlInset].
  static const double inset = (kMinTap - IconSizes.md) / 2;

  /// What [value] is, for screen readers.
  final String label;
  final String value;
  final VoidCallback? onLess;
  final VoidCallback? onMore;
  final String lessTooltip;
  final String moreTooltip;

  /// Shows [value] as a default or as switched off.
  final bool muted;

  /// Where the stepper is all there is, as in a dialog.
  final bool large;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final style = large ? t.headlineSmall : t.titleMedium;
    return Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        IconButton(
          tooltip: lessTooltip,
          onPressed: onLess,
          icon: const AppIcon(AppIcons.minus),
        ),
        // Grows with the text, so the buttons stay put while stepping, but
        // never pushes them out.
        Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minWidth: (large ? 80 : 52) * textScaleOf(context),
              ),
              child: Semantics(
                container: true,
                liveRegion: true,
                label: label,
                value: value,
                excludeSemantics: true,
                child: Text(
                  value,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  softWrap: false,
                  style: style?.copyWith(
                    color: muted ? LiftColors.of(context).muted : null,
                  ),
                ),
              ),
            ),
          ),
        ),
        IconButton(
          tooltip: moreTooltip,
          onPressed: onMore,
          icon: const AppIcon(AppIcons.plus),
        ),
      ],
    );
  }
}

/// Steps a rest time in 15 seconds, from 15 seconds to 10 minutes.
class RestStepper extends StatelessWidget {
  const RestStepper({
    super.key,
    this.label = 'Rest',
    required this.seconds,
    required this.onChanged,
    this.muted = false,
    this.large = false,
  });

  static const _step = 15;
  static const _min = 15;
  static const _max = 600;

  final String label;
  final int seconds;
  final ValueChanged<int> onChanged;

  /// See [ValueStepper.muted] and [ValueStepper.large].
  final bool muted;
  final bool large;

  @override
  Widget build(BuildContext context) {
    VoidCallback step(int by) =>
        () => onChanged((seconds + by).clamp(_min, _max));
    return ValueStepper(
      label: label,
      value: fmtClock(seconds),
      lessTooltip: 'Less rest',
      moreTooltip: 'More rest',
      onLess: seconds > _min ? step(-_step) : null,
      onMore: seconds < _max ? step(_step) : null,
      muted: muted,
      large: large,
    );
  }
}
