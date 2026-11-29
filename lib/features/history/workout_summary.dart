import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';

import '../../data/database.dart';
import '../../domain/stats.dart';
import '../../domain/units.dart';
import '../../providers.dart';
import '../../theme/app_icons.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/common.dart';

/// Name, totals, exercises and records of a finished workout.
class WorkoutSummary extends ConsumerWidget {
  const WorkoutSummary({
    super.key,
    required this.workout,
    this.showTime = false,
  });

  final Workout workout;

  /// Starts with the time of day, for a list of one day's workouts.
  final bool showTime;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = CardText.of(context);
    final w = workout;
    final unit = ref.watch(settingsProvider.select((s) => s.weightUnit));
    final content = ref.watch(
      workoutContentProvider.select((c) => c.value?[w.id]),
    );
    final records = content?.records ?? 0;
    final n = w.exerciseCount;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 2,
      children: [
        Wrap(
          spacing: Space.sm,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(w.name, style: text.title),
            if (records > 0) RecordsTag(records),
          ],
        ),
        Text(
          [
            if (showTime) DateFormat('HH:mm').format(w.startedAt),
            fmtDuration(workoutTime(w)),
            '${w.totalSets} ${w.totalSets == 1 ? 'set' : 'sets'}',
            if (w.totalVolumeKg > 0) fmtVolume(w.totalVolumeKg, unit),
          ].join(' · '),
          style: text.support,
        ),
        // The count holds the line until the names are loaded.
        if (n > 0)
          Text(
            content?.exercises.join(', ') ??
                '$n ${n == 1 ? 'exercise' : 'exercises'}',
            style: text.caption,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
      ],
    );
  }
}

/// Trophy badge with the number of records a workout set.
class RecordsTag extends StatelessWidget {
  const RecordsTag(this.count, {super.key});
  final int count;

  @override
  Widget build(BuildContext context) => Semantics(
    label: '$count ${count == 1 ? 'record' : 'records'}',
    excludeSemantics: true,
    child: Tag(
      '$count',
      color: LiftColors.of(context).record,
      icon: AppIcons.trophySolid,
    ),
  );
}
