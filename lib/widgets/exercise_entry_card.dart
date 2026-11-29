import 'package:material_ui/material_ui.dart';

import '../data/database.dart';
import '../domain/records.dart';
import '../domain/stats.dart';
import '../theme/app_icons.dart';
import '../theme/app_theme.dart';
import '../theme/tokens.dart';
import 'common.dart';
import 'set_list.dart';

/// One exercise as logged in one workout: how it compares with the time
/// before, its records and its sets.
class ExerciseEntryCard extends StatelessWidget {
  const ExerciseEntryCard({
    super.key,
    required this.title,
    required this.exercise,
    required this.sets,
    required this.unit,
    required this.effort,
    this.support,
    this.trend,
    this.records = const {},
    this.tag,
    this.note,
    this.onTap,
  });

  final String title;
  final String? support;
  final Exercise exercise;
  final List<WorkoutSet> sets;
  final WeightUnit unit;
  final EffortMode effort;
  final SessionTrend? trend;

  /// Records by set id; those of other sets are ignored.
  final Map<int, Set<PrKind>> records;

  /// Badge before the records.
  final Widget? tag;
  final String? note;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final text = CardText.of(context);
    final lift = LiftColors.of(context);
    final kinds = {for (final s in sets) ...?records[s.id]};
    return FlatCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 2,
                  children: [
                    Text(title, style: text.title),
                    if (support case final s?) Text(s, style: text.support),
                    if (trend case final t?)
                      Text.rich(
                        TextSpan(children: _trend(t, text, lift)),
                        style: text.support,
                      ),
                  ],
                ),
              ),
              if (onTap != null)
                AppIcon(AppIcons.chevronRight, color: lift.muted),
            ],
          ),
          if (tag != null || kinds.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: Space.sm),
              child: Wrap(
                spacing: Space.xs,
                runSpacing: Space.xs,
                children: [
                  ?tag,
                  for (final k in PrKind.values)
                    if (kinds.contains(k))
                      Tag(
                        k.label,
                        color: lift.record,
                        icon: AppIcons.trophySolid,
                      ),
                ],
              ),
            ),
          if (note case final n?)
            Padding(
              padding: const EdgeInsets.only(top: Space.sm),
              child: Text(n, style: text.support),
            ),
          const SizedBox(height: Space.md),
          SetList(
            exercise: exercise,
            sets: sets,
            unit: unit,
            effort: effort,
            records: records,
          ),
        ],
      ),
    );
  }

  /// "Best e1RM 102.5 kg  +2.5 kg". An unchanged value gets no change.
  List<InlineSpan> _trend(SessionTrend t, CardText text, LiftColors lift) {
    String whole(String s) => s.replaceAll(' ', '\u00A0');
    final delta = t.delta ?? 0;
    final mode = exercise.loadMode;
    return [
      TextSpan(
        text: '${t.metric.label} '
            '${whole(fmtMetric(t.metric, t.value, unit, mode: mode))}',
      ),
      if (delta.abs() > 1e-6)
        TextSpan(
          text: '  ${whole(fmtMetricDelta(t.metric, delta, unit, mode: mode))}',
          style: text.support.copyWith(
            color: delta > 0 ? lift.done : null,
            fontWeight: FontWeight.w700,
          ),
        ),
    ];
  }
}
