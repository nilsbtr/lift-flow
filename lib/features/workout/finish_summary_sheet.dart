import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';

import '../../data/database.dart';
import '../../data/template_repository.dart';
import '../../data/workout_repository.dart';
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

  /// The template as it was before its update, for Undo.
  TemplateDetail? _before;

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
    if (mounted) setState(() => _before = d);
  }

  Future<void> _undoUpdate(TemplateDetail before) async {
    await _write(before, before.items);
    if (mounted) setState(() => _before = null);
  }

  @override
  Widget build(BuildContext context) {
    final loaded = ref.watch(workoutDetailProvider(widget.workoutId)).value;
    final insights = ref.watch(workoutInsightsProvider(widget.workoutId)).value;
    final fromTemplate = ref.watch(templateUpdateProvider(widget.workoutId));
    final unit = ref.watch(settingsProvider.select((s) => s.weightUnit));
    final t = Theme.of(context).textTheme;
    final lift = LiftColors.of(context);

    if (loaded == null) return const SizedBox(height: 200);
    final w = loaded.workout;
    final before = _before;
    final duration = (w.endedAt ?? DateTime.now()).difference(w.startedAt);
    final prev = insights?.previous;
    final lifts = [
      for (final ex in loaded.exercises)
        if (insights?.lifts[ex.exercise.id] case final l?) (ex.exercise, l),
    ];
    final records = lifts.fold(0, (n, l) => n + l.$2.prs.length);
    final time = prev == null
        ? null
        : _changed(
            '${fmtDelta((workoutTime(w) - workoutTime(prev)).inMinutes.toDouble())} min',
          );
    final sets = prev == null
        ? null
        : _changed(fmtDelta((w.totalSets - prev.totalSets).toDouble()));
    final volume = prev == null || prev.totalVolumeKg <= 0
        ? null
        : _changed(
            fmtMetricDelta(
              TrendMetric.volume,
              w.totalVolumeKg - prev.totalVolumeKg,
              unit,
            ),
          );
    final same =
        time == null &&
        sets == null &&
        volume == null &&
        lifts.every((l) => _liftDelta(l.$1, l.$2, unit) == null);

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.lg),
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
                '$records new ${records == 1 ? 'record' : 'records'}',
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
                _Metric('Time', fmtDuration(duration), delta: time),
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
                  '${DateFormat('d MMM').format(prev.startedAt)}',
                  textAlign: TextAlign.center,
                  style: t.bodySmall?.copyWith(color: lift.muted),
                ),
              ),
            if (lifts.isNotEmpty) ...[
              const SizedBox(height: Space.lg),
              for (final (e, l) in lifts) _LiftRow(e, l, unit),
            ],
            const SizedBox(height: Space.xl),
            if (before != null)
              Padding(
                padding: const EdgeInsets.only(bottom: Space.sm),
                child: Wrap(
                  alignment: WrapAlignment.center,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      '${before.template.name} updated',
                      style: t.bodyMedium?.copyWith(color: lift.done),
                    ),
                    TextButton(
                      onPressed: () => _undoUpdate(before),
                      child: const Text('Undo'),
                    ),
                  ],
                ),
              )
            else if (_savedTemplate)
              Padding(
                padding: const EdgeInsets.only(bottom: Space.sm),
                child: Text(
                  'Template saved',
                  textAlign: TextAlign.center,
                  style: t.bodyMedium?.copyWith(color: lift.done),
                ),
              )
            else if (fromTemplate.value case (:final template, :final update))
              if (!update.isEmpty) ...[
                Text(
                  update.summary,
                  textAlign: TextAlign.center,
                  style: t.bodySmall?.copyWith(color: lift.muted),
                ),
                const SizedBox(height: Space.xs),
                OutlinedButton(
                  onPressed: () => _updateTemplate(template, update),
                  child: Text(
                    'Update ${template.template.name}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(height: Space.sm),
              ] else
                const SizedBox.shrink()
            else if (fromTemplate.hasValue) ...[
              OutlinedButton(
                onPressed: () => _saveAsTemplate(loaded),
                child: const Text('Save as template'),
              ),
              const SizedBox(height: Space.sm),
            ],
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Done'),
            ),
          ],
        ),
      ),
    );
  }
}

/// [delta], or null when it says that nothing changed.
String? _changed(String delta) => delta.startsWith('±') ? null : delta;

String? _liftDelta(Exercise e, LiftInsight l, WeightUnit unit) =>
    switch (l.delta) {
      final d? => _changed(fmtMetricDelta(l.metric, d, unit, mode: e.loadMode)),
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
          if (delta case final d?) Text(d, style: CardText.of(context).caption),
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
                    Text(m.label, style: text.caption),
                    for (final k in PrKind.values)
                      if (insight.prs.contains(k))
                        Tag(
                          k.label,
                          color: lift.record,
                          icon: AppIcons.trophySolid,
                        ),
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
                fmtMetric(m, insight.value, unit, mode: exercise.loadMode),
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

Future<String?> promptText(
  BuildContext context, {
  required String title,
  String initial = '',
  String? hint,
  required String action,
}) {
  final ctrl = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: ctrl,
        autofocus: true,
        maxLength: 60,
        textCapitalization: TextCapitalization.words,
        decoration: InputDecoration(hintText: hint, counterText: ''),
        onSubmitted: (v) => Navigator.pop(ctx, v.trim()),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
          child: Text(action),
        ),
      ],
    ),
  );
}
