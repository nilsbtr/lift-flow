import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/database.dart';
import '../../domain/set_plan.dart';
import '../../theme/app_icons.dart';
import '../../theme/tokens.dart';
import '../../widgets/common.dart';
import '../../widgets/set_actions.dart';
import '../../widgets/set_type.dart';
import 'plan_row.dart';



/// Edits the planned sets of one exercise of a template. A value that is typed
/// carries down to the sets below that had the same, see [linkedBelow].
class PlanTable extends StatefulWidget {
  const PlanTable({
    super.key,
    required this.exercise,
    required this.sets,
    required this.unit,
    required this.onChanged,
    required this.onDeleted,
  });

  final Exercise exercise;
  final List<SetPlan> sets;
  final WeightUnit unit;
  final ValueChanged<List<SetPlan>> onChanged;

  /// After the set that was at `index` is taken out, so it can be undone.
  final void Function(int index, SetPlan plan) onDeleted;

  @override
  State<PlanTable> createState() => _PlanTableState();
}

class _PlanTableState extends State<PlanTable> {
  late final List<int> _keys = [for (var i = 0; i < widget.sets.length; i++) i];
  late int _nextKey = _keys.length;

  /// Keys of the sets that follow the field being typed in. They are fixed
  /// when it gets the focus, so passing another set's value adds none.
  Set<int> _linked = const {};

  @override
  void didUpdateWidget(PlanTable old) {
    super.didUpdateWidget(old);
    while (_keys.length > widget.sets.length) {
      _keys.removeLast();
    }
    while (_keys.length < widget.sets.length) {
      _keys.add(_nextKey++);
    }
  }

  void _onFocus(int i, PlanField field) => _linked = {
    for (final k in linkedBelow(widget.sets, i, (p) => planValue(p, field)))
      _keys[k],
  };

  void _edit(int i, SetPlan Function(SetPlan) change) => widget.onChanged([
    for (final (k, p) in widget.sets.indexed)
      k == i || _linked.contains(_keys[k]) ? change(p) : p,
  ]);

  void _insert(int at, SetPlan plan) {
    _keys.insert(at, _nextKey++);
    widget.onChanged([...widget.sets]..insert(at, plan));
  }

  void _addSet() {
    final last = widget.sets.lastOrNull;
    final next = last == null || last.type.isWarmup
        ? const SetPlan()
        : setTypeFits(widget.exercise, last.type)
        ? last
        : last.copyWith(type: SetType.normal);
    _insert(widget.sets.length, next);
  }

  void _addWarmup() {
    final working = widget.sets.indexWhere((s) => !s.type.isWarmup);
    _insert(
      working < 0 ? widget.sets.length : working,
      const SetPlan(type: SetType.warmup),
    );
  }

  void _remove(int i) {
    final plan = widget.sets[i];
    _keys.removeAt(i);
    widget.onChanged([...widget.sets]..removeAt(i));
    widget.onDeleted(i, plan);
  }

  Future<void> _menu(int i) async {
    final key = _keys[i];
    final labels = setLabels(widget.sets.map((s) => s.type));
    final plan = widget.sets[i];
    unawaited(HapticFeedback.selectionClick());
    // Or the keyboard would come back after the menu.
    FocusManager.instance.primaryFocus?.unfocus();
    final result = await showAppSheet<Object>(
      context,
      (ctx) => SetMenuSheet(
        title: setSemantics(plan.type, labels[i]),
        type: plan.type,
        choices: setTypeChoices(widget.exercise, plan.type),
        tracking: widget.exercise.trackingType,
        planned: true,
        actions: [
          if (widget.sets.length > 1)
            SetMenuAction(
              icon: AppIcons.trash,
              title: 'Delete set',
              danger: true,
              onTap: () => Navigator.pop(ctx, _delete),
            ),
        ],
      ),
    );
    final at = _keys.indexOf(key);
    if (!mounted || at < 0) return;
    if (result is SetType) {
      widget.onChanged([
        for (final (k, p) in widget.sets.indexed)
          k == at ? p.copyWith(type: result).fitting(widget.exercise) : p,
      ]);
    } else if (result == _delete) {
      _remove(at);
    }
  }

  static const _delete = 'delete';

  @override
  Widget build(BuildContext context) {
    final e = widget.exercise;
    final scheme = Theme.of(context).colorScheme;
    final labels = setLabels(widget.sets.map((s) => s.type));
    final full = widget.sets.length >= kMaxPlannedSets;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PlanHeader(exercise: e, unit: widget.unit),
        const SizedBox(height: Space.xs),
        for (final (i, plan) in widget.sets.indexed)
          Dismissible(
            key: ValueKey(_keys[i]),
            direction: widget.sets.length > 1
                ? DismissDirection.endToStart
                : DismissDirection.none,
            background: Container(
              color: scheme.error.withValues(alpha: 0.9),
              alignment: Alignment.centerRight,
              padding: const EdgeInsets.only(right: Space.xl),
              child: AppIcon(AppIcons.trash, color: scheme.onError),
            ),
            onDismissed: (_) => _remove(i),
            child: PlanRow(
              exercise: e,
              plan: plan,
              label: labels[i],
              unit: widget.unit,
              onFocus: (f) => _onFocus(i, f),
              onEdit: (change) => _edit(i, change),
              onMenu: () => _menu(i),
            ),
          ),
        SetActions(
          onAdd: full ? null : _addSet,
          onWarmup: full ? null : _addWarmup,
          showWarmup: setTypeFits(e, SetType.warmup),
        ),
      ],
    );
  }
}
