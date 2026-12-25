import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/database.dart';
import '../../providers.dart';
import '../../theme/app_icons.dart';
import '../../theme/tokens.dart';
import '../../widgets/common.dart';
import '../../widgets/picker.dart';

/// Asks for a folder name. Returns null on cancel.
Future<String?> askFolderName(BuildContext context, {String initial = ''}) =>
    showDialog<String>(
      context: context,
      builder: (_) => _FolderNameDialog(initial),
    );

class _FolderNameDialog extends StatefulWidget {
  const _FolderNameDialog(this.initial);
  final String initial;

  @override
  State<_FolderNameDialog> createState() => _FolderNameDialogState();
}

class _FolderNameDialogState extends State<_FolderNameDialog> {
  late final _ctrl = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _ctrl.text.trim();
    if (name.isNotEmpty) Navigator.pop(context, name);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.initial.isEmpty ? 'New folder' : 'Rename folder'),
    content: TextField(
      controller: _ctrl,
      autofocus: true,
      maxLength: 60,
      textCapitalization: TextCapitalization.sentences,
      textInputAction: TextInputAction.done,
      onSubmitted: (_) => _submit(),
      decoration: const InputDecoration(
        hintText: 'e.g. Upper/lower',
        counterText: '',
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      TextButton(
        onPressed: _submit,
        child: Text(widget.initial.isEmpty ? 'Create' : 'Save'),
      ),
    ],
  );
}

/// Lets the user pick a folder, none, or a new one. Returns null if dismissed;
/// otherwise a record whose `id` is null for “no folder”.
Future<({int? id})?> pickFolder(
  BuildContext context,
  WidgetRef ref, {
  int? current,
}) async {
  final repo = ref.read(templateRepoProvider);
  final folders = ref.read(templateFoldersProvider).value ?? const [];
  final picked = await showAppSheet<Object>(
    context,
    (_) => _FolderSheet(folders: folders, current: current),
  );
  if (picked is int) return (id: picked == _noFolder ? null : picked);
  if (picked != _newFolder || !context.mounted) return null;
  final name = await askFolderName(context);
  return name == null ? null : (id: await repo.createFolder(name));
}

const _noFolder = -1;
const _newFolder = 'new';

class _FolderSheet extends StatelessWidget {
  const _FolderSheet({required this.folders, required this.current});
  final List<TemplateFolder> folders;
  final int? current;

  @override
  Widget build(BuildContext context) {
    Widget tile(String label, int value, bool selected) => PickerTile(
      leading: value == _noFolder
          ? const SizedBox(width: IconSizes.md)
          : AppIcon(selected ? AppIcons.folderSolid : AppIcons.folder),
      title: label,
      selected: selected,
      onTap: () => Navigator.pop(context, value),
    );
    return PickerSheet(
      title: 'Move to folder',
      children: [
        tile('No folder', _noFolder, current == null),
        for (final f in folders) tile(f.name, f.id, current == f.id),
        PickerAction(
          label: 'New folder',
          onTap: () => Navigator.pop(context, _newFolder),
        ),
      ],
    );
  }
}

/// Asks for a folder and moves [template] there.
Future<void> moveTemplate(
  BuildContext context,
  WidgetRef ref,
  WorkoutTemplate template,
) async {
  final pick = await pickFolder(context, ref, current: template.folderId);
  if (pick == null || pick.id == template.folderId) return;
  await ref.read(templateRepoProvider).moveToFolder(template.id, pick.id);
}
