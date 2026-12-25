import 'package:material_ui/material_ui.dart';

import '../theme/app_icons.dart';
import '../theme/tokens.dart';

/// A quiet button in a column of text or fields. Its icon is in line with
/// them, so the shape of a press reaches into the margin.
class LinkButton extends StatelessWidget {
  const LinkButton(
    this.label, {
    super.key,
    required this.icon,
    required this.onPressed,
  });
  final String label;
  final AppIconData icon;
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
        ),
        icon: AppIcon(icon, size: IconSizes.sm),
        label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
    ),
  );
}
