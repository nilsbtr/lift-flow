import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../common.dart';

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

  /// Button at the end of the title row. Its own padding counts as the card's.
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
