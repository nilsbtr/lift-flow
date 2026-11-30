import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/enums.dart';
import '../../data/template_repository.dart';
import '../../domain/set_plan.dart';
import '../../domain/supersets.dart';
import '../../domain/units.dart';
import '../../providers.dart';
import '../../theme/app_icons.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/common.dart';
import '../../widgets/plan_list.dart';
import 'exercise_picker_sheet.dart';
import 'plan_table.dart';
import 'template_folders.dart';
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
  List<TemplateItem> _items = [];
  final List<int> _keys = [];
  int _nextKey = 0;
  bool _loading = true;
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
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _nameError = 'Give your template a name');
      return;
    }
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

  Future<bool> _confirmDiscard() async {
    if (!_dirty) return true;
    return confirm(
      context,
      title: 'Discard changes?',
      action: 'Discard',
      destructive: true,
    );
  }

  Future<void> _pickFolder() async {
    final pick = await pickFolder(context, ref, current: _folderId);
    if (pick == null || pick.id == _folderId) return;
    setState(() {
      _dirty = true;
      _folderId = pick.id;
    });
  }

  void _removeAt(int i) => setState(() {
    _dirty = true;
    _items.removeAt(i);
    _open.remove(_keys.removeAt(i));
    _items = normalizedSupersets(_items);
  });

  void _undoDelete(int key, int index, SetPlan plan) {
    final messenger = ScaffoldMessenger.of(context)..hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: const Text('Set deleted'),
        duration: const Duration(seconds: 4),
        persist: false,
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () {
            final i = _keys.indexOf(key);
            if (!mounted || i < 0) return;
            final sets = [..._items[i].sets];
            sets.insert(index.clamp(0, sets.length), plan);
            setState(() => _items[i] = _items[i].copyWith(sets: sets));
          },
        ),
      ),
    );
  }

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
    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _confirmDiscard() && context.mounted) {
          setState(() => _dirty = false);
          ScaffoldMessenger.of(context).hideCurrentSnackBar();
          Navigator.pop(context);
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            widget.templateId == null ? 'New template' : 'Edit template',
          ),
          actions: [
            if (widget.templateId != null)
              IconButton(
                tooltip: 'Delete template',
                onPressed: _delete,
                icon: const AppIcon(AppIcons.trash),
              ),
            Padding(
              padding: const EdgeInsets.only(right: Space.lg),
              child: FilledButton(
                onPressed: _save,
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, kCompactTap),
                  padding: const EdgeInsets.symmetric(horizontal: Space.lg),
                ),
                child: const Text('Save'),
              ),
            ),
          ],
        ),
        body: _loading
            ? const SizedBox.shrink()
            : ReorderableListView.builder(
                padding: const EdgeInsets.fromLTRB(
                  Space.lg,
                  0,
                  Space.lg,
                  Space.xxl,
                ),
                buildDefaultDragHandles: false,
                header: Padding(
                  padding: const EdgeInsets.only(bottom: Space.lg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextField(
                        controller: _name,
                        autofocus: widget.templateId == null,
                        textCapitalization: TextCapitalization.words,
                        maxLength: 60,
                        style: t.titleLarge,
                        decoration: InputDecoration(
                          hintText: 'Name, e.g. Push',
                          errorText: _nameError,
                          counterText: '',
                        ),
                      ),
                      if (folders.isNotEmpty) ...[
                        const SizedBox(height: Space.sm),
                        _FolderField(
                          name: folders
                              .where((f) => f.id == _folderId)
                              .firstOrNull
                              ?.name,
                          onTap: _pickFolder,
                        ),
                      ],
                      if (_items.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(
                            top: Space.lg,
                            left: Space.xs,
                          ),
                          child: Text(
                            templateCounts(_items),
                            style: CardText.of(context).support,
                          ),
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
                  final linkedNext = isLinkedWithNext(groups, i);
                  final linkedPrev = i > 0 && isLinkedWithNext(groups, i - 1);
                  final key = _keys[i];
                  return Padding(
                    key: ValueKey(key),
                    padding: EdgeInsets.only(
                      bottom: linkedNext ? Space.xs : Space.sm,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (linkedNext && !linkedPrev)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(
                              Space.xs,
                              0,
                              0,
                              Space.xs,
                            ),
                            child: Text(
                              'Superset',
                              style: CardText.of(context).tag.copyWith(
                                color: Theme.of(context).colorScheme.primary,
                              ),
                            ),
                          ),
                        _ItemCard(
                          index: i,
                          item: _items[i],
                          unit: unit,
                          linked: linkedNext || linkedPrev,
                          open: _open.contains(key),
                          onToggle: () => setState(
                            () => _open.remove(key) || _open.add(key),
                          ),
                          onSets: (sets) => setState(() {
                            _dirty = true;
                            _items[i] = _items[i].copyWith(sets: sets);
                          }),
                          onSetDeleted: (index, plan) =>
                              _undoDelete(key, index, plan),
                          onOptions: () => _options(i),
                        ),
                      ],
                    ),
                  );
                },
              ),
      ),
    );
  }
}

/// Tappable “Folder” row under the name.
class _FolderField extends StatelessWidget {
  const _FolderField({required this.name, required this.onTap});
  final String? name;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = CardText.of(context);
    final muted = LiftColors.of(context).muted;
    return FlatCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: Space.lg),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: kMinTap),
        child: Row(
          children: [
            AppIcon(AppIcons.folder, size: IconSizes.sm, color: muted),
            const SizedBox(width: Space.sm),
            Text('Folder', style: text.support),
            const SizedBox(width: Space.md),
            Expanded(
              child: Text(
                name ?? 'None',
                style: text.item,
                textAlign: TextAlign.end,
              ),
            ),
            const SizedBox(width: Space.sm),
            AppIcon(AppIcons.chevronRight, color: muted),
          ],
        ),
      ),
    );
  }
}

class _ItemCard extends StatelessWidget {
  const _ItemCard({
    required this.index,
    required this.item,
    required this.unit,
    required this.linked,
    required this.open,
    required this.onToggle,
    required this.onSets,
    required this.onSetDeleted,
    required this.onOptions,
  });

  final int index;
  final TemplateItem item;
  final WeightUnit unit;

  /// In a superset with a neighbor.
  final bool linked;

  /// Whether the sets are shown to edit, instead of summed up.
  final bool open;
  final VoidCallback onToggle;
  final ValueChanged<List<SetPlan>> onSets;
  final void Function(int index, SetPlan plan) onSetDeleted;
  final VoidCallback onOptions;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final muted = LiftColors.of(context).muted;
    final rest = item.restSeconds;
    return FlatCard(
      color: linked
          ? Color.alphaBlend(
              scheme.primary.withValues(alpha: 0.08),
              scheme.surface,
            )
          : null,
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Semantics(
                  button: true,
                  expanded: open,
                  hint: open ? 'Hide sets' : 'Edit sets',
                  child: InkWell(
                    onTap: onToggle,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        minHeight: kMinTap + Space.sm,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(
                          Space.lg,
                          Space.sm,
                          0,
                          Space.sm,
                        ),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          heightFactor: 1,
                          child: CardHeading(
                            item.exercise.name,
                            caption: rest == null
                                ? null
                                : 'Rest ${fmtClock(rest)}',
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Exercise options',
                onPressed: onOptions,
                icon: AppIcon(AppIcons.more, color: muted),
              ),
              ReorderableDragStartListener(
                index: index,
                child: Padding(
                  padding: const EdgeInsets.all(Space.md),
                  child: AppIcon(AppIcons.drag, color: muted),
                ),
              ),
            ],
          ),
          AnimatedSize(
            duration: Motion.of(context, Motion.medium),
            curve: Motion.curve,
            alignment: Alignment.topCenter,
            child: open
                ? PlanTable(
                    exercise: item.exercise,
                    sets: item.sets,
                    unit: unit,
                    onChanged: onSets,
                    onDeleted: onSetDeleted,
                    onHide: onToggle,
                  )
                : InkWell(
                    onTap: onToggle,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(
                        Space.lg,
                        0,
                        Space.md,
                        Space.md,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: PlanList(
                              exercise: item.exercise,
                              sets: item.sets,
                              unit: unit,
                            ),
                          ),
                          const SizedBox(width: Space.sm),
                          RotatedBox(
                            quarterTurns: 1,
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
        ],
      ),
    );
  }
}
