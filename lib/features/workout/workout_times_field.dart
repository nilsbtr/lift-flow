import 'dart:math' as math;

import 'package:collection/collection.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/dates.dart';
import '../../domain/history.dart';
import '../../domain/stats.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/common.dart';
import '../../widgets/text_metrics.dart';
import 'workout_controller.dart';

/// Asks for a date and then a time, for a workout that has already happened.
/// Returns null when cancelled or when the result lies in the future.
Future<DateTime?> pickWorkoutStart(
  BuildContext context, {
  DateTime? now,
}) async {
  final n = now ?? DateTime.now();
  final date = await showDatePicker(
    context: context,
    initialDate: n,
    firstDate: DateTime(2000),
    lastDate: n,
    helpText: 'Workout date',
  );
  if (date == null || !context.mounted) return null;
  final time = await showTimePicker(
    context: context,
    initialTime: TimeOfDay.fromDateTime(n.subtract(const Duration(hours: 1))),
    helpText: 'Start time',
  );
  if (time == null || !context.mounted) return null;
  final start = DateTime(
    date.year,
    date.month,
    date.day,
    time.hour,
    time.minute,
  );
  if (start.isAfter(n)) {
    toast(context, 'That’s in the future.');
    return null;
  }
  return start;
}

/// Date, start and end of a past workout. Changes are checked, then saved.
class WorkoutTimesField extends ConsumerWidget {
  const WorkoutTimesField({super.key, required this.workoutId});
  final int workoutId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final w = ref.watch(
      workoutEditorProvider(workoutId).select((a) => a.value?.workout),
    );
    final end = w?.endedAt;
    if (w == null || end == null) return const SizedBox.shrink();
    final start = w.startedAt;

    Future<void> save(DateTime s, DateTime e) async {
      final error = workoutTimesError(s, e, DateTime.now());
      if (error != null) {
        toast(context, error);
        return;
      }
      await ref.read(workoutEditorProvider(workoutId).notifier).setTimes(s, e);
    }

    Future<TimeOfDay?> pickTime(DateTime initial, String help) =>
        showTimePicker(
          context: context,
          initialTime: TimeOfDay.fromDateTime(initial),
          helpText: help,
        );

    final nextDay = dayOf(end) != dayOf(start);
    final date = _TimeTile(
      label: 'Date',
      value: fmtWeekday(start),
      onTap: () async {
        final now = DateTime.now();
        final d = await showDatePicker(
          context: context,
          initialDate: start,
          firstDate: DateTime(2000),
          lastDate: now.isAfter(start) ? now : start,
        );
        if (d == null || !context.mounted) return;
        final s = DateTime(d.year, d.month, d.day, start.hour, start.minute);
        await save(s, s.add(end.difference(start)));
      },
    );
    final from = _TimeTile(
      label: 'Start',
      value: fmtTime(context, start),
      onTap: () async {
        final t = await pickTime(start, 'Start time');
        if (t == null || !context.mounted) return;
        await save(
          DateTime(start.year, start.month, start.day, t.hour, t.minute),
          end,
        );
      },
    );
    final to = _TimeTile(
      label: nextDay ? 'End, next day' : 'End',
      value: fmtTime(context, end),
      onTap: () async {
        final t = await pickTime(end, 'End time');
        if (t == null || !context.mounted) return;
        await save(start, endAtClock(start, t.hour, t.minute));
      },
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.xs, 0, Space.xs, Space.md),
      child: LayoutBuilder(
        builder: (context, box) {
          double width(Iterable<_TimeTile> tiles) =>
              tiles.map((t) => t.widthIn(context)).sum +
              (tiles.length - 1) * Space.sm;
          Widget row(List<_TimeTile> tiles) => IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: Space.sm,
              children: [
                for (final t in tiles)
                  Expanded(flex: t.widthIn(context).ceil(), child: t),
              ],
            ),
          );
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: Space.sm,
            children: [
              for (final tiles in [
                if (width([date, from, to]) <= box.maxWidth)
                  [date, from, to]
                else ...[
                  [date],
                  if (width([from, to]) <= box.maxWidth)
                    [from, to]
                  else ...[
                    [from],
                    [to],
                  ],
                ],
              ])
                row(tiles),
            ],
          );
        },
      ),
    );
  }
}

class _TimeTile extends StatelessWidget {
  const _TimeTile({
    required this.label,
    required this.value,
    required this.onTap,
  });
  final String label;
  final String value;
  final VoidCallback onTap;

  /// What it needs to show both lines in full.
  double widthIn(BuildContext context) {
    final text = CardText.of(context);
    return math.max(
          textWidth(context, [label], text.caption),
          textWidth(context, [value], text.item),
        ) +
        2 * (Space.md + 1);
  }

  @override
  Widget build(BuildContext context) {
    final text = CardText.of(context);
    return Semantics(
      container: true,
      button: true,
      label: '$label, $value',
      excludeSemantics: true,
      onTap: onTap,
      child: FlatCard(
        onTap: onTap,
        padding: const EdgeInsets.symmetric(
          horizontal: Space.md,
          vertical: Space.sm,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: text.caption),
            Text(
              value,
              style: text.item,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}
