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
import 'template_draft.dart';

/// Edits the planned sets of one exercise of a template. A value that is typed
/// carries down to the sets below that had the same, see [linkedBelow].
class PlanTable extends StatefulWidget {
  const PlanTable({
    super.key,
    required this.exercise,
    required this.sets,
    required this.unit,
    required this.onChanged,
    required this.onDelete,
  });

  final Exercise exercise;
  final List<DraftSet> sets;
  final WeightUnit unit;
  final ValueChanged<List<DraftSet>> onChanged;

  /// Takes out the set with this id.
  final ValueChanged<Object> onDelete;

  @override
  State<PlanTable> createState() => _PlanTableState();
}

class _PlanTableState extends State<PlanTable> {
  /// The sets that follow the field being typed in. They are fixed when it
  /// gets the focus, so passing another set's value adds none.
  Set<Object> _linked = const {};

  List<SetPlan> get _plans => [for (final s in widget.sets) s.plan];

  void _onFocus(int i, PlanField field) => _linked = {
    for (final k in linkedBelow(_plans, i, (p) => planValue(p, field)))
      widget.sets[k].id,
  };

  void _edit(Object id, SetPlan Function(SetPlan) change) => widget.onChanged([
    for (final s in widget.sets)
      s.id == id || _linked.contains(s.id) ? s.withPlan(change(s.plan)) : s,
  ]);

  void _insert(int at, SetPlan plan) =>
      widget.onChanged([...widget.sets]..insert(at, DraftSet(plan)));

  void _addSet() {
    final last = widget.sets.lastOrNull?.plan;
    final next = last == null || last.type.isWarmup
        ? const SetPlan()
        : setTypeFits(widget.exercise, last.type)
        ? last
        : last.copyWith(type: SetType.normal);
    _insert(widget.sets.length, next);
  }

  void _addWarmup() {
    final working = widget.sets.indexWhere((s) => !s.plan.type.isWarmup);
    _insert(
      working < 0 ? widget.sets.length : working,
      const SetPlan(type: SetType.warmup),
    );
  }

  Future<void> _menu(int i) async {
    final DraftSet(:id, :plan) = widget.sets[i];
    final labels = setLabels(_plans.map((p) => p.type));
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
    if (!mounted) return;
    if (result is SetType) {
      widget.onChanged([
        for (final s in widget.sets)
          s.id == id
              ? s.withPlan(
                  s.plan.copyWith(type: result).fitting(widget.exercise),
                )
              : s,
      ]);
    } else if (result == _delete) {
      widget.onDelete(id);
    }
  }

  static const _delete = 'delete';

  @override
  Widget build(BuildContext context) {
    final e = widget.exercise;
    final labels = setLabels(_plans.map((p) => p.type));
    final full = widget.sets.length >= kMaxPlannedSets;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PlanHeader(exercise: e, unit: widget.unit),
        const SizedBox(height: Space.xs),
        for (final (i, set) in widget.sets.indexed)
          SwipeToDelete(
            key: ObjectKey(set.id),
            enabled: widget.sets.length > 1,
            onDelete: () => widget.onDelete(set.id),
            child: PlanRow(
              exercise: e,
              plan: set.plan,
              index: i,
              label: labels[i],
              unit: widget.unit,
              onFocus: (f) => _onFocus(i, f),
              onEdit: (change) => _edit(set.id, change),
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
