import 'package:collection/collection.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/database.dart';
import '../../domain/equipment.dart';
import '../../data/workout_repository.dart';
import '../../domain/dates.dart';
import '../../domain/records.dart';
import '../../domain/stats.dart';
import '../../domain/units.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/charts/axis_chart.dart';
import '../../widgets/charts/chart_card.dart';
import '../../widgets/charts/scatter_chart.dart';
import '../../widgets/charts/trend_chart.dart';
import '../../widgets/common.dart';

/// Trend and all-sets charts for one exercise, sharing a time range.
class ExerciseCharts extends StatefulWidget {
  const ExerciseCharts({
    super.key,
    required this.exercise,
    required this.sessions,
    required this.unit,
  });

  final Exercise exercise;

  /// Newest first.
  final List<ExerciseSession> sessions;
  final WeightUnit unit;

  @override
  State<ExerciseCharts> createState() => _ExerciseChartsState();
}

class _ExerciseChartsState extends State<ExerciseCharts> {
  TrendMetric? _metric;
  TrendRange? _range;

  @override
  Widget build(BuildContext context) {
    final e = widget.exercise;
    final unit = widget.unit;
    final now = DateTime.now();

    final facts = sessionFacts(e, widget.sessions);
    final all = {
      for (final m in metricsFor(e.trackingType, e.loadMode))
        m: sessionSeries(facts, m),
    }..removeWhere((_, s) => s.isEmpty);
    if (all.isEmpty) return const SizedBox.shrink();

    final metric = all.containsKey(_metric) ? _metric! : all.keys.first;
    final series = all[metric]!;
    final range = _range ?? defaultRange(series.map((p) => p.date), now);
    final since = range.since(now);
    final shown = [
      for (final p in series)
        if (since == null || !p.date.isBefore(since)) p,
    ];
    // The ranges stay for a metric that has too little to show, or there would
    // be no way back.
    final ranges = all.values.any((s) => s.length >= 2);

    // Sets of one session with the same load share a point. Oldest first.
    final sets = hasRepMaxes(e.trackingType, e.loadMode)
        ? facts
              .where(
                (f) =>
                    (f.reps ?? 0) > 0 &&
                    f.loadKg != null &&
                    (since == null || !f.startedAt.isBefore(since)),
              )
              .groupListsBy((f) => (f.startedAt, f.loadKg))
              .values
              .sortedBy((sets) => sets.first.startedAt)
        : null;
    String describeSets(int i) {
      final first = sets![i].first;
      final set = fmtSet(
        type: e.trackingType,
        loadKg: first.loadKg,
        reps: first.reps,
        unit: unit,
      );
      return [set, for (final f in sets[i].skip(1)) '${f.reps}'].join(', ');
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ChartCard(
          title: 'Trend',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (all.length > 1) ...[
                ChipChoice(
                  values: all.keys.toList(),
                  selected: metric,
                  label: (m) => m.label,
                  onSelected: (m) => setState(() => _metric = m),
                ),
                const SizedBox(height: Space.md),
              ],
              _Trend(
                // Another selection starts with nothing selected in the chart.
                key: ValueKey((metric, range, shown.length)),
                exercise: e,
                metric: metric,
                series: series,
                shown: shown,
                unit: unit,
                hasRanges: ranges,
              ),
              if (ranges) ...[
                const SizedBox(height: Space.md),
                ChipChoice(
                  values: TrendRange.values,
                  selected: range,
                  label: (r) => r.label,
                  onSelected: (r) => setState(() => _range = r),
                ),
              ],
            ],
          ),
        ),
        if (sets != null && ranges) ...[
          const SizedBox(height: Space.sm),
          ChartCard(
            title: 'All sets',
            caption: 'Working sets. Bigger dots mean more reps.',
            child: sets.isEmpty
                ? const _Blank('No sets in this range.')
                : ScatterChart(
                    points: [
                      for (final s in sets)
                        ScatterPoint(
                          s.first.startedAt,
                          kgToUnit(s.first.loadKg!, unit),
                          [for (final f in s) f.reps!],
                        ),
                    ],
                    semanticLabel:
                        '${fmtCount(sets.map((s) => s.length).sum, 'working set')}, '
                        '${range == TrendRange.all ? 'all time' : 'last ${range.label}'}.',
                    animateKey: range,
                    yLabel: fmtCompact,
                    tooltip: (i) =>
                        '${describeSets(i)} · '
                        '${fmtRecentDate(sets[i].first.startedAt)}',
                    describe: (i) =>
                        '${fmtSpokenDay(sets[i].first.startedAt)}, '
                        '${describeSets(i)}',
                  ),
          ),
        ],
      ],
    );
  }
}

/// The value of the point under the finger, or else of the newest, above the
/// chart. It keeps the selection to itself, so moving along the chart doesn't
/// work out everything else again.
class _Trend extends StatefulWidget {
  const _Trend({
    super.key,
    required this.exercise,
    required this.metric,
    required this.series,
    required this.shown,
    required this.unit,
    required this.hasRanges,
  });
  final Exercise exercise;
  final TrendMetric metric;
  final List<SessionPoint> series;

  /// The part of [series] in the chosen range.
  final List<SessionPoint> shown;
  final WeightUnit unit;
  final bool hasRanges;

  @override
  State<_Trend> createState() => _TrendState();
}

class _TrendState extends State<_Trend> {
  int? _selected;

  @override
  Widget build(BuildContext context) {
    final _Trend(:metric, :series, :shown, :unit, :hasRanges) = widget;
    final distance = widget.exercise.distanceIn(unit);
    String fmt(double v) => fmtMetric(metric, v, unit, distance: distance);
    double display(double v) =>
        metricDisplay(metric, v, unit, distance: distance);
    final hasChart = shown.length >= 2;

    final (headline, sub) = switch (_selected) {
      final i? => (
        fmt(shown[i].value),
        '${fmtRecentDate(shown[i].date)}${shown[i].isRecord ? ' · PR' : ''}',
      ),
      _ when shown.isEmpty => ('–', 'No sessions in this range'),
      _ when hasChart => (
        fmt(shown.last.value),
        '${fmtMetricDelta(metric, shown.last.value - shown.first.value, unit, distance: distance)} '
            'since ${fmtRecentDate(shown.first.date)}',
      ),
      _ => (fmt(shown.last.value), fmtRecentDate(shown.last.date)),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StatText(headline, label: sub),
        const SizedBox(height: Space.md),
        if (series.length < 2)
          _Blank('Log one more session to see a trend.', tall: hasRanges)
        else if (!hasChart)
          const _Blank('Choose a longer range to see a trend.')
        else
          TrendChart(
            points: [
              for (final p in shown)
                TrendPoint(
                  p.date,
                  display(p.value),
                  best: display(p.best),
                  isRecord: p.isRecord,
                ),
            ],
            wholeTicks: metric.isWhole,
            yLabel: (v) => fmtMetricAxis(metric, v, unit, distance: distance),
            semanticLabel:
                '${metric.label}, ${fmtCount(shown.length, 'session')}. '
                'Best ${fmt(series.map((p) => p.value).max)}.',
            describe: (i) =>
                '${fmtSpokenDay(shown[i].date)}, ${fmt(shown[i].value)}'
                '${shown[i].isRecord ? ', record' : ''}',
            onSelect: (i) => setState(() => _selected = i),
          ),
        if (hasRanges) ...[
          const SizedBox(height: Space.sm),
          // Keeps its room without a chart, so the ranges stay in place.
          Visibility(
            visible: hasChart,
            maintainSize: true,
            maintainAnimation: true,
            maintainState: true,
            child: Text(
              'The stepped line is your best so far.',
              style: CardText.of(context).caption,
            ),
          ),
        ],
      ],
    );
  }
}

/// Says why there is no chart, in the [tall] room of one.
class _Blank extends StatelessWidget {
  const _Blank(this.text, {this.tall = true});
  final String text;
  final bool tall;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: BoxConstraints(minHeight: tall ? kChartHeight : kMinTap),
    child: Center(
      heightFactor: 1,
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: CardText.of(context).support,
      ),
    ),
  );
}
