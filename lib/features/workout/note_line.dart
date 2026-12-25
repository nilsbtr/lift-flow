import 'package:material_ui/material_ui.dart';

import '../../theme/app_icons.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';

/// A note of this workout or of an exercise in it. Tap to edit.
class NoteLine extends StatelessWidget {
  const NoteLine(
    this.note, {
    super.key,
    required this.semanticsHint,
    this.onTap,
  });
  final String note;
  final String semanticsHint;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    hint: semanticsHint,
    child: InkWell(
      borderRadius: Radii.smAll,
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: kMinTap),
        child: Row(
          spacing: Space.xs,
          children: [
            AppIcon(
              AppIcons.note,
              size: IconSizes.xs,
              color: LiftColors.of(context).muted,
            ),
            Expanded(child: Text(note, style: CardText.of(context).support)),
          ],
        ),
      ),
    ),
  );
}
