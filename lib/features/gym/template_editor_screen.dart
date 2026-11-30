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
    final spans = supersetSpans(groups);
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
            FilledButton(
              onPressed: _save,
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, kCompactTap),
                padding: const EdgeInsets.symmetric(horizontal: Space.lg),
              ),
              child: const Text('Save'),
            ),
            if (widget.templateId == null)
              const SizedBox(width: Space.lg)
            else
              PopupMenuButton<void>(
                tooltip: 'Template options',
                icon: const AppIcon(AppIcons.more),
                itemBuilder: (_) => [
                  PopupMenuItem(
                    onTap: _delete,
                    child: Text(
                      'Delete template',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                ],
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
                // The card has its own ground. The default one would cover
                // the edges of its neighbors.
                proxyDecorator: (child, _, _) =>
                    Material(type: MaterialType.transparency, child: child),
                header: Padding(
                  padding: const EdgeInsets.only(bottom: Space.sm),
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
                        _ItemCard(
                          index: i,
                          item: _items[i],
                          unit: unit,
                          superset: spans[i],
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
            child: TextButton.icon(
              onPressed: onFolder,
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: Space.sm),
              ),
              icon: const AppIcon(AppIcons.folder, size: IconSizes.sm),
              label: Text(
                folder ?? 'No folder',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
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

/// An exercise of the template. Closed, it sums up its sets and can be
/// dragged. Open, it edits them.
class _ItemCard extends StatelessWidget {
  const _ItemCard({
    required this.index,
    required this.item,
    required this.unit,
    required this.superset,
    required this.open,
    required this.onToggle,
    required this.onSets,
    required this.onSetDeleted,
    required this.onOptions,
  });

  final int index;
  final TemplateItem item;
  final WeightUnit unit;

  /// Its place in a superset, if it is in one.
  final ({int index, int count})? superset;
  final bool open;
  final VoidCallback onToggle;
  final ValueChanged<List<SetPlan>> onSets;
  final void Function(int index, SetPlan plan) onSetDeleted;
  final VoidCallback onOptions;

  @override
  Widget build(BuildContext context) {
    final text = CardText.of(context);
    final scheme = Theme.of(context).colorScheme;
    final muted = LiftColors.of(context).muted;
    final rest = item.restSeconds;
    final header = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(Space.lg, Space.md, 0, Space.sm),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 2,
              children: [
                Text(item.exercise.name, style: text.title),
                if (superset case final s?)
                  Tag(
                    '${supersetLabel(s.count)} · ${s.index + 1} of ${s.count}',
                    color: scheme.primary,
                  ),
                if (rest != null)
                  Text('Rest ${fmtClock(rest)}', style: text.support),
              ],
            ),
          ),
        ),
        if (open)
          IconButton(
            tooltip: 'Exercise options',
            onPressed: onOptions,
            icon: AppIcon(AppIcons.more, color: muted),
          )
        else
          ReorderableDragStartListener(
            index: index,
            child: Padding(
              padding: const EdgeInsets.all(Space.md),
              child: AppIcon(AppIcons.drag, color: muted),
            ),
          ),
        IconButton(
          tooltip: open ? 'Hide sets' : 'Edit sets',
          onPressed: onToggle,
          icon: AnimatedRotation(
            turns: open ? 0.25 : 0,
            duration: Motion.of(context, Motion.fast),
            child: AppIcon(
              AppIcons.chevronRight,
              size: IconSizes.sm,
              color: muted,
            ),
          ),
        ),
      ],
    );
    // The chevron says the same to screen readers.
    return FlatCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            excludeFromSemantics: true,
            onTap: onToggle,
            onLongPress: onOptions,
            child: Padding(
              padding: const EdgeInsets.only(right: Space.xs),
              child: header,
            ),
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
                  )
                : InkWell(
                    excludeFromSemantics: true,
                    onTap: onToggle,
                    onLongPress: onOptions,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(
                        Space.lg,
                        0,
                        Space.lg,
                        Space.md,
                      ),
                      child: PlanList(
                        exercise: item.exercise,
                        sets: item.sets,
                        unit: unit,
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
