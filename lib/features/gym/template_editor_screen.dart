import 'dart:async';

import 'package:collection/collection.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/database.dart';
import '../../data/template_repository.dart';
import '../../domain/set_plan.dart';
import '../../domain/supersets.dart';
import '../../domain/template_sections.dart';
import '../../providers.dart';
import '../../theme/app_icons.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/common.dart';
import 'exercise_picker_sheet.dart';
import 'folder_dialogs.dart';
import 'template_draft.dart';
import 'template_exercise_card.dart';
import 'template_item_sheet.dart';

class TemplateEditorScreen extends ConsumerStatefulWidget {
  const TemplateEditorScreen({super.key, this.templateId, this.initialItems});

  /// Null to create a new template.
  final int? templateId;
  final List<TemplateItem>? initialItems;

  @override
  ConsumerState<TemplateEditorScreen> createState() =>
      _TemplateEditorScreenState();
}

class _TemplateEditorScreenState extends ConsumerState<TemplateEditorScreen> {
  /// As it was when it was opened: a change elsewhere doesn't replace what is
  /// being edited.
  TemplateDetail? _opened;

  @override
  Widget build(BuildContext context) {
    if (widget.templateId case final id? when _opened == null) {
      final all = ref.watch(templatesProvider);
      _opened = all.value?.firstWhereOrNull((d) => d.template.id == id);
      if (_opened == null) {
        return Scaffold(
          appBar: const PageBar('Edit template'),
          body: all.hasValue
              ? const EmptyState(
                  icon: AppIcons.notepad,
                  title: 'Template not found',
                )
              : PendingView([templatesProvider]),
        );
      }
    }
    return _Editor(
      template: _opened?.template,
      items: _opened?.items ?? widget.initialItems ?? const [],
    );
  }
}

class _Editor extends ConsumerStatefulWidget {
  const _Editor({required this.template, required this.items});

  /// Null for a new one.
  final WorkoutTemplate? template;
  final List<TemplateItem> items;

  @override
  ConsumerState<_Editor> createState() => _EditorState();
}

class _EditorState extends ConsumerState<_Editor> {
  late final _savedName = widget.template?.name ?? '';
  late final _name = TextEditingController(text: _savedName);
  final _nameFocus = FocusNode();
  late var _draft = TemplateDraft(widget.items);
  late int? _folderId = widget.template?.folderId;
  bool _saving = false;
  bool _dirty = false;
  String? _nameError;

  /// The exercises whose sets are shown.
  final _open = <Object>{};

  /// The exercise that a deleted set can still be brought back to.
  Object? _undoSetOf;

  @override
  void initState() {
    super.initState();
    // Selection changes also notify, so compare the text itself.
    _name.addListener(() {
      if (!_dirty && _name.text != _savedName) setState(() => _dirty = true);
    });
  }

  @override
  void dispose() {
    _name.dispose();
    _nameFocus.dispose();
    super.dispose();
  }

  void _change(TemplateDraft draft) => setState(() {
    _dirty = true;
    _draft = draft;
  });

  Future<void> _add() async {
    final picked = await showExercisePicker(
      context,
      exclude: {for (final i in _draft.items) i.item.exercise.id},
    );
    if (picked == null || picked.isEmpty || !mounted) return;
    _change(_draft.add(picked));
    if (picked.length == 1) _open.add(_draft.items.last.id);
  }

  Future<void> _save() async {
    if (_saving) return;
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _nameError = 'Give your template a name');
      return revealField(_nameFocus);
    }
    // What is saved is what is shown: nothing changes until it is done.
    setState(() => _saving = true);
    FocusManager.instance.primaryFocus?.unfocus();
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    final old = widget.template;
    try {
      final repo = ref.read(templateRepoProvider);
      final id = await repo.save(
        id: old?.id,
        name: name,
        items: _draft.result,
        folderId: _folderId,
      );
      if (old != null && _folderId != old.folderId) {
        await repo.moveToFolder(id, _folderId);
      }
    } on Exception {
      if (!mounted) return;
      setState(() => _saving = false);
      return toast(context, 'Couldn’t save the template');
    }
    // Unless it was left in the meantime.
    if (mounted && (ModalRoute.of(context)?.isCurrent ?? false)) {
      Navigator.pop(context);
    }
  }

  Future<void> _delete(WorkoutTemplate template) async {
    final ok = await confirm(
      context,
      title: 'Delete template?',
      message: 'Past workouts stay in your history.',
      action: 'Delete',
      destructive: true,
    );
    if (!ok) return;
    await ref.read(templateRepoProvider).delete(template.id);
    if (mounted) Navigator.pop(context);
  }

  Future<void> _pickFolder() async {
    final pick = await pickFolder(context, ref, current: _folderId);
    if (pick == null || pick.id == _folderId || !mounted) return;
    setState(() {
      _dirty = true;
      _folderId = pick.id;
    });
  }

  void _remove(DraftItem item) {
    final before = _draft;
    _open.remove(item.id);
    _undoSetOf = null;
    _change(before.remove(item.id));
    toastUndo(
      context,
      '${item.item.exercise.name} removed',
      onUndo: () {
        if (mounted) _change(_draft.restore(item.id, before: before));
      },
    );
  }

  void _removeSet(Object id, Object set) {
    final before = _draft;
    _undoSetOf = id;
    _change(before.removeSet(id, set));
    toastUndo(
      context,
      'Set deleted',
      onUndo: () {
        if (mounted) _change(_draft.restoreSet(id, set, before: before));
      },
    );
  }

  void _editSets(Object id, List<DraftSet> sets) {
    _change(_draft.withSets(id, sets));
    // No room to bring the deleted set back.
    if (id == _undoSetOf && sets.length >= kMaxPlannedSets) {
      _undoSetOf = null;
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
    }
  }

  Future<void> _options(int i) async {
    final DraftItem(:id, :item) = _draft.items[i];
    FocusManager.instance.primaryFocus?.unfocus();
    final result = await showTemplateItemSheet(
      context,
      item: item,
      canLink: i + 1 < _draft.items.length,
      linked: isLinkedWithNext(_draft.groups, i),
      defaultRest: ref.read(settingsProvider).defaultRestSeconds,
    );
    if (!mounted) return;
    if (result == removeItem) return _remove(_draft.items[i]);
    if (result is! ItemEdit) return;
    _change(_draft.withOptions(id, result.item, link: result.link));
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final folders = ref.watch(templateFoldersProvider).value ?? const [];
    final unit = ref.watch(settingsProvider.select((s) => s.weightUnit));
    final items = _draft.items;
    final groups = _draft.groups;
    final spans = supersetSpans(groups);
    final template = widget.template;
    final page = Scaffold(
      appBar: PageBar(
        template == null ? 'New template' : 'Edit template',
        actions: [
          FilledButton(
            onPressed: _saving ? null : _save,
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, kCompactTap),
              padding: const EdgeInsets.symmetric(horizontal: Space.lg),
            ),
            child: const Text('Save'),
          ),
          if (template == null)
            const SizedBox(width: Space.lg)
          else
            OverflowMenu(
              tooltip: 'Template options',
              actions: [
                MenuAction(
                  'Delete template',
                  () => _delete(template),
                  danger: true,
                ),
              ],
            ),
        ],
      ),
      body: ReorderableListView.builder(
        padding: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.xxl),
        buildDefaultDragHandles: false,
        proxyDecorator: (child, _, animation) => dragProxy(child, animation),
        onReorderStart: dragStarted,
        header: Padding(
          padding: const EdgeInsets.only(bottom: Space.sm),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                label: 'Template name',
                child: TextField(
                  controller: _name,
                  focusNode: _nameFocus,
                  autofocus: template == null,
                  textCapitalization: TextCapitalization.words,
                  maxLength: 60,
                  style: t.titleLarge,
                  decoration: InputDecoration(
                    hintText: 'Name, e.g. Push',
                    errorText: _nameError,
                    counterText: '',
                  ),
                  onChanged: (_) {
                    if (_nameError != null) {
                      setState(() => _nameError = null);
                    }
                  },
                ),
              ),
              _Info(
                folder: folders
                    .where((f) => f.id == _folderId)
                    .firstOrNull
                    ?.name,
                onFolder: folders.isEmpty ? null : _pickFolder,
                counts: items.isEmpty ? null : templateCounts(_draft.result),
              ),
            ],
          ),
        ),
        footer: Padding(
          padding: const EdgeInsets.only(top: Space.sm),
          child: OutlinedButton.icon(
            onPressed: _add,
            icon: const AppIcon(AppIcons.plus),
            label: const Text('Add exercises'),
          ),
        ),
        itemCount: items.length,
        onReorderItem: (from, to) => _change(_draft.move(from, to)),
        itemBuilder: (context, i) {
          final linked = isLinkedWithNext(groups, i);
          final draft = items[i];
          final id = draft.id;
          return Padding(
            key: ObjectKey(id),
            padding: EdgeInsets.only(bottom: linked ? 0 : Space.sm),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TemplateExerciseCard(
                  index: i,
                  draft: draft,
                  unit: unit,
                  superset: spans[i],
                  open: _open.contains(id),
                  onToggle: () =>
                      setState(() => _open.remove(id) || _open.add(id)),
                  onSets: (sets) => _editSets(id, sets),
                  onDeleteSet: (set) => _removeSet(id, set),
                  onOptions: () => _options(i),
                ),
                if (linked) const SupersetLink(),
              ],
            ),
          );
        },
      ),
    );
    return DiscardGuard(
      canPop: !_dirty || _saving,
      dirty: () => _dirty,
      onDiscard: ScaffoldMessenger.of(context).hideCurrentSnackBar,
      child: AbsorbPointer(absorbing: _saving, child: page),
    );
  }
}

/// The line below the name: the folder, which opens the folder picker, and
/// what the template holds.
class _Info extends StatelessWidget {
  const _Info({this.folder, this.onFolder, this.counts});
  final String? folder;

  /// Null without folders to pick from.
  final VoidCallback? onFolder;
  final String? counts;

  @override
  Widget build(BuildContext context) {
    final text = CardText.of(context);
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (onFolder != null)
          Tooltip(
            message: 'Move to folder',
            child: LinkButton(
              folder ?? 'No folder',
              icon: AppIcons.folder,
              onPressed: onFolder!,
            ),
          ),
        if (counts case final c?)
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: Space.xs,
              vertical: Space.md,
            ),
            child: Text(c, style: text.support),
          ),
      ],
    );
  }
}
