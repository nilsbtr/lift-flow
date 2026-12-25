
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/database.dart';
import '../../providers.dart';
import '../../theme/app_icons.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';
import 'folder_dialogs.dart';

enum _FolderAction { rename, up, down, delete }

/// Overflow menu of a folder header in Gym.
class FolderMenu extends ConsumerWidget {
  const FolderMenu({super.key, required this.folder, required this.folders});
  final TemplateFolder folder;
  final List<TemplateFolder> folders;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.read(templateRepoProvider);
    final i = folders.indexWhere((f) => f.id == folder.id);
    return PopupMenuButton<_FolderAction>(
      tooltip: 'Folder options',
      icon: AppIcon(AppIcons.more, color: LiftColors.of(context).muted),
      onSelected: (a) async {
        switch (a) {
          case _FolderAction.rename:
            final name = await askFolderName(context, initial: folder.name);
            if (name != null) await repo.renameFolder(folder.id, name);
          case _FolderAction.up || _FolderAction.down:
            final ids = [for (final f in folders) f.id];
            final to = a == _FolderAction.up ? i - 1 : i + 1;
            ids.insert(to, ids.removeAt(i));
            await repo.reorderFolders(ids);
          case _FolderAction.delete:
            final ok = await confirm(
              context,
              title: 'Delete folder?',
              message: 'Its templates stay in your list.',
              action: 'Delete',
              destructive: true,
            );
            if (ok) await repo.deleteFolder(folder.id);
        }
      },
      itemBuilder: (_) => [
        const PopupMenuItem(value: _FolderAction.rename, child: Text('Rename')),
        if (i > 0)
          const PopupMenuItem(value: _FolderAction.up, child: Text('Move up')),
        if (i >= 0 && i < folders.length - 1)
          const PopupMenuItem(
            value: _FolderAction.down,
            child: Text('Move down'),
          ),
        PopupMenuItem(
          value: _FolderAction.delete,
          child: Text(
            'Delete folder',
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ),
      ],
    );
  }
}

enum _TemplateAction { duplicate, move }

/// Overflow menu of a template card in Gym.
class TemplateMenu extends ConsumerWidget {
  const TemplateMenu({super.key, required this.template});
  final WorkoutTemplate template;

  @override
  Widget build(
    BuildContext context,
    WidgetRef ref,
  ) => PopupMenuButton<_TemplateAction>(
    tooltip: 'Template options',
    icon: AppIcon(AppIcons.more, color: LiftColors.of(context).muted),
    onSelected: (a) async {
      switch (a) {
        case _TemplateAction.duplicate:
          await ref.read(templateRepoProvider).duplicate(template.id);
          if (context.mounted) toast(context, 'Template duplicated');
        case _TemplateAction.move:
          await moveTemplate(context, ref, template);
      }
    },
    itemBuilder: (_) => const [
      PopupMenuItem(value: _TemplateAction.duplicate, child: Text('Duplicate')),
      PopupMenuItem(value: _TemplateAction.move, child: Text('Move to folder')),
    ],
  );
}
