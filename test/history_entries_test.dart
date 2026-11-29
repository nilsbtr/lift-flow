import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:lift_flow/data/database.dart';
import 'package:lift_flow/data/workout_repository.dart';
import 'package:lift_flow/domain/records.dart';
import 'package:lift_flow/domain/stats.dart';
import 'package:lift_flow/domain/units.dart';
import 'package:lift_flow/theme/app_icons.dart';
import 'package:lift_flow/theme/app_theme.dart';
import 'package:lift_flow/widgets/common.dart';
import 'package:lift_flow/widgets/exercise_entry_card.dart';
import 'package:lift_flow/widgets/set_list.dart';
import 'package:material_ui/material_ui.dart';

Exercise exercise({
  TrackingType type = TrackingType.weights,
  LoadMode mode = LoadMode.none,
}) => Exercise(
  id: 1,
  name: 'Bench press',
  muscleGroup: MuscleGroup.chest,
  trackingType: type,
  loadMode: mode,
  isArchived: false,
  createdAt: DateTime(2026),
  equipment: Equipment.none,
  perSide: false,
  perDumbbell: false,
  secondaryMuscles: const [],
  takesPlates: false,
  plateEntry: PlateEntry.total,
);

WorkoutSet set(
  int id,
  double? load,
  int? reps, {
  SetType type = SetType.normal,
  double? rpe,
  String? note,
  int? seconds,
  double? metres,
}) => WorkoutSet(
  id: id,
  workoutExerciseId: 1,
  position: id,
  loadKg: load,
  reps: reps,
  isCompleted: true,
  setType: type,
  rpe: rpe,
  note: note,
  durationSeconds: seconds,
  distanceM: metres,
);

ExerciseSession session(int day, List<WorkoutSet> sets) => ExerciseSession(
  Workout(
    id: day,
    name: 'Workout $day',
    startedAt: DateTime(2026, 10, day, 18),
    endedAt: DateTime(2026, 10, day, 19),
    totalSets: sets.length,
    totalVolumeKg: 0,
    exerciseCount: 1,
  ),
  sets,
);

void main() {
  test('setParts splits off the load and gives weights their unit', () {
    SetParts parts(
      TrackingType type,
      LoadMode mode,
      double? load,
      int? reps, {
      int? seconds,
      double? metres,
    }) => setParts(
      type: type,
      mode: mode,
      loadKg: load,
      reps: reps,
      durationSeconds: seconds,
      distanceM: metres,
      unit: WeightUnit.kg,
    );
    const weights = TrackingType.weights;
    const body = TrackingType.bodyweight;
    SetParts of(String? load, String? unit, String value) =>
        (load: load, loadUnit: unit, value: value);
    expect(parts(weights, LoadMode.none, 80, 8), of('80', 'kg', '8'));
    expect(parts(weights, LoadMode.none, null, 8), of('–', null, '8'));
    expect(parts(body, LoadMode.added, null, 12), of('BW', null, '12'));
    expect(parts(body, LoadMode.added, 10, 6), of('+10', 'kg', '6'));
    expect(
      parts(body, LoadMode.assisted, -20, 6),
      of('${kMinus}20', 'kg', '6'),
    );
    expect(
      parts(TrackingType.duration, LoadMode.none, null, null, seconds: 90),
      of(null, null, '1:30'),
    );
    expect(
      parts(TrackingType.distance, LoadMode.added, 40, null, metres: 30),
      of('40', 'kg', '30 m'),
    );
  });

  group('records', () {
    final sessions = [
      // Newest first, as the repository gives them.
      session(16, [set(7, 85, 5), set(8, 85, 6), set(9, 85, 6)]),
      session(9, [
        set(4, 200, 5, type: SetType.warmup),
        set(5, 85, 1),
        set(6, 80, 8),
      ]),
      session(2, [set(1, 80, 5), set(2, 82.5, 3)]),
    ];

    test('go to the first set with the session’s best', () {
      expect(sessionRecords(exercise(), sessions), {
        5: {PrKind.heaviest},
        6: {PrKind.e1rm},
        8: {PrKind.e1rm},
      });
    });

    test('match the workout’s PRs, whatever the order of sessions', () {
      final facts = sessionFacts(exercise(), sessions);
      final records = sessionRecords(exercise(), sessions.reversed);
      for (final s in sessions) {
        expect(
          {for (final set in s.sets) ...?records[set.id]},
          computePrs(facts, s.workout.id)[1] ?? <PrKind>{},
        );
      }
    });

    test('of a pace match too', () {
      final run = exercise(type: TrackingType.distance);
      final runs = [
        session(2, [set(1, null, null, metres: 5000, seconds: 1700)]),
        session(9, [
          set(2, null, null, metres: 5000, seconds: 1690),
          set(3, null, null, metres: 5000, seconds: 1650),
          set(4, null, null, metres: 1000, seconds: 400),
        ]),
      ];
      expect(sessionRecords(run, runs), {
        3: {PrKind.bestPace},
      });
      expect(computePrs(sessionFacts(run, runs), 9)[1], {PrKind.bestPace});
    });

    test('the trend is the change since the session before', () {
      final trends = sessionTrends(sessionFacts(exercise(), sessions));
      expect(trends[2]!.metric, TrendMetric.e1rm);
      expect(trends[2]!.delta, isNull);
      expect(trends[9]!.value, closeTo(80 * (1 + 8 / 30), 1e-9));
      expect(
        trends[9]!.delta,
        closeTo(80 * (1 + 8 / 30) - 80 * (1 + 5 / 30), 1e-9),
      );
      expect(sessionTrends(const []), isEmpty);
    });
  });

  group('widgets', () {
    Future<void> pump(
      WidgetTester tester,
      Widget child, {
      double width = 400,
      double scale = 1,
      bool dark = false,
    }) async {
      tester.view.physicalSize = Size(width, 1600);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(
        MaterialApp(
          theme: dark ? AppTheme.dark() : AppTheme.light(),
          home: Scaffold(body: ListView(children: [child])),
        ),
      );
      expect(tester.takeException(), isNull);
    }

    final sets = [
      set(1, 40, 10, type: SetType.warmup),
      set(2, 102.5, 8, rpe: 8, note: 'Paused'),
      set(3, 9, 6, type: SetType.drop, rpe: 9.5),
    ];

    SetList list() => SetList(
      exercise: exercise(),
      sets: sets,
      unit: WeightUnit.kg,
      effort: EffortMode.rpe,
      records: const {
        2: {PrKind.heaviest, PrKind.e1rm},
      },
    );

    /// Where the times sign of each set is.
    List<double> signs(WidgetTester tester) => [
      for (final e in find.textContaining(kTimes).evaluate())
        () {
          final box = tester.renderObject<RenderParagraph>(
            find.descendant(
              of: find.byElementPredicate((x) => x == e),
              matching: find.byType(RichText),
            ),
          );
          final i = box.text.toPlainText().indexOf(kTimes);
          final r = box
              .getBoxesForSelection(
                TextSelection(baseOffset: i, extentOffset: i + 1),
              )
              .single;
          return box.localToGlobal(Offset(r.left, 0)).dx;
        }(),
    ];

    testWidgets('a set list lines up its loads and names what it shows', (
      tester,
    ) async {
      await pump(tester, list());
      final x = signs(tester);
      expect(x, hasLength(3));
      expect(x[1], closeTo(x[0], 1));
      expect(x[2], closeTo(x[0], 1));
      expect(find.text('Warm-up'), findsOneWidget);
      expect(find.text('Drop set · RPE 9.5'), findsOneWidget);
      expect(find.byType(AppIcon), findsOneWidget);
      expect(
        find.bySemanticsLabel(
          RegExp(
            'Set 1, 102.5 kg $kTimes 8, RPE 8, Record: Heaviest, '
            'Record: Best e1RM, Paused',
          ),
        ),
        findsOneWidget,
      );
    });

    testWidgets('loads start at the left where a lined up set would break', (
      tester,
    ) async {
      await pump(tester, list(), width: 240, scale: 2);
      final x = signs(tester);
      expect(x[2], lessThan(x[1]));
    });

    for (final dark in [false, true]) {
      for (final (width, scale) in [(320.0, 2.0), (320.0, 1.0), (640.0, 1.3)]) {
        testWidgets('an entry fits at $width, ×$scale, dark $dark', (
          tester,
        ) async {
          var taps = 0;
          await pump(
            tester,
            ExerciseEntryCard(
              title: 'Fri, 23 Oct 2026',
              support: 'Push day',
              exercise: exercise(),
              sets: sets,
              unit: WeightUnit.kg,
              effort: EffortMode.rpe,
              trend: (metric: TrendMetric.e1rm, value: 129.8, delta: 2.5),
              records: const {
                2: {PrKind.heaviest},
                // A set of another entry.
                99: {PrKind.mostReps},
              },
              tag: const Tag('Superset · 1 of 2', color: Colors.blue),
              note: 'Slow',
              onTap: () => taps++,
            ),
            width: width,
            scale: scale,
            dark: dark,
          );
          expect(find.textContaining('129.8\u00A0kg  +2.5\u00A0kg'), findsOne);
          expect(find.widgetWithText(Tag, 'Heaviest'), findsOneWidget);
          expect(find.widgetWithText(Tag, 'Most reps'), findsNothing);
          expect(find.text('Superset · 1 of 2'), findsOneWidget);
          expect(find.text('Slow'), findsOneWidget);
          await tester.tap(find.text('Push day'));
          expect(taps, 1);
        });
      }
    }

    testWidgets('an entry that leads nowhere has no chevron, and an unchanged '
        'value no change', (tester) async {
      await pump(
        tester,
        ExerciseEntryCard(
          title: 'Fri, 23 Oct 2026',
          exercise: exercise(),
          sets: sets,
          unit: WeightUnit.lb,
          effort: EffortMode.off,
          trend: (metric: TrendMetric.heaviest, value: 100, delta: 0),
        ),
      );
      expect(find.byType(AppIcon), findsNothing);
      expect(find.text('Heaviest 220.46\u00A0lb'), findsOneWidget);
      expect(find.textContaining('RPE'), findsNothing);
    });
  });
}
