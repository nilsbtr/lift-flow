import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../common.dart';

/// The text button at the end of a [ChartCard]'s title row.
class CardLink extends StatelessWidget {
  const CardLink(this.label, {super.key, required this.onPressed});
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: onPressed,
    style: TextButton.styleFrom(
      padding: const EdgeInsets.symmetric(horizontal: Space.md),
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

  /// Button at the end of the title row, like a [CardLink]. Its own padding
  /// counts as the card's.
  final Widget? action;
  final String? caption;

  /// For a [child] of [CardRow]s, which bring their own side padding.
  final bool flush;
  final VoidCallback? onTap;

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
          // Touches the card's edge, so a button doesn't push the title down.
          Padding(
            padding: EdgeInsets.only(
              left: Space.lg,
              right: action == null ? Space.lg : Space.xs,
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: kMinTap),
              child: Row(
                children: [
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: Space.md),
                      child: Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: Space.sm,
                        runSpacing: Space.xs,
                        children: [
                          Semantics(
                            header: true,
                            child: Text(title, style: text.title),
                          ),
                          ?trailing,
                        ],
                      ),
                    ),
                  ),
                  ?action,
                ],
              ),
            ),
          ),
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
