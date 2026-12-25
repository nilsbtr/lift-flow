import 'package:material_ui/material_ui.dart';

import '../../data/enums.dart';
import '../../data/template_repository.dart';
import '../../domain/set_plan.dart';
import '../../domain/supersets.dart';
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
