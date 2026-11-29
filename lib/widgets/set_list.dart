import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../data/database.dart';
import '../domain/records.dart';
import '../domain/units.dart';
import '../theme/app_icons.dart';
import '../theme/app_theme.dart';
import '../theme/tokens.dart';
import 'common.dart';

/// Logged sets of one exercise, one per line: label, load and reps with the
/// loads lined up, and the type and effort at the end. Sets in [records] get a
/// trophy. Effort is shown in [effort] mode and hidden when that is off.
class SetList extends StatelessWidget {
  const SetList({
    super.key,
    required this.exercise,
    required this.sets,
    required this.unit,
    required this.effort,
    this.records = const {},
  });

  final Exercise exercise;
  final List<WorkoutSet> sets;
  final WeightUnit unit;
  final EffortMode effort;

  /// Records by set id.
  final Map<int, Set<PrKind>> records;

  @override
  Widget build(BuildContext context) {
    final text = CardText.of(context);
    final labels = setLabels(sets.map((s) => s.setType));
    final parts = [
      for (final s in sets)
        setParts(
          type: exercise.trackingType,
          mode: exercise.loadMode,
          loadKg: s.loadKg,
          reps: s.reps,
          durationSeconds: s.durationSeconds,
          distanceM: s.distanceM,
          unit: unit,
        ),
    ];

    // Unscaled, as the spacers in the text scale with it.
    final painter = TextPainter(textDirection: TextDirection.ltr);
    double width(List<InlineSpan> spans) {
      painter
        ..text = TextSpan(children: spans, style: text.item)
        ..layout();
      return painter.width;
    }

    final loads = [for (final p in parts) width([TextSpan(text: p.load)])];
    final column = loads.fold(0.0, math.max);
    final widest = [
      for (final (i, p) in parts.indexed)
        if (p.load != null) column - loads[i] + width(_valueSpans(p, text)),
    ].fold(0.0, math.max);
    painter.dispose();

    final scaler = MediaQuery.textScalerOf(context);
    final taken =
        scaler.scale(_labelWidth) +
        Space.md +
        scaler.scale(records.isEmpty ? 0 : _trophyWidth);

    return LayoutBuilder(
      builder: (context, box) {
        // Where a lined up set would break, they all start at the left.
        final aligned = scaler.scale(widest) <= box.maxWidth - taken;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: Space.xs,
          children: [
            for (final (i, s) in sets.indexed)
              _SetLine(
                set: s,
                label: labels[i],
                parts: parts[i],
                indent: aligned && parts[i].load != null
                    ? column - loads[i]
                    : 0,
                effort: effort == EffortMode.off || s.rpe == null
                    ? null
                    : fmtEffortLabel(s.rpe!, effort),
                records: records[s.id] ?? const {},
              ),
          ],
        );
      },
    );
  }
}

/// Width of a set's label at the normal text size.
const _labelWidth = 26.0;
const _trophyWidth = Space.sm + IconSizes.xs;

List<InlineSpan> _valueSpans(SetParts p, CardText text) => [
  if (p.load case final l?) ...[
    TextSpan(text: l),
    if (p.loadUnit case final u?)
      TextSpan(text: '\u00A0$u', style: text.caption),
    TextSpan(text: ' $kTimes\u00A0', style: text.support),
  ],
  TextSpan(text: p.value),
];

class _SetLine extends StatelessWidget {
  const _SetLine({
    required this.set,
    required this.label,
    required this.parts,
    required this.indent,
    required this.effort,
    required this.records,
  });

  final WorkoutSet set;
  final String label;
  final SetParts parts;

  /// Space before the load that lines it up with the others.
  final double indent;
  final String? effort;
  final Set<PrKind> records;

  @override
  Widget build(BuildContext context) {
    final text = CardText.of(context);
    final lift = LiftColors.of(context);
    final scheme = Theme.of(context).colorScheme;
    final type = set.setType;
    final color = setTypeColor(context, type);
    // Warm-ups step back behind the working sets.
    final value = text.item.copyWith(
      color: type.isWarmup ? lift.muted : scheme.onSurface,
    );
    final side = [
      if (type != SetType.normal) type.label,
      ?effort,
    ].join(' · ');
    final load = [?parts.load, ?parts.loadUnit].join(' ');

    return Semantics(
      label: [
        setSemantics(type, label),
        parts.load == null ? parts.value : '$load $kTimes ${parts.value}',
        ?effort,
        for (final k in PrKind.values)
          if (records.contains(k)) 'Record: ${k.label}',
        ?set.note,
      ].join(', '),
      excludeSemantics: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: MediaQuery.textScalerOf(context).scale(_labelWidth),
            padding: const EdgeInsets.symmetric(vertical: 2),
            decoration: BoxDecoration(
              color: color?.withValues(alpha: 0.14) ?? lift.raised,
              borderRadius: Radii.pill,
            ),
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: text.tag.copyWith(color: color ?? lift.muted),
            ),
          ),
          const SizedBox(width: Space.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: Space.sm,
                  children: [
                    Text.rich(
                      TextSpan(
                        children: [
                          if (indent > 0)
                            WidgetSpan(child: SizedBox(width: indent)),
                          ..._valueSpans(parts, text),
                          if (records.isNotEmpty)
                            WidgetSpan(
                              alignment: PlaceholderAlignment.middle,
                              child: Padding(
                                padding: const EdgeInsets.only(left: Space.sm),
                                child: AppIcon(
                                  AppIcons.trophySolid,
                                  size: IconSizes.xs,
                                  color: lift.record,
                                ),
                              ),
                            ),
                        ],
                      ),
                      style: value,
                    ),
                    if (side.isNotEmpty) Text(side, style: text.caption),
                  ],
                ),
                if (set.note case final note?) Text(note, style: text.caption),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
