import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/database.dart';
import '../../providers.dart';
import '../../theme/app_icons.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/common.dart';
import 'template_sections.dart';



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
        AnimatedSize(
          duration: Motion.of(context, Motion.medium),
          curve: Motion.curve,
          alignment: Alignment.topCenter,
          child: section.folder.isCollapsed
              ? const SizedBox(width: double.infinity)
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

/// Collapsible head of a folder’s card. The collapsed state is stored, so Home and Gym
/// agree.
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
    final counted = switch (count) {
      0 => 'Empty',
      1 => '1 template',
      _ => '$count templates',
    };
    final fast = Motion.of(context, Motion.fast);
    return Material(
      type: MaterialType.transparency,
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              button: true,
              expanded: open,
              label: '${folder.name}, $counted',
              excludeSemantics: true,
              onTap: onToggle,
              child: InkWell(
                onTap: onToggle,
                borderRadius: Radii.mdAll,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    Space.lg,
                    Space.md,
                    Space.md,
                    Space.md,
                  ),
                  child: Row(
                    children: [
                      AnimatedContainer(
                        duration: fast,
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
                      const SizedBox(width: Space.sm),
                      AnimatedRotation(
                        turns: open ? 0.25 : 0,
                        duration: fast,
                        child: AppIcon(
                          AppIcons.chevronRight,
                          size: IconSizes.sm,
                          color: muted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (trailing case final t?)
            Padding(
              padding: const EdgeInsets.only(right: Space.sm),
              child: t,
            ),
        ],
      ),
    );
  }
}

void toggleFolder(WidgetRef ref, TemplateFolder f) => unawaited(
  ref.read(templateRepoProvider).setFolderCollapsed(f.id, !f.isCollapsed),
);
