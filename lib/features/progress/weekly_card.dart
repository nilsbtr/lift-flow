import 'package:collection/collection.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/database.dart';
import '../../domain/dates.dart';
import '../../domain/stats.dart';
import '../../domain/units.dart';
import '../../providers.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/charts/chart_card.dart';
import '../../widgets/charts/week_bar_chart.dart';
import '../../widgets/common.dart';

enum _Load {
  volume('Volume'),
  sets('Sets'),
  workouts('Workouts'),
  time('Time');

  const _Load(this.label);
  final String label;
}

class WeeklyCard extends ConsumerStatefulWidget {
  const WeeklyCard(this.history, {super.key});
  final List<Workout> history;

  @override
  ConsumerState<WeeklyCard> createState() => _WeeklyCardState();
}

class _WeeklyCardState extends ConsumerState<WeeklyCard> {
  _Load _load = _Load.volume;
  TrendRange _range = TrendRange.m3;

  @override
  Widget build(BuildContext context) {
    final unit = ref.watch(settingsProvider.select((s) => s.weightUnit));
    final goal = ref.watch(settingsProvider.select((s) => s.weeklyGoal));
    final firstDay = ref.watch(
      settingsProvider.select((s) => s.firstDayOfWeek),
    );
    final now = DateTime.now();
    final weeks = weeklyStats(
      widget.history,
      now: now,
      firstDay: firstDay,
      weeks: weeksInRange(
        _range,
        now: now,
        earliest: widget.history.map((w) => w.startedAt).minOrNull,
        firstDay: firstDay,
      ),
    );

    double value(WeekStats w) => switch (_load) {
      _Load.volume => kgToUnit(w.volumeKg, unit),
      _Load.sets => w.sets.toDouble(),
      _Load.workouts => w.workouts.toDouble(),
      _Load.time => w.time.inMinutes / 60,
    };
    String fmt(WeekStats w) => switch (_load) {
      _Load.volume => fmtVolume(w.volumeKg, unit),
      _Load.sets => fmtCount(w.sets, 'set'),
      _Load.workouts => fmtCount(w.workouts, 'workout'),
      _Load.time => fmtDuration(w.time),
    };

    final current = weeks.last;
    return ChartCard(
      title: 'Weekly training',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ChipChoice(
            values: _Load.values,
            selected: _load,
            label: (l) => l.label,
            onSelected: (l) => setState(() => _load = l),
          ),
          const SizedBox(height: Space.md),
          WeekBarChart(
            weeks: [for (final w in weeks) w.start],
            values: [for (final w in weeks) value(w)],
            goal: _load == _Load.workouts ? goal?.toDouble() : null,
            yLabel: _load == _Load.time ? (v) => '${fmtNum(v)} h' : fmtCompact,
            tooltip: (i) =>
                'Week of ${fmtRecentDate(weeks[i].start)}\n${fmt(weeks[i])}',
            semanticLabel:
                '${_load.label} per week, last ${weeks.length} weeks. '
                'This week ${fmt(current)}.',
            animateKey: (_load, _range),
          ),
          const SizedBox(height: Space.sm),
          Text(
            [
              'Dashed line: average of your active weeks.',
              if (_load == _Load.workouts && goal != null)
                'Solid line: your goal.',
            ].join(' '),
            style: CardText.of(context).caption,
          ),
          const SizedBox(height: Space.md),
          ChipChoice(
            values: TrendRange.values,
            selected: _range,
            label: (r) => r.label,
            onSelected: (r) => setState(() => _range = r),
          ),
        ],
      ),
    );
  }
}
