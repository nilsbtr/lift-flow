import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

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
  final _name = TextEditingController();
  final _nameFocus = FocusNode();
  List<TemplateItem> _items = [];
  final List<int> _keys = [];
  int _nextKey = 0;
  bool _loading = true;
  bool _saving = false;
  bool _dirty = false;
  String _savedName = '';
  String? _nameError;
  int? _folderId;
  int? _savedFolderId;

  /// Keys of the items whose sets are shown.
  final Set<int> _open = {};

  @override
  void initState() {
    super.initState();
    // Selection changes also notify, so compare the text itself.
    _name.addListener(() {
      if (!_dirty && _name.text != _savedName) setState(() => _dirty = true);
    });
    _load();
  }

  Future<void> _load() async {
    final id = widget.templateId;
    if (id != null) {
      final d = await ref.read(templateRepoProvider).get(id);
      if (d != null) {
        _savedName = d.template.name;
        _name.text = _savedName;
        _items = normalizedSupersets(d.items);
        _folderId = _savedFolderId = d.template.folderId;
      }
    } else if (widget.initialItems != null) {
      _items = normalizedSupersets(widget.initialItems!);
    }
    _keys
      ..clear()
      ..addAll([for (var i = 0; i < _items.length; i++) _nextKey++]);
    if (mounted) {
      setState(() {
        _loading = false;
        _dirty = false;
      });
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _nameFocus.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    final picked = await showExercisePicker(
      context,
      exclude: {for (final i in _items) i.exercise.id},
    );
    if (picked == null || picked.isEmpty) return;
    setState(() {
      _dirty = true;
      for (final e in picked) {
        _items.add(TemplateItem.uniform(exercise: e));
        _keys.add(_nextKey++);
      }
      if (picked.length == 1) _open.add(_keys.last);
    });
  }

  Future<void> _save() async {
    if (_saving) return;
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _nameError = 'Give your template a name');
      _nameFocus.requestFocus();
      // It may already have the focus and be scrolled away.
      if (_nameFocus.context case final field?) {
        await Scrollable.ensureVisible(
          field,
          duration: Motion.of(context, Motion.medium),
          curve: Motion.curve,
          alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart,
        );
      }
      return;
    }
    setState(() => _saving = true);
    try {
      final repo = ref.read(templateRepoProvider);
      final id = await repo.save(
        id: widget.templateId,
        name: name,
        items: normalizedSupersets(_items),
        folderId: _folderId,
      );
      if (widget.templateId != null && _folderId != _savedFolderId) {
        await repo.moveToFolder(id, _folderId);
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
    if (!mounted) return;
    // Nothing to undo in here any more.
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    Navigator.pop(context);
  }

  Future<void> _delete() async {
    final ok = await confirm(
      context,
      title: 'Delete template?',
      message: 'Past workouts stay in your history.',
      action: 'Delete',
      destructive: true,
    );
    if (!ok || widget.templateId == null) return;
    await ref.read(templateRepoProvider).delete(widget.templateId!);
    if (mounted) Navigator.pop(context);
  }

  Future<void> _pickFolder() async {
    final pick = await pickFolder(context, ref, current: _folderId);
    if (pick == null || pick.id == _folderId) return;
    setState(() {
      _dirty = true;
      _folderId = pick.id;
    });
  }

  void _removeAt(int i) {
    final item = _items[i];
    final key = _keys[i];
    // Undo links it with these again and leaves the other supersets alone.
    final run = supersetRun([for (final it in _items) it.supersetGroup], i);
    final partners = {
      if (run != null)
        for (var k = run.start; k < run.end; k++)
          if (k != i) _keys[k],
    };
    setState(() {
      _dirty = true;
      _items.removeAt(i);
      _keys.removeAt(i);
      _open.remove(key);
      _items = normalizedSupersets(_items);
    });
    toastUndo(
      context,
      '${item.exercise.name} removed',
      onUndo: () {
        if (!mounted) return;
        setState(() {
          final at = math.min(i, _items.length);
          final groups = insertLinked(
            [for (final it in _items) it.supersetGroup],
            at,
            before: at > 0 && partners.contains(_keys[at - 1]),
            after: at < _keys.length && partners.contains(_keys[at]),
          );
          _items.insert(at, item);
          _keys.insert(at, key);
          _items = normalizedSupersets([
            for (final (k, it) in _items.indexed)
              it.copyWith(supersetGroup: () => groups[k]),
          ]);
        });
      },
    );
  }

  void _offerUndo(int key, int index, SetPlan plan) => toastUndo(
    context,
    'Set deleted',
    onUndo: () {
      final i = _keys.indexOf(key);
      if (!mounted || i < 0) return;
      final sets = [..._items[i].sets];
      if (sets.length >= kMaxPlannedSets) return;
      sets.insert(index.clamp(0, sets.length), plan);
      setState(() => _items[i] = _items[i].copyWith(sets: sets));
    },
  );

  Future<void> _options(int i) async {
    final linked = isLinkedWithNext([
      for (final it in _items) it.supersetGroup,
    ], i);
    final settings = ref.read(settingsProvider);
    FocusManager.instance.primaryFocus?.unfocus();
    final result = await showTemplateItemSheet(
      context,
      item: _items[i],
      canLink: i + 1 < _items.length,
      linked: linked,
      defaultRest: settings.defaultRestSeconds,
    );
    if (!mounted) return;
    if (result == removeItem) return _removeAt(i);
    if (result is! ItemEdit) return;
    setState(() {
      _dirty = true;
      _items[i] = result.item;
      if (result.link != linked) {
        final groups = toggleLinkWithNext([
          for (final it in _items) it.supersetGroup,
        ], i);
        _items = [
          for (var k = 0; k < _items.length; k++)
            _items[k].copyWith(supersetGroup: () => groups[k]),
        ];
      }
    });
  }

  void _reorder(int from, int to) => setState(() {
    _dirty = true;
    final groups = normalizeGroups([for (final it in _items) it.supersetGroup]);
    final order = moveGrouped(
      [for (var i = 0; i < groups.length; i++) i],
      from,
      to,
      (i) => groups[i],
      nearest: true,
    );
    final keys = [for (final i in order) _keys[i]];
    _items = [for (final i in order) _items[i]];
    _keys
      ..clear()
      ..addAll(keys);
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final folders = ref.watch(templateFoldersProvider).value ?? const [];
    final unit = ref.watch(settingsProvider.select((s) => s.weightUnit));
    final groups = [for (final it in _items) it.supersetGroup];
    final spans = supersetSpans(groups);
    return DiscardGuard(
      canPop: !_dirty,
      dirty: () => _dirty,
      onDiscard: ScaffoldMessenger.of(context).hideCurrentSnackBar,
      child: Scaffold(
        appBar: PageBar(
          widget.templateId == null ? 'New template' : 'Edit template',
          actions: [
            FilledButton(
              onPressed: _loading || _saving ? null : _save,
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, kCompactTap),
                padding: const EdgeInsets.symmetric(horizontal: Space.lg),
              ),
              child: const Text('Save'),
            ),
            if (widget.templateId == null)
              const SizedBox(width: Space.lg)
            else
              OverflowMenu(
                tooltip: 'Template options',
                actions: [MenuAction('Delete template', _delete, danger: true)],
              ),
          ],
        ),
        body: _loading
            ? const LoadingView()
            : ReorderableListView.builder(
                padding: const EdgeInsets.fromLTRB(
                  Space.lg,
                  0,
                  Space.lg,
                  Space.xxl,
                ),
                buildDefaultDragHandles: false,
                proxyDecorator: (child, _, animation) =>
                    dragProxy(child, animation),
                onReorderStart: dragStarted,
                header: Padding(
                  padding: const EdgeInsets.only(bottom: Space.sm),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextField(
                        controller: _name,
                        focusNode: _nameFocus,
                        autofocus: widget.templateId == null,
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
                      _Info(
                        folder: folders
                            .where((f) => f.id == _folderId)
                            .firstOrNull
                            ?.name,
                        onFolder: folders.isEmpty ? null : _pickFolder,
                        counts: _items.isEmpty ? null : templateCounts(_items),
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
                itemCount: _items.length,
                onReorderItem: _reorder,
                itemBuilder: (context, i) {
                  final linked = isLinkedWithNext(groups, i);
                  final key = _keys[i];
                  return Padding(
                    key: ValueKey(key),
                    padding: EdgeInsets.only(bottom: linked ? 0 : Space.sm),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        TemplateExerciseCard(
                          index: i,
                          item: _items[i],
                          unit: unit,
                          superset: spans[i],
                          open: _open.contains(key),
                          onToggle: () => setState(
                            () => _open.remove(key) || _open.add(key),
                          ),
                          onSets: (sets) {
                            // No room to bring a deleted set back.
                            if (sets.length >= kMaxPlannedSets) {
                              ScaffoldMessenger.of(context)
                                  .hideCurrentSnackBar();
                            }
                            setState(() {
                              _dirty = true;
                              _items[i] = _items[i].copyWith(sets: sets);
                            });
                          },
                          onSetDeleted: (index, plan) =>
                              _offerUndo(key, index, plan),
                          onOptions: () => _options(i),
                        ),
                        if (linked) const SupersetLink(),
                      ],
                    ),
                  );
                },
              ),
      ),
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
