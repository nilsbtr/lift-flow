import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../common.dart';
import '../text_metrics.dart';

/// The text button at the end of a [ChartCard]'s title row.
class CardLink extends StatelessWidget {
  const CardLink(this.label, {super.key, required this.onPressed});
  final String label;
  final VoidCallback onPressed;

  static const double _padding = Space.md;

  double _width(BuildContext context) =>
      textWidth(context, [label], Theme.of(context).textTheme.labelLarge) +
      2 * _padding;

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: onPressed,
    style: TextButton.styleFrom(
      padding: const EdgeInsets.symmetric(horizontal: _padding),
      // A label shorter than the target still ends at the edge of the card.
      alignment: Alignment.centerRight,
    ),
    child: Text(label),
  );
}

/// Card with a title row for a chart or summary.
class ChartCard extends StatelessWidget {
  const ChartCard({
    super.key,
    required this.title,
    required this.child,
    this.trailing,
    this.action,
    this.caption,
    this.flush = false,
    this.onTap,
  });

  final String title;
  final Widget child;

  /// Badge beside the title, or below it where the title needs the room.
  final Widget? trailing;

  /// Button at the end of the title row, whose own padding counts as the card's.
  /// A [CardLink] goes below the title where that needs the room.
  final Widget? action;
  final String? caption;

  /// For a [child] of [CardRow]s, which bring their own side padding.
  final bool flush;
  final VoidCallback? onTap;

  Widget _header(BuildContext context) {
    final style = CardText.of(context).title;
    final heading = Padding(
      padding: const EdgeInsets.symmetric(vertical: Space.md),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: Space.sm,
        runSpacing: Space.xs,
        children: [
          Semantics(header: true, child: Text(title, style: style)),
          ?trailing,
        ],
      ),
    );
    final action = this.action;
    if (action == null) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.lg),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: kMinTap),
          child: heading,
        ),
      );
    }
    return LayoutBuilder(
      builder: (context, box) {
        // Touches the card's edge, so the button doesn't push the title down.
        const side = EdgeInsets.only(left: Space.lg, right: Space.xs);
        final room = box.maxWidth - side.horizontal;
        return Padding(
          padding: side,
          child: switch (action) {
            CardLink(:final label, :final onPressed)
                when textWidth(context, [title], style) +
                        action._width(context) >
                    room =>
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  heading,
                  LinkButton(label, onPressed: onPressed),
                ],
              ),
            _ => Row(
              children: [
                Expanded(child: heading),
                action,
              ],
            ),
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final text = CardText.of(context);
    const side = EdgeInsets.symmetric(horizontal: Space.lg);
    return FlatCard(
      onTap: onTap,
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _header(context),
          Padding(padding: flush ? EdgeInsets.zero : side, child: child),
          if (caption case final c?)
            Padding(
              padding: side.copyWith(top: Space.sm),
              child: Text(c, style: text.caption),
            ),
          SizedBox(height: flush && caption == null ? Space.xs : Space.md),
        ],
      ),
    );
  }
}
