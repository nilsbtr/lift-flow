import 'package:material_ui/material_ui.dart';

import '../domain/units.dart';
import '../theme/app_icons.dart';
import '../theme/app_theme.dart';
import '../theme/tokens.dart';

/// Small flat badge, e.g. for PRs.
class Tag extends StatelessWidget {
  const Tag(this.label, {super.key, required this.color, this.icon});
  final String label;
  final Color color;
  final AppIconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: Space.sm, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: Radii.pill,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            AppIcon(icon!, size: IconSizes.xs, color: color),
            const SizedBox(width: Space.xs),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: CardText.of(context).tag.copyWith(color: color),
            ),
          ),
        ],
      ),
    );
  }
}

/// Trophy badge with the number of records a workout set.
class RecordsTag extends StatelessWidget {
  const RecordsTag(this.count, {super.key});
  final int count;

  @override
  Widget build(BuildContext context) => Semantics(
    label: fmtCount(count, 'record'),
    excludeSemantics: true,
    child: Tag(
      '$count',
      color: LiftColors.of(context).record,
      icon: AppIcons.trophySolid,
    ),
  );
}
