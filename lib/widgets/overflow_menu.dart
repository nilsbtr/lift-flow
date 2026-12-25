import 'package:material_ui/material_ui.dart';

import '../theme/app_icons.dart';
import '../theme/app_theme.dart';

/// One line of an [OverflowMenu]. A [danger] line is red and comes last.
class MenuAction {
  const MenuAction(this.label, this.onTap, {this.danger = false});
  final String label;
  final VoidCallback onTap;
  final bool danger;
}

/// The ⋮ button of an app bar or a card. [tooltip] names what the options are
/// for, e.g. "Workout options".
class OverflowMenu extends StatelessWidget {
  const OverflowMenu({
    super.key,
    required this.tooltip,
    required this.actions,
    this.onCard = false,
  });
  final String tooltip;
  final List<MenuAction> actions;

  /// Steps back behind the title of a card.
  final bool onCard;

  @override
  Widget build(BuildContext context) => PopupMenuButton<VoidCallback>(
    tooltip: tooltip,
    icon: AppIcon(
      AppIcons.more,
      color: onCard ? LiftColors.of(context).muted : null,
    ),
    onSelected: (run) => run(),
    itemBuilder: (context) => [
      for (final a in actions)
        PopupMenuItem(
          value: a.onTap,
          // Built in the menu, so it follows a theme that changes meanwhile.
          child: Builder(
            builder: (context) => Text(
              a.label,
              style: a.danger
                  ? TextStyle(color: Theme.of(context).colorScheme.error)
                  : null,
            ),
          ),
        ),
    ],
  );
}
