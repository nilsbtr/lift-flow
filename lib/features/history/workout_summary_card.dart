import 'package:material_ui/material_ui.dart';

import '../../data/database.dart';
import '../../domain/dates.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/common.dart';
import 'workout_summary.dart';

class WorkoutSummaryCard extends StatelessWidget {
  const WorkoutSummaryCard({
    super.key,
    required this.workout,
    this.selected = false,
    this.onTap,
  });

  final Workout workout;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final text = CardText.of(context);
    final w = workout;
    return FlatCard(
      onTap: onTap,
      color: selected ? Theme.of(context).colorScheme.primaryContainer : null,
      child: Row(
        children: [
          SizedBox(
            width: 44,
            // Shrinks rather than break a word or number at large text sizes.
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Semantics(
                label: fmtSpokenDay(w.startedAt),
                excludeSemantics: true,
                child: Column(
                  children: [
                    Text(
                      fmtWeekdayName(w.startedAt).toUpperCase(),
                      style: text.label,
                    ),
                    Text('${w.startedAt.day}', style: text.stat),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: Space.md),
          Expanded(child: WorkoutSummary(workout: w)),
          const RowChevron(),
        ],
      ),
    );
  }
}
