import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import '../theme/tokens.dart';

/// Title of a card with the lines below it.
class CardHeading extends StatelessWidget {
  const CardHeading(
    this.title, {
    super.key,
    this.support,
    this.supportLines,
    this.caption,
  });
  final String title;
  final String? support;

  /// Cuts [support] off after this many lines.
  final int? supportLines;
  final String? caption;

  @override
  Widget build(BuildContext context) {
    final text = CardText.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 2,
      children: [
        Text(title, style: text.title),
        if (support case final s?)
          Text(
            s,
            style: text.support,
            maxLines: supportLines,
            overflow: supportLines == null ? null : TextOverflow.ellipsis,
          ),
        if (caption case final c?) Text(c, style: text.caption),
      ],
    );
  }
}

/// A number with what it means below.
class StatText extends StatelessWidget {
  const StatText(this.value, {super.key, this.label, this.centered = false});
  final String value;
  final String? label;
  final bool centered;

  @override
  Widget build(BuildContext context) {
    final text = CardText.of(context);
    final align = centered ? TextAlign.center : null;
    return Column(
      crossAxisAlignment: centered
          ? CrossAxisAlignment.center
          : CrossAxisAlignment.start,
      children: [
        Text(value, style: text.stat, textAlign: align),
        if (label case final l?)
          Text(l, style: text.caption, textAlign: align),
      ],
    );
  }
}

/// [StatText] on a tile of its own, for a wrapping row of stats.
class StatTile extends StatelessWidget {
  const StatTile(
    this.value, {
    super.key,
    required this.label,
    this.minWidth = 100,
  });
  final String value;
  final String label;
  final double minWidth;

  @override
  Widget build(BuildContext context) => Container(
    constraints: BoxConstraints(minWidth: minWidth),
    padding: const EdgeInsets.all(Space.md),
    decoration: BoxDecoration(
      color: LiftColors.of(context).raised,
      borderRadius: Radii.mdAll,
    ),
    child: StatText(value, label: label),
  );
}

/// Joins two exercise cards of a superset. Goes between them, without a gap.
class SupersetLink extends StatelessWidget {
  const SupersetLink({super.key});

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: Container(
      margin: const EdgeInsets.only(left: Space.xl),
      width: 2,
      height: Space.md,
      color: Theme.of(context).colorScheme.primary,
    ),
  );
}

/// Flat surface card with outline and optional tap.
class FlatCard extends StatelessWidget {
  const FlatCard({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.padding = defaultPadding,
    this.color,
  });

  /// Less at the top and bottom, where the line height adds space of its own,
  /// so text looks evenly inset.
  static const defaultPadding = EdgeInsets.symmetric(
    horizontal: Space.lg,
    vertical: Space.md,
  );

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final EdgeInsetsGeometry padding;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: color ?? scheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: Radii.mdAll,
        side: BorderSide(color: scheme.outline),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}
