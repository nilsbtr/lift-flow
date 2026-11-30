import 'package:material_ui/material_ui.dart';

import '../theme/app_icons.dart';
import '../theme/tokens.dart';

/// The buttons below the sets of an exercise, in a workout and in a template.
/// They move to a new line rather than wrap their text.
class SetActions extends StatelessWidget {
  const SetActions({
    super.key,
    required this.onAdd,
    this.onWarmup,
    this.showWarmup = true,
    this.warmupTooltip,
    this.trailing,
  });

  final VoidCallback? onAdd;
  final VoidCallback? onWarmup;
  final bool showWarmup;
  final String? warmupTooltip;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    Widget button(String label, VoidCallback? onPressed) => TextButton.icon(
      onPressed: onPressed,
      icon: const AppIcon(AppIcons.plus, size: IconSizes.sm),
      label: Text(label),
    );
    final warmup = button('Add warm-up', onWarmup);
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.xs, 0, Space.xs, Space.xs),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        children: [
          Wrap(
            children: [
              button('Add set', onAdd),
              if (showWarmup)
                warmupTooltip == null
                    ? warmup
                    : Tooltip(message: warmupTooltip!, child: warmup),
            ],
          ),
          ?trailing,
        ],
      ),
    );
  }
}
