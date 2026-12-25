import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/database.dart';
import '../../providers.dart';
import '../../widgets/common.dart';
import 'folder_dialogs.dart';

/// Overflow menu of a folder header in Gym.
class FolderMenu extends ConsumerWidget {
  const FolderMenu({super.key, required this.folder, required this.folders});
  final TemplateFolder folder;
  final List<TemplateFolder> folders;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.read(templateRepoProvider);
    final i = folders.indexWhere((f) => f.id == folder.id);

    Future<void> rename() async {
      final name = await askFolderName(context, initial: folder.name);
      if (name != null) await repo.renameFolder(folder.id, name);
    }

    Future<void> moveTo(int index) {
      final ids = [for (final f in folders) f.id];
      ids.insert(index, ids.removeAt(i));
      return repo.reorderFolders(ids);
    }

    Future<void> delete() async {
      final ok = await confirm(
        context,
        title: 'Delete folder?',
        message: 'Its templates stay in your list.',
        action: 'Delete',
        destructive: true,
      );
      if (ok) await repo.deleteFolder(folder.id);
    }

    return OverflowMenu(
      tooltip: 'Folder options',
      onCard: true,
      actions: [
        MenuAction('Rename', rename),
        if (i > 0) MenuAction('Move up', () => moveTo(i - 1)),
        if (i >= 0 && i < folders.length - 1)
          MenuAction('Move down', () => moveTo(i + 1)),
        MenuAction('Delete folder', delete, danger: true),
      ],
    );
  }
}

/// Overflow menu of a template card in Gym.
class TemplateMenu extends ConsumerWidget {
  const TemplateMenu({super.key, required this.template});
  final WorkoutTemplate template;

  @override
  Widget build(BuildContext context, WidgetRef ref) => OverflowMenu(
    tooltip: 'Template options',
    onCard: true,
    actions: [
      MenuAction('Duplicate', () async {
        await ref.read(templateRepoProvider).duplicate(template.id);
        if (context.mounted) toast(context, 'Template duplicated');
      }),
      MenuAction('Move to folder', () => moveTemplate(context, ref, template)),
    ],
  );
}
