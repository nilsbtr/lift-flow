import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/template_repository.dart';
import '../../providers.dart';
import '../../theme/app_icons.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/common.dart';
import 'template_card.dart';
import 'template_folders.dart';
import 'template_menus.dart';
import 'template_sections.dart';

class TemplateList extends ConsumerStatefulWidget {
  const TemplateList({super.key});

  @override
  ConsumerState<TemplateList> createState() => _TemplateListState();
}

class _TemplateListState extends ConsumerState<TemplateList> {
  List<TemplateDetail>? _optimistic;

  /// Reorders within one section; templates elsewhere keep their place.
  void _reorder(
    List<TemplateDetail> all,
    List<TemplateDetail> section,
    int from,
    int to,
  ) {
    final moved = [...section];
    moved.insert(to, moved.removeAt(from));
    final ids = reorderWithin(
      [for (final d in all) d.template.id],
      [for (final d in section) d.template.id],
      [for (final d in moved) d.template.id],
    );
    final byId = {for (final d in all) d.template.id: d};
    setState(() => _optimistic = [for (final id in ids) byId[id]!]);
    ref.read(templateRepoProvider).reorder(ids).whenComplete(() {
      if (mounted) setState(() => _optimistic = null);
    });
  }

  Widget _section(
    List<TemplateDetail> all,
    List<TemplateDetail> section, {
    bool inFolder = false,
  }) => SliverReorderableList(
    itemCount: section.length,
    onReorderItem: (from, to) => _reorder(all, section, from, to),
    proxyDecorator: (child, _, animation) => AnimatedBuilder(
      animation: animation,
      builder: (context, child) => Material(
        elevation: Curves.easeInOut.transform(animation.value) * 6,
        // A row has no ground of its own once it leaves its folder.
        color: inFolder ? LiftColors.of(context).raised : Colors.transparent,
        borderRadius: inFolder ? Radii.smAll : null,
        child: child,
      ),
      child: child,
    ),
    itemBuilder: (context, i) {
      final d = section[i];
      return Padding(
        key: ValueKey(d.template.id),
        padding: EdgeInsets.only(bottom: inFolder ? 0 : Space.sm),
        child: TemplateCard(
          detail: d,
          inFolder: inFolder,
          onTap: () => context.push('/gym/template/${d.template.id}'),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              TemplateMenu(template: d.template),
              ReorderableDragStartListener(
                index: i,
                child: Padding(
                  padding: const EdgeInsets.all(Space.md),
                  child: AppIcon(
                    AppIcons.drag,
                    color: LiftColors.of(context).muted,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );

  @override
  Widget build(BuildContext context) {
    final stream = ref.watch(templatesProvider).value;
    if (stream == null) return const SizedBox.shrink();
    final templates = _optimistic ?? stream;
    if (templates.isEmpty) {
      return EmptyState(
        icon: AppIcons.notepad,
        title: 'No templates yet',
        message:
            'A template is a reusable workout, like “Push” or “Legs”. '
            'Start it from Home with one tap.',
        action: FilledButton.icon(
          onPressed: () => context.push('/gym/template/new'),
          icon: const AppIcon(AppIcons.plus),
          label: const Text('Create template'),
        ),
      );
    }
    final folders = ref.watch(templateFoldersProvider).value ?? const [];
    final sections = groupTemplates(templates, folders);
    final text = CardText.of(context);
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(Space.lg, Space.sm, Space.lg, 0),
          sliver: _section(templates, sections.unfiled),
        ),
        for (final s in sections.folders)
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.sm),
            sliver: DecoratedSliver(
              decoration: folderDecoration(context),
              sliver: SliverMainAxisGroup(
                slivers: [
                  SliverToBoxAdapter(
                    child: FolderHeader(
                      section: s,
                      onToggle: () => toggleFolder(ref, s.folder),
                      trailing: FolderMenu(folder: s.folder, folders: folders),
                    ),
                  ),
                  if (!s.folder.isCollapsed) ...[
                    if (s.templates.isEmpty)
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(
                            FolderHeader.textInset,
                            0,
                            Space.lg,
                            Space.md,
                          ),
                          child: Text(
                            'Move templates here from their menu.',
                            style: text.support,
                          ),
                        ),
                      )
                    else
                      _section(templates, s.templates, inFolder: true),
                    const SliverToBoxAdapter(child: SizedBox(height: Space.xs)),
                  ],
                ],
              ),
            ),
          ),
        const SliverToBoxAdapter(child: SizedBox(height: 96)),
      ],
    );
  }
}
