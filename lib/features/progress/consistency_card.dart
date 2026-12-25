import 'package:collection/collection.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/database.dart';
import '../../domain/stats.dart';
import '../../domain/units.dart';
import '../../providers.dart';
import '../../theme/app_icons.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/charts/chart_card.dart';
import '../../widgets/charts/dot_calendar.dart';
import '../../widgets/common.dart';
import '../history/workout_day_sheet.dart';

class ConsistencyCard extends ConsumerWidget {
  const ConsistencyCard(this.history, {super.key});
  final List<Workout> history;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final week = ref.watch(weekSummaryProvider);
    final lift = LiftColors.of(context);
    final now = DateTime.now();
    final goal = week.goal;
    final firstDay = ref.watch(
      settingsProvider.select((s) => s.firstDayOfWeek),
    );

    return ChartCard(
      title: 'Consistency',
      trailing: week.streak > 0
          ? Tag(
              '${week.streak}-week streak',
              color: lift.done,
              icon: AppIcons.checkSolid,
            )
          : null,
      caption: goal == null
          ? 'Set a weekly goal in Settings to track your streak.'
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          StatText(
            goal == null
                ? '${fmtCount(week.workouts, 'workout')} this week'
                : '${week.workouts} of $goal this week',
          ),
          const SizedBox(height: Space.md),
          DotCalendar(
            activity: dayActivity(history),
            now: now,
            firstDay: firstDay,
            semanticLabel: 'Training calendar',
            labelBuilder: (weeks) {
              final recent = weeklyStats(
                history,
                now: now,
                weeks: weeks,
                firstDay: firstDay,
              ).map((w) => w.workouts).sum;
              return '${fmtCount(recent, 'workout')} in the last '
                  '${fmtCount(weeks, 'week')}';
            },
            onTapDay: (day) => showWorkoutDaySheet(
              context,
              day: day,
              history: history,
              workoutPath: (id) => '/progress/workout/$id',
            ),
          ),
        ],
      ),
    );
  }
}
