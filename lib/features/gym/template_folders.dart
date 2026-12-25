import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/database.dart';
import '../../domain/template_sections.dart';
import '../../domain/units.dart';
import '../../providers.dart';
import '../../theme/app_icons.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/common.dart';

/// The ground a folder and its templates share.
BoxDecoration folderDecoration(BuildContext context) {
  final scheme = Theme.of(context).colorScheme;
  return BoxDecoration(
    color: scheme.surface,
    borderRadius: Radii.mdAll,
    border: Border.all(color: scheme.outline),
  );
}

/// A folder with its templates as rows of one card.
class FolderCard extends StatelessWidget {
  const FolderCard({
    super.key,
    required this.section,
    required this.onToggle,
    required this.children,
  });

  final FolderSection section;
  final VoidCallback onToggle;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => FlatCard(
    padding: EdgeInsets.zero,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FolderHeader(section: section, onToggle: onToggle),
        Reveal(
          child: section.folder.isCollapsed
              ? null
              : Padding(
                  padding: const EdgeInsets.only(bottom: Space.xs),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: children,
                  ),
                ),
        ),
      ],
    ),
  );
}

/// Collapsible head of a folder’s card. The collapsed state is stored, so Home
/// and Gym agree. Its chevron lines up with the last button of the rows.
class FolderHeader extends StatelessWidget {
  const FolderHeader({
    super.key,
    required this.section,
    required this.onToggle,
    this.trailing,
  });

  static const double _iconSize = 40;

  /// Where the name starts.
  static const double textInset = Space.lg + _iconSize + Space.md;

  final FolderSection section;
  final VoidCallback onToggle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final muted = LiftColors.of(context).muted;
    final text = CardText.of(context);
    final folder = section.folder;
    final open = !folder.isCollapsed;
    final count = section.templates.length;
    final counted = count == 0 ? 'Empty' : fmtCount(count, 'template');
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: onToggle,
        excludeFromSemantics: true,
        borderRadius: Radii.mdAll,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            Space.lg,
            Space.md,
            Space.sm,
            Space.md,
          ),
          child: Row(
            children: [
              Expanded(
                child: Semantics(
                  container: true,
                  button: true,
                  expanded: open,
                  label: '${folder.name}, $counted',
                  excludeSemantics: true,
                  onTap: onToggle,
                  child: Row(
                    children: [
                      AnimatedContainer(
                        duration: Motion.of(context, Motion.fast),
                        width: _iconSize,
                        height: _iconSize,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: open
                              ? scheme.primaryContainer
                              : LiftColors.of(context).raised,
                          borderRadius: Radii.smAll,
                        ),
                        child: AppIcon(
                          open ? AppIcons.folderSolid : AppIcons.folder,
                          size: IconSizes.sm,
                          color: open ? scheme.primary : muted,
                        ),
                      ),
                      const SizedBox(width: Space.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: 2,
                          children: [
                            Text(
                              folder.name,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: text.title,
                            ),
                            Text(
                              // Closed, it tells what is inside.
                              open || count == 0
                                  ? counted
                                  : [
                                      for (final d in section.templates)
                                        d.template.name,
                                    ].join(' · '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: text.support,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: Space.sm),
              ?trailing,
              SizedBox(
                width: kMinTap,
                child: Center(child: ExpandChevron(open: open)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

void toggleFolder(WidgetRef ref, TemplateFolder f) => unawaited(
  ref.read(templateRepoProvider).setFolderCollapsed(f.id, !f.isCollapsed),
);
