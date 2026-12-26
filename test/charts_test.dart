import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart' show FontLoader, rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:lift_flow/data/database.dart';
import 'package:lift_flow/domain/stats.dart';
import 'package:lift_flow/domain/units.dart';
import 'package:lift_flow/theme/app_theme.dart';
import 'package:lift_flow/widgets/charts/axis_chart.dart';
import 'package:lift_flow/widgets/charts/balance_bars.dart';
import 'package:lift_flow/widgets/charts/dot_calendar.dart';
import 'package:lift_flow/widgets/charts/scale.dart';
import 'package:lift_flow/widgets/charts/scatter_chart.dart';
import 'package:lift_flow/widgets/charts/session_timeline.dart';
import 'package:lift_flow/widgets/charts/sparkline.dart';
import 'package:lift_flow/widgets/charts/split_bar.dart';
import 'package:lift_flow/widgets/charts/trend_chart.dart';
import 'package:lift_flow/widgets/charts/week_bar_chart.dart';
import 'package:material_ui/material_ui.dart';

Widget host(Widget child, {bool dark = false}) => MaterialApp(
  theme: dark ? AppTheme.dark() : AppTheme.light(),
  home: Scaffold(
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [child],
    ),
  ),
);

List<TrendPoint> trend(int n) => [
  for (var i = 0; i < n; i++)
    TrendPoint(
      DateTime(2025, 1, 1 + i * 3),
      100 + (i % 5) * 2.5,
      best: 100 + (i < 5 ? i : 4) * 2.5,
      isRecord: i > 0 && i < 5,
    ),
];

void main() {
  group('NiceScale', () {
    test('round steps', () {
      final s = NiceScale(3, 97);
      expect(s.min, 0);
      expect(s.max, 100);
      expect(s.step, 25);
      expect(s.ticks, [0, 25, 50, 75, 100]);
      expect(NiceScale(101, 109).step, 2);
      expect(NiceScale(100, 110).step, 2.5);
      expect(NiceScale(0.1, 0.9).ticks.last, 1);
    });

    test('whole steps for reps and seconds', () {
      expect(NiceScale(60, 61, whole: true).ticks, [60, 61]);
      expect(NiceScale(100, 110, whole: true).step, 5);
      expect(NiceScale(0, 100, whole: true).step, 25);
    });

    test('flat and empty ranges', () {
      final s = NiceScale(80, 80);
      expect(s.min, lessThan(80));
      expect(s.max, greaterThan(80));
      final z = NiceScale(0, 0, zero: true);
      expect(z.min, 0);
      expect(z.max, greaterThan(0));
      expect(NiceScale(5, 12, zero: true).min, 0);
    });
  });

  test('fmtCompact and fmtDelta', () {
    expect(fmtCompact(950), '950');
    expect(fmtCompact(-20), '${kMinus}20');
    expect(fmtCompact(12500), '12.5K');
    expect(fmtCompact(1200), '1.2K');
    expect(fmtDelta(2.5), '+2.5');
    expect(fmtDelta(-5), '${kMinus}5');
    expect(fmtDelta(0.001), '±0');
  });

  for (final dark in [false, true]) {
    final theme = dark ? 'dark' : 'light';

    for (final n in [0, 1, 60]) {
      testWidgets('trend chart with $n points ($theme)', (tester) async {
        await tester.pumpWidget(
          host(
            TrendChart(points: trend(n), semanticLabel: 'Trend'),
            dark: dark,
          ),
          duration: Duration.zero,
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.bySemanticsLabel('Trend'), findsOneWidget);
      });
    }

    testWidgets('other charts render ($theme)', (tester) async {
      final now = DateTime(2025, 3, 12, 18);
      final start = DateTime(2025, 3, 12, 9);
      await tester.pumpWidget(
        host(
          Column(
            children: [
              ScatterChart(
                points: [
                  for (var i = 0; i < 20; i++)
                    ScatterPoint(DateTime(2025, 1, 1 + i), 60.0 + i, [3 + i % 8]),
                ],
                semanticLabel: 'Sets',
              ),
              WeekBarChart(
                weeks: [
                  for (var i = 0; i < 12; i++)
                    addDays(weekStart(now), -7 * (11 - i)),
                ],
                values: [for (var i = 0; i < 12; i++) (i % 4).toDouble()],
                goal: 3,
                semanticLabel: 'Weeks',
              ),
              DotCalendar(
                activity: dayActivity([
                  Workout(
                    id: 1,
                    name: 'A',
                    startedAt: start,
                    endedAt: now,
                    totalSets: 12,
                    totalVolumeKg: 0,
                    exerciseCount: 1,
                  ),
                ]),
                now: now,
                semanticLabel: 'Calendar',
              ),
              const Sparkline([1, 3, 2, 5]),
              const Sparkline([4]),
              SessionTimeline(
                marks: [
                  TimelineMark(start.add(const Duration(minutes: 5)), 0),
                  TimelineMark(start.add(const Duration(minutes: 9)), 1),
                ],
                start: start,
                end: start.add(const Duration(hours: 1)),
                lanes: 2,
                semanticLabel: 'Timeline',
              ),
              const BalanceBars(
                sets: {MuscleGroup.chest: 12, MuscleGroup.back: 4},
              ),
              const SplitBar(
                split: {MuscleGroup.chest: 8, MuscleGroup.arms: 3},
              ),
            ],
          ),
          dark: dark,
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      for (final label in ['Sets', 'Weeks', 'Calendar', 'Timeline']) {
        expect(find.bySemanticsLabel(label), findsOneWidget);
      }
      expect(find.bySemanticsLabel('Chest: 12 sets a week, on target'), findsOneWidget);
    });

    testWidgets('long weekly ranges, averages and bands at 320 dp ($theme)', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final now = DateTime(2025, 3, 12, 18);
      Widget weeks(int n) => WeekBarChart(
        weeks: [for (var i = 0; i < n; i++) addDays(weekStart(now), -7 * (n - 1 - i))],
        values: [for (var i = 0; i < n; i++) (i % 5).toDouble()],
        goal: 3,
        semanticLabel: 'Weeks $n',
      );
      final points = trend(60);
      await tester.pumpWidget(
        host(
          Column(
            children: [
              for (final n in [14, 27, 53, 115, 520]) weeks(n),
              TrendChart(
                points: points,
                average: [for (final p in points) p.value - 1],
                showRecords: false,
                semanticLabel: 'Average 60',
              ),
              TrendChart(
                points: trend(2),
                average: const [100, 101],
                showRecords: false,
                semanticLabel: 'Average 2',
              ),
              DotCalendar(
                activity: dayActivity(const []),
                now: now,
                semanticLabel: 'Calendar',
                labelBuilder: (w) => '$w weeks shown',
              ),
              const BalanceBars(
                sets: {MuscleGroup.chest: 5, MuscleGroup.back: 9},
                low: 4,
                high: 8,
              ),
            ],
          ),
          dark: dark,
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      for (final n in [14, 27, 53, 115, 520]) {
        expect(find.bySemanticsLabel('Weeks $n'), findsOneWidget);
      }
      expect(find.bySemanticsLabel('Average 60'), findsOneWidget);
      expect(find.bySemanticsLabel('Average 2'), findsOneWidget);
      // 288 dp of width fit 15 week columns.
      expect(find.bySemanticsLabel('15 weeks shown'), findsOneWidget);
      expect(find.bySemanticsLabel('Chest: 5 sets a week, on target'), findsOneWidget);
    });
  }

  testWidgets('balance bar texts never wrap', (tester) async {
    final font = FontLoader('NunitoSans');
    for (final w in ['Medium', 'Bold']) {
      font.addFont(rootBundle.load('assets/fonts/NunitoSans-$w.ttf'));
    }
    await tester.runAsync(font.load);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    for (final width in [320.0, 360.0, 412.0, 800.0]) {
      for (final scale in [1.0, 1.15, 1.3, 1.5, 2.0]) {
        for (final bold in [false, true]) {
          final reason = '$width dp, text $scale, bold $bold';
          tester.view.physicalSize = Size(width, 2000);
          await tester.pumpWidget(
            host(
              MediaQuery(
                data: MediaQueryData(
                  textScaler: TextScaler.linear(scale),
                  boldText: bold,
                ),
                child: const Padding(
                  padding: EdgeInsets.all(16),
                  child: BalanceBars(
                    sets: {MuscleGroup.hamstrings: 10.5, MuscleGroup.other: 100.5},
                  ),
                ),
              ),
            ),
          );
          expect(tester.takeException(), isNull, reason: reason);
          for (final e in find.byType(RichText).evaluate()) {
            final p = e.renderObject! as RenderParagraph;
            final text = p.text.toPlainText();
            final boxes = p.getBoxesForSelection(
              TextSelection(baseOffset: 0, extentOffset: text.length),
            );
            expect(
              boxes.map((b) => b.top).toSet(),
              hasLength(1),
              reason: '"$text" at $reason',
            );
          }
          // Normal text keeps the label beside its bar, even on small phones.
          if (scale == 1) {
            expect(
              tester.getSize(find.text('Chest')).width,
              lessThan(120),
              reason: reason,
            );
          }
        }
      }
    }
  });

  testWidgets('the calendar label follows the weeks shown', (tester) async {
    Widget calendar() => host(
      DotCalendar(
        activity: dayActivity(const []),
        now: DateTime(2025, 3, 12),
        semanticLabel: 'Calendar',
        labelBuilder: (w) => 'Last $w weeks',
      ),
    );
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    for (final (width, weeks) in [(120.0, 4), (320.0, 15), (1200.0, 26)]) {
      tester.view.physicalSize = Size(width, 800);
      await tester.pumpWidget(calendar());
      expect(find.bySemanticsLabel('Last $weeks weeks'), findsOneWidget);
    }
  });

  testWidgets('a tap near a training day opens it, by touch and by voice', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final opened = <DateTime>[];
    // A Wednesday; the grid ends with this week, Monday on top.
    final now = DateTime(2025, 3, 12);
    await tester.pumpWidget(
      host(
        DotCalendar(
          activity: DayActivity({
            DateTime(2025, 3, 10): 12,
            DateTime(2025, 1, 6): 9,
          }),
          now: now,
          semanticLabel: 'Calendar',
          onTapDay: opened.add,
        ),
      ),
    );
    final grid = tester.getRect(
      find
          .descendant(
            of: find.byType(DotCalendar),
            matching: find.byType(CustomPaint),
          )
          .first,
    );
    // Below Monday: a near miss counts, the middle of Tuesday is Tuesday.
    final cell = (grid.bottom - grid.top - 6 * 3 - 20) / 7;
    expect(cell, greaterThan(14));
    await tester.tapAt(Offset(grid.right - 8, grid.top + 42));
    expect(opened, [DateTime(2025, 3, 10)]);
    // Far from any training day.
    await tester.tapAt(Offset(grid.right - 8, grid.bottom - 8));
    expect(opened, hasLength(1));

    // A screen reader starts at the latest day and steps through them all.
    final node = find.semantics.byLabel('Calendar');
    expect(node.evaluate().single.value, 'Monday 10 March, 12 sets');
    tester.semantics.decrease(node);
    await tester.pump();
    expect(node.evaluate().single.value, 'Monday 6 January, 9 sets');
    tester.semantics.tap(node);
    expect(opened.last, DateTime(2025, 1, 6));
    handle.dispose();
  });

  testWidgets('the muscle split sums up what it can’t color', (tester) async {
    await tester.pumpWidget(
      host(
        const SplitBar(
          split: {
            MuscleGroup.calves: 1,
            MuscleGroup.chest: 9,
            MuscleGroup.back: 8,
            MuscleGroup.biceps: 1.5,
            MuscleGroup.triceps: 3,
            MuscleGroup.core: 2,
            MuscleGroup.quads: 7,
          },
        ),
      ),
    );
    // Largest first, whatever the order they were logged in.
    expect(
      tester.getTopLeft(find.text('Chest')).dx,
      lessThan(tester.getTopLeft(find.text('Back')).dx),
    );
    expect(find.text('Other'), findsOneWidget);
    expect(find.text('Calves'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('dragging shows a tooltip until release', (tester) async {
    int? selected;
    final points = trend(10);
    await tester.pumpWidget(
      host(
        TrendChart(
          points: points,
          semanticLabel: 'Trend',
          tooltip: (i) => 'Point $i',
          onSelect: (i) => selected = i,
        ),
      ),
    );
    await tester.pumpAndSettle();
    final chart = find.byType(TrendChart);
    final gesture = await tester.startGesture(tester.getCenter(chart));
    await gesture.moveBy(const Offset(40, 0));
    await gesture.moveBy(const Offset(20, 0));
    await tester.pump();
    expect(selected, isNotNull);
    expect(find.text('Point $selected'), findsOneWidget);

    await gesture.moveBy(Offset(tester.getSize(chart).width, 0));
    await tester.pump();
    expect(selected, points.length - 1);
    expect(find.text('Point ${points.length - 1}'), findsOneWidget);

    await gesture.up();
    await tester.pump();
    expect(selected, isNull);
    expect(find.textContaining('Point'), findsNothing);
  });

  testWidgets('tapping toggles a pinned tooltip', (tester) async {
    await tester.pumpWidget(
      host(
        TrendChart(
          points: trend(3),
          semanticLabel: 'Trend',
          tooltip: (i) => 'Point $i',
        ),
      ),
    );
    await tester.pumpAndSettle();
    final right = tester.getTopRight(find.byType(TrendChart)) +
        const Offset(-4, 60);
    await tester.tapAt(right);
    await tester.pump();
    expect(find.text('Point 2'), findsOneWidget);
    await tester.tapAt(right);
    await tester.pump();
    expect(find.text('Point 2'), findsNothing);
  });

  testWidgets('a trend shows the best from before its range', (tester) async {
    int? selected = -1;
    Widget chart(List<TrendPoint> points) => host(
      TrendChart(
        points: points,
        semanticLabel: 'Trend',
        describe: (i) => 'Point $i',
        onSelect: (i) => selected = i,
      ),
    );
    final points = [
      TrendPoint(DateTime(2026, 5), 80, best: 120),
      TrendPoint(DateTime(2026, 5, 8), 85, best: 120),
    ];
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(chart(points));
    await tester.pumpAndSettle();
    final axis = tester.widget<AxisChart>(find.byType(AxisChart));
    expect(axis.y.max, greaterThanOrEqualTo(120));

    // A screen reader goes from the latest point to the one before.
    final node = find.semantics.byLabel('Trend');
    expect(node.evaluate().single.value, 'Point 1');
    tester.semantics.decrease(node);
    await tester.pump();
    expect((node.evaluate().single.value, selected), ('Point 0', 0));

    // Other data drops the selection, and the owner hears of it.
    await tester.pumpWidget(chart([...points, TrendPoint(DateTime(2026, 6), 90)]));
    await tester.pumpAndSettle();
    expect((node.evaluate().single.value, selected), ('Point 2', null));
    handle.dispose();
  });
}
