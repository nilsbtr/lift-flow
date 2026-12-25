import 'package:material_ui/material_ui.dart';

import '../theme/app_icons.dart';
import '../theme/tokens.dart';

/// A quiet button in a column of text or fields. It is in line with them, so
/// the shape of a press reaches into the margin.
class LinkButton extends StatelessWidget {
  const LinkButton(this.label, {super.key, this.icon, required this.onPressed});
  final String label;
  final AppIconData? icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    widthFactor: 1,
    child: Transform.translate(
      offset: const Offset(-Space.md, 0),
      child: TextButton.icon(
        onPressed: onPressed,
        style: TextButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: Space.md),
          // A label shorter than the target starts at its edge.
          alignment: Alignment.centerLeft,
        ),
        icon: switch (icon) {
          final i? => AppIcon(i, size: IconSizes.sm),
          null => null,
        },
        label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
    ),
  );
}
