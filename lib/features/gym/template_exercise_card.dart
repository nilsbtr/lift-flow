import 'package:material_ui/material_ui.dart';

import '../../data/enums.dart';
import '../../data/template_repository.dart';
import '../../domain/set_plan.dart';
import '../../domain/units.dart';
import '../../theme/app_icons.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/common.dart';
import '../../widgets/plan_list.dart';
import 'plan_table.dart';

/// An exercise of the template. Closed, it sums up its sets and can be
/// dragged. Open, it edits them.
class TemplateExerciseCard extends StatelessWidget {
  const TemplateExerciseCard({
    super.key,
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
                if (superset case final s?) SupersetTag(s),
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
            icon: AppIcon(AppIcons.more, color: LiftColors.of(context).muted),
          )
        else
          DragHandle(index: index),
        IconButton(
          tooltip: open ? 'Hide sets' : 'Edit sets',
          onPressed: onToggle,
          icon: ExpandChevron(open: open),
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
          Reveal(
            child: !open
                ? null
                : PlanTable(
                    exercise: item.exercise,
                    sets: item.sets,
                    unit: unit,
                    onChanged: onSets,
                    onDeleted: onSetDeleted,
                  ),
          ),
          Reveal(
            child: open
                ? null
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
