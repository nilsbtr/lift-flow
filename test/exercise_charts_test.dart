import 'package:flutter_test/flutter_test.dart';
import 'package:lift_flow/data/database.dart';
import 'package:lift_flow/data/workout_repository.dart';
import 'package:lift_flow/features/gym/exercise_trend_card.dart';
import 'package:lift_flow/theme/app_theme.dart';
import 'package:lift_flow/widgets/charts/scatter_chart.dart';
import 'package:lift_flow/widgets/charts/trend_chart.dart';
import 'package:material_ui/material_ui.dart';

final _bench = Exercise(
  id: 1,
  name: 'Bench press',
  muscleGroup: MuscleGroup.chest,
  secondaryMuscles: [],
  trackingType: TrackingType.weights,
  loadMode: LoadMode.none,
  equipment: Equipment.barbell,
  perSide: false,
  perDumbbell: false,
  takesPlates: false,
  plateEntry: PlateEntry.total,
  isArchived: false,
  createdAt: DateTime(2026),
);

ExerciseSession _session(int id, int daysAgo, List<(double, int)> sets) {
  final now = DateTime.now();
  final start = DateTime(now.year, now.month, now.day - daysAgo, 18);
  return ExerciseSession(
    Workout(
      id: id,
      name: 'Push',
      startedAt: start,
      endedAt: start.add(const Duration(hours: 1)),
      totalSets: sets.length,
      totalVolumeKg: 0,
      exerciseCount: 1,
    ),
    [
      for (final (i, (kg, reps)) in sets.indexed)
        WorkoutSet(
          id: id * 10 + i,
          workoutExerciseId: id,
          position: i,
          loadKg: kg,
          reps: reps,
          isCompleted: true,
          setType: SetType.normal,
        ),
    ],
  );
}

void main() {
  Future<void> pump(WidgetTester tester, List<ExerciseSession> sessions) async {
    tester.view.physicalSize = const Size(400, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: ListView(
            children: [
              ExerciseCharts(
                exercise: _bench,
                sessions: sessions,
                unit: WeightUnit.kg,
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('sets with the same load on one day are read as one point', (
    tester,
  ) async {
    await pump(tester, [
      _session(2, 2, [(80, 8), (80, 8), (80, 7), (70, 10)]),
      _session(1, 9, [(75, 8)]),
    ]);
    final chart = tester.widget<ScatterChart>(find.byType(ScatterChart));
    // Oldest first, like every chart.
    expect(
      [for (final p in chart.points) (p.value, p.reps.join(' '))],
      [(75.0, '8'), (80.0, '8 8 7'), (70.0, '10')],
    );
    expect(chart.tooltip!(1), startsWith('80 × 8, 8, 7 · '));
    expect(chart.describe!(1), endsWith(', 80 × 8, 8, 7'));
    expect(chart.semanticLabel, startsWith('5 working sets'));
  });

  testWidgets('a range without sessions still offers the other ranges', (
    tester,
  ) async {
    await pump(tester, [
      _session(3, 300, [(80, 8)]),
      _session(2, 310, [(80, 7)]),
      _session(1, 320, [(75, 8)]),
    ]);
    expect(find.byType(TrendChart), findsOneWidget);
    final range = find.widgetWithText(ChoiceChip, '3M');
    final before = tester.getCenter(range);
    await tester.tap(range);
    await tester.pumpAndSettle();
    expect(find.byType(TrendChart), findsNothing);
    expect(find.text('No sessions in this range'), findsOneWidget);
    expect(find.text('Choose a longer range to see a trend.'), findsOneWidget);
    expect(find.text('No sets in this range.'), findsOneWidget);
    // The ranges stay under the finger.
    expect((tester.getCenter(range) - before).dy.abs(), lessThan(24));
    await tester.tap(find.widgetWithText(ChoiceChip, 'All'));
    await tester.pumpAndSettle();
    expect(find.byType(TrendChart), findsOneWidget);
  });

  testWidgets('one session has no ranges to choose from', (tester) async {
    await pump(tester, [
      _session(1, 3, [(75, 8)]),
    ]);
    expect(find.text('Log one more session to see a trend.'), findsOneWidget);
    expect(find.text('All'), findsNothing);
    expect(find.byType(ScatterChart), findsNothing);
  });
}
