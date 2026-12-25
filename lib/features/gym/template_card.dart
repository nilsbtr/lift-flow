import 'package:material_ui/material_ui.dart';

import '../../data/template_repository.dart';
import '../../domain/template_sections.dart';
import '../../theme/tokens.dart';
import '../../widgets/common.dart';

class TemplateCard extends StatelessWidget {
  const TemplateCard({
    super.key,
    required this.detail,
    this.onTap,
    this.trailing,
    this.caption,
    this.inFolder = false,
    this.isLast = false,
  });

  final TemplateDetail detail;
  final VoidCallback? onTap;
  final Widget? trailing;
  final String? caption;

  /// A row of its folder's card instead of a card of its own.
  final bool inFolder;

  /// The bottom row of the card.
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final names = templateSummary(detail.items);
    final content = Row(
      children: [
        Expanded(
          child: CardHeading(
            detail.template.name,
            support: detail.items.isEmpty ? 'No exercises' : names,
            supportLines: 2,
            caption: caption,
          ),
        ),
        if (trailing case final t?) ...[const SizedBox(width: Space.sm), t],
      ],
    );
    const padding = EdgeInsets.fromLTRB(Space.lg, Space.md, Space.sm, Space.md);
    if (!inFolder) {
      return FlatCard(onTap: onTap, padding: padding, child: content);
    }
    return Material(
      type: MaterialType.transparency,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          const Divider(indent: Space.lg, endIndent: Space.lg),
          InkWell(
            onTap: onTap,
            // The bottom row stays inside the round corners of the folder.
            borderRadius: isLast
                ? const BorderRadius.vertical(bottom: Radius.circular(Radii.md))
                : null,
            child: Padding(padding: padding, child: content),
          ),
        ],
      ),
    );
  }
}
