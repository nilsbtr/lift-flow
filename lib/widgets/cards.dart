import 'dart:math' as math;

import 'package:collection/collection.dart';
import 'package:material_ui/material_ui.dart';

import '../domain/units.dart';
import '../theme/app_theme.dart';
import '../theme/tokens.dart';
import 'text_metrics.dart';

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
        if (label case final l?) Text(l, style: text.caption, textAlign: align),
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

/// [StatTile]s in rows that fill the page. As many share a row as fit without
/// breaking a number, at the same width where that is possible.
class StatTiles extends StatelessWidget {
  const StatTiles(this.stats, {super.key});

  /// Value and label of each tile.
  final List<(String, String)> stats;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final width = [
        for (final (value, label) in stats) _width(context, value, label),
      ];
      bool fits(Iterable<double> row) =>
          row.sum + (row.length - 1) * Space.sm <= box.maxWidth;
      var perRow = stats.length;
      while (perRow > 1 && !width.slices(perRow).every(fits)) {
        perRow--;
      }
      return Column(
        spacing: Space.sm,
        children: [
          for (final row in [
            for (var i = 0; i < stats.length; i++) i,
          ].slices(perRow))
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: Space.sm,
                children: [
                  for (final i in row)
                    Expanded(
                      flex:
                          fits([
                            for (final _ in row)
                              row.map((i) => width[i]).reduce(math.max),
                          ])
                          ? 1
                          : width[i].ceil(),
                      child: StatTile(
                        stats[i].$1,
                        label: stats[i].$2,
                        minWidth: 0,
                      ),
                    ),
                ],
              ),
            ),
        ],
      );
    },
  );

  /// The width a tile needs to keep its value and label on one line.
  static double _width(BuildContext context, String value, String label) {
    final text = CardText.of(context);
    return math.max(
          textWidth(context, [value], text.stat),
          textWidth(context, [label], text.caption),
        ) +
        2 * Space.md;
  }
}

/// A row of a card that opens something. Its ink reaches the edges of the
/// card, so the card must not pad it.
class CardRow extends StatelessWidget {
  const CardRow({super.key, required this.onTap, required this.child});
  final VoidCallback? onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: kMinTap),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: Space.lg,
          vertical: Space.sm,
        ),
        child: child,
      ),
    ),
  );
}

/// An exercise with one number: its name with a [caption] below, a [chart] if
/// there is room for one, and the [value] with its own caption at the end.
class MetricRow extends StatelessWidget {
  const MetricRow({
    super.key,
    this.leading,
    required this.title,
    required this.caption,
    this.chart,
    this.value,
    this.valueCaption,
    required this.onTap,
  });
  final Widget? leading;
  final String title;
  final String caption;
  final Widget? chart;
  final String? value;
  final String? valueCaption;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final text = CardText.of(context);
    final end = [
      if (value case final v?) Text(noBreak(v), style: text.value),
      if (valueCaption case final c?) Text(noBreak(c), style: text.caption),
    ];
    // Large text needs the width for the name.
    final below = textScaleOf(context) > 1.3;
    return CardRow(
      onTap: onTap,
      child: Row(
        spacing: Space.md,
        children: [
          ?leading,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: text.item),
                Text(caption, style: text.caption),
                if (below && end.isNotEmpty)
                  Wrap(
                    spacing: Space.sm,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [...end, ?chart],
                  ),
              ],
            ),
          ),
          if (!below) ...[
            ?chart,
            if (end.isNotEmpty)
              Column(crossAxisAlignment: CrossAxisAlignment.end, children: end),
          ],
        ],
      ),
    );
  }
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
