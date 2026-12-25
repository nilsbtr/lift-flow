import 'package:material_ui/material_ui.dart';

import '../domain/records.dart';
import '../domain/supersets.dart';
import '../domain/units.dart';
import '../theme/app_icons.dart';
import '../theme/app_theme.dart';
import '../theme/tokens.dart';

/// Small flat badge.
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
        // Opaque, so the text is as legible on a selected card.
        color: Color.alphaBlend(
          color.withValues(alpha: 0.14),
          Theme.of(context).colorScheme.surface,
        ),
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

/// A record that was set, e.g. "Heaviest".
class RecordTag extends StatelessWidget {
  const RecordTag(this.kind, {super.key});
  final PrKind kind;

  @override
  Widget build(BuildContext context) => Tag(
    kind.label,
    color: LiftColors.of(context).record,
    icon: AppIcons.trophySolid,
  );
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

/// The place of an exercise in its superset, e.g. "Superset · 1 of 2".
class SupersetTag extends StatelessWidget {
  const SupersetTag(this.span, {super.key});
  final ({int index, int count}) span;

  @override
  Widget build(BuildContext context) => Tag(
    '${supersetLabel(span.count)} · ${span.index + 1} of ${span.count}',
    color: Theme.of(context).colorScheme.primary,
  );
}
