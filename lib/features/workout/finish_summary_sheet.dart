import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:material_ui/material_ui.dart';

import '../../data/database.dart';
import '../../data/template_repository.dart';
import '../../data/workout_repository.dart';
import '../../domain/dates.dart';
import '../../domain/equipment.dart';
import '../../domain/records.dart';
import '../../domain/stats.dart';
import '../../domain/template_update.dart';
import '../../domain/units.dart';
import '../../domain/workout_name.dart';
import '../../providers.dart';
import '../../theme/app_icons.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/charts/sparkline.dart';
import '../../widgets/common.dart';
import 'trophy_burst.dart';

/// Shown after finishing a workout.
class FinishSummarySheet extends ConsumerStatefulWidget {
  const FinishSummarySheet({super.key, required this.workoutId});
  final int workoutId;

  @override
  ConsumerState<FinishSummarySheet> createState() => _FinishSummarySheetState();
}

class _FinishSummarySheetState extends ConsumerState<FinishSummarySheet> {
  bool _savedTemplate = false;

  /// The update taken over and the template as it was before, for Undo.
  ({TemplateDetail template, TemplateUpdate update})? _applied;

  Future<void> _saveAsTemplate(LoadedWorkout w) async {
    final name = await promptText(
      context,
      title: 'Save as template',
      initial: w.workout.name == kDefaultWorkoutName ? '' : w.workout.name,
      hint: 'Name, e.g. Push',
      action: 'Save',
    );
    if (name == null || name.trim().isEmpty) return;
    final repo = ref.read(templateRepoProvider);
    final items = await repo.itemsFromWorkout(widget.workoutId);
    await repo.save(name: name, items: items);
    if (mounted) setState(() => _savedTemplate = true);
  }

  Future<void> _rename(Workout w) async {
    final name = await promptText(
      context,
      title: 'Rename workout',
      initial: w.name,
      action: 'Save',
    );
    if (name == null || name.isEmpty) return;
    await ref.read(workoutRepoProvider).rename(w.id, name);
  }

  Future<void> _write(TemplateDetail d, List<TemplateItem> items) => ref
      .read(templateRepoProvider)
      .save(id: d.template.id, name: d.template.name, items: items);

  Future<void> _updateTemplate(TemplateDetail d, TemplateUpdate update) async {
    await _write(d, update.items);
    if (mounted) setState(() => _applied = (template: d, update: update));
  }

  Future<void> _undoUpdate(TemplateDetail before) async {
    await _write(before, before.items);
    if (mounted) setState(() => _applied = null);
  }

  @override
  Widget build(BuildContext context) {
    final loaded = ref.watch(workoutDetailProvider(widget.workoutId)).value;
    final insights = ref.watch(workoutInsightsProvider(widget.workoutId)).value;
    final fromTemplate = ref.watch(templateUpdateProvider(widget.workoutId));
    final unit = ref.watch(settingsProvider.select((s) => s.weightUnit));
    final t = Theme.of(context).textTheme;
    final lift = LiftColors.of(context);

    if (loaded == null) return const SizedBox(height: 200, width: .infinity);
    final w = loaded.workout;
    final applied = _applied;

    final prev = insights?.previous;
    final lifts = [
      for (final ex in loaded.exercises)
        if (insights?.lifts[ex.exercise.id] case final l?) (ex.exercise, l),
    ];
    final records = lifts.fold(0, (n, l) => n + l.$2.prs.length);
    final time = prev == null
        ? null
        : _changed(
            '${fmtDelta((workoutDuration(w) - workoutDuration(prev)).inMinutes.toDouble())} min',
          );
    final sets = prev == null
        ? null
        : _changed(fmtDelta((w.totalSets - prev.totalSets).toDouble()));
    final volume = prev == null || prev.totalVolumeKg <= 0
        ? null
        : _changed(
            fmtDelta(
              w.totalVolumeKg - prev.totalVolumeKg,
              (kg) => fmtVolume(kg, unit),
            ),
          );
    final same =
        time == null &&
        sets == null &&
        volume == null &&
        lifts.every((l) => _liftDelta(l.$1, l.$2, unit) == null);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: ScrollEdge(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: Space.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (records > 0)
                    const Center(child: TrophyBurst())
                  else
                    Center(
                      child: AppIcon(
                        AppIcons.checkSolid,
                        color: lift.done,
                        size: IconSizes.lg,
                      ),
                    ),
                  const SizedBox(height: Space.sm),
                  Text(
                    'Workout complete',
                    style: t.headlineSmall,
                    textAlign: TextAlign.center,
                  ),
                  if (records > 0)
                    Text(
                      fmtCount(records, 'new record'),
                      style: t.bodyMedium?.copyWith(color: lift.record),
                      textAlign: TextAlign.center,
                    ),
                  Center(
                    child: Tooltip(
                      message: 'Rename workout',
                      child: TextButton.icon(
                        onPressed: () => _rename(w),
                        icon: AppIcon(
                          AppIcons.edit,
                          size: IconSizes.xs,
                          color: lift.muted,
                        ),
                        iconAlignment: IconAlignment.end,
                        label: Text(
                          w.name,
                          style: t.bodyMedium?.copyWith(color: lift.muted),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: Space.md),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _Metric(
                        'Duration',
                        fmtDuration(workoutDuration(w)),
                        delta: time,
                      ),
                      _Metric('Sets', '${w.totalSets}', delta: sets),
                      if (w.totalVolumeKg > 0)
                        _Metric(
                          'Volume',
                          fmtVolume(w.totalVolumeKg, unit),
                          delta: volume,
                        ),
                    ],
                  ),
                  if (prev != null)
                    Padding(
                      padding: const EdgeInsets.only(top: Space.sm),
                      child: Text(
                        '${same ? 'Same as' : 'Compared with'} '
                        '${fmtRecentDate(prev.startedAt)}',
                        textAlign: TextAlign.center,
                        style: t.bodySmall?.copyWith(color: lift.muted),
                      ),
                    ),
                  if (lifts.isNotEmpty) ...[
                    const SizedBox(height: Space.lg),
                    for (final (e, l) in lifts) _LiftRow(e, l, unit),
                  ],
                  // What replaces a button is as tall, so the sheet doesn’t jump.
                  if (_savedTemplate)
                    Container(
                      height: kMinTap,
                      margin: const EdgeInsets.only(top: Space.xl),
                      alignment: Alignment.center,
                      child: Text(
                        'Template saved',
                        style: t.bodyMedium?.copyWith(color: lift.done),
                      ),
                    )
                  else if (applied ?? fromTemplate.value case (
                    :final template,
                    :final update,
                  ))
                    if (!update.isEmpty) ...[
                      const SizedBox(height: Space.xl),
                      Text(
                        '${applied == null ? 'Changes to' : 'Saved to'} '
                        '${template.template.name}: ${update.summary}',
                        textAlign: TextAlign.center,
                        style: t.bodySmall?.copyWith(
                          color: applied == null ? lift.muted : lift.done,
                        ),
                      ),
                      const SizedBox(height: Space.xs),
                      OutlinedButton(
                        onPressed: () => applied == null
                            ? _updateTemplate(template, update)
                            : _undoUpdate(template),
                        child: Text(
                          applied == null ? 'Update template' : 'Undo',
                        ),
                      ),
                    ] else
                      const SizedBox.shrink()
                  else if (fromTemplate.hasValue) ...[
                    const SizedBox(height: Space.xl),
                    OutlinedButton(
                      onPressed: () => _saveAsTemplate(loaded),
                      child: const Text('Save as template'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
        SheetFooter(label: 'Done', onPressed: () => Navigator.pop(context)),
      ],
    );
  }
}

/// [delta], or null when it says that nothing changed.
String? _changed(String delta) => delta.startsWith('±') ? null : delta;

String? _liftDelta(Exercise e, LiftInsight l, WeightUnit unit) =>
    switch (l.delta) {
      final d? => _changed(
        fmtMetricDelta(l.metric, d, unit, distance: e.distanceIn(unit)),
      ),
      null => null,
    };

class _Metric extends StatelessWidget {
  const _Metric(this.label, this.value, {this.delta});
  final String label;
  final String value;
  final String? delta;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          // Shrinks at large text sizes instead of breaking “7,323 kg”.
          FittedBox(
            fit: BoxFit.scaleDown,
            child: StatText(value, label: label, centered: true),
          ),
          if (delta case final d?)
            Text(
              noBreak(d),
              textAlign: TextAlign.center,
              style: CardText.of(context).caption,
            ),
        ],
      ),
    );
  }
}

/// One exercise: its main metric over recent sessions, change and PRs.
class _LiftRow extends StatelessWidget {
  const _LiftRow(this.exercise, this.insight, this.unit);
  final Exercise exercise;
  final LiftInsight insight;
  final WeightUnit unit;

  @override
  Widget build(BuildContext context) {
    final text = CardText.of(context);
    final lift = LiftColors.of(context);
    final m = insight.metric;
    final pr = insight.prs.isNotEmpty;
    final delta = _liftDelta(exercise, insight, unit);
    return Padding(
      padding: const EdgeInsets.only(bottom: Space.md),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(exercise.name, style: text.item),
                Wrap(
                  spacing: Space.xs,
                  runSpacing: Space.xs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    // A record in it says the same.
                    if (!insight.prs.any((k) => k.label == m.label))
                      Text(m.label, style: text.caption),
                    for (final k in PrKind.values)
                      if (insight.prs.contains(k)) RecordTag(k),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: Space.md),
          if (insight.series.length > 1) ...[
            Sparkline([
              for (final p in insight.series) p.value,
            ], color: pr ? lift.record : null),
            const SizedBox(width: Space.md),
          ],
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                fmtMetric(
                  m,
                  insight.value,
                  unit,
                  distance: exercise.distanceIn(unit),
                ),
                style: text.value,
              ),
              if (delta != null)
                Text(
                  delta,
                  style: text.caption.copyWith(
                    color: insight.delta! > 0 ? lift.done : null,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
