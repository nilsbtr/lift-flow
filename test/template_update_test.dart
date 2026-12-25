import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lift_flow/data/database.dart';
import 'package:lift_flow/data/exercise_repository.dart';
import 'package:lift_flow/data/settings_repository.dart';
import 'package:lift_flow/data/template_repository.dart';
import 'package:lift_flow/data/workout_repository.dart';
import 'package:lift_flow/domain/set_plan.dart';
import 'package:lift_flow/domain/template_update.dart';
import 'package:lift_flow/features/workout/finish_summary_sheet.dart';
import 'package:lift_flow/providers.dart';
import 'package:lift_flow/theme/app_theme.dart';
import 'package:material_ui/material_ui.dart';

Exercise exercise(int id, String name) => Exercise(
  id: id,
  name: name,
  muscleGroup: MuscleGroup.chest,
  trackingType: TrackingType.weights,
  loadMode: LoadMode.none,
  isArchived: false,
  createdAt: DateTime(2025),
  equipment: Equipment.barbell,
  perSide: false,
  perDumbbell: false,
  secondaryMuscles: const [],
  takesPlates: false,
  plateEntry: PlateEntry.total,
);

final bench = exercise(1, 'Bench press');
final squat = exercise(2, 'Squat');
final dip = exercise(3, 'Dip');

SetPlan plan(double? kg, {int? reps = 5, SetType type = SetType.normal}) =>
    SetPlan(type: type, loadKg: kg, repsMin: reps);

void main() {
  final warm = plan(40, reps: 10, type: SetType.warmup);
  final template = [
    TemplateItem(
      exercise: bench,
      sets: [warm, plan(80), plan(80), plan(80)],
      supersetGroup: 1,
    ),
    TemplateItem(
      exercise: squat,
      sets: [plan(100), plan(100)],
      restSeconds: 180,
      supersetGroup: 1,
    ),
  ];

  test('what was skipped stays in the plan', () {
    final u = templateUpdate(template, [
      // The warm-up and the last set were skipped, and squats altogether.
      TemplateItem(exercise: bench, sets: [plan(80), plan(80)]),
    ]);
    expect(u.isEmpty, isTrue);
    expect(u.summary, '');
    expect(u.items.map((i) => i.sets), template.map((i) => i.sets));
    expect(u.items.map((i) => i.supersetGroup), [1, 1]);
  });

  test('beaten targets, more sets, a new rest and new exercises', () {
    final u = templateUpdate(template, [
      TemplateItem(
        exercise: bench,
        sets: [warm, plan(82.5), plan(75), plan(80), plan(null), plan(null)],
      ),
      TemplateItem(exercise: squat, sets: [plan(100)], restSeconds: 120),
      TemplateItem(exercise: dip, sets: [plan(null)], supersetGroup: 1),
    ]);
    expect(
      u.summary,
      'adds Dip · 2 more sets · higher target for Bench press · new rest time',
    );
    expect(u.items[0].sets, [
      warm,
      plan(82.5),
      // Missing a target doesn’t lower it, and a new set is like the last one.
      for (var i = 0; i < 4; i++) plan(80),
    ]);
    expect(u.items[1].sets, template[1].sets);
    expect(u.items[1].restSeconds, 120);
    expect(u.items[2].exercise, dip);
    expect(u.items.map((i) => i.supersetGroup), [1, 1, null]);
  });

  test('a plan without targets gets none', () {
    final u = templateUpdate(
      [
        TemplateItem(exercise: bench, sets: const [SetPlan(), SetPlan()]),
      ],
      [
        TemplateItem(
          exercise: bench,
          sets: [
            plan(null, reps: 8),
            plan(null, reps: 8),
            plan(null, reps: 8, type: SetType.drop),
          ],
        ),
      ],
    );
    expect(u.summary, '1 more set');
    expect(u.items.single.sets, const [
      SetPlan(),
      SetPlan(),
      SetPlan(type: SetType.drop),
    ]);
  });

  testWidgets('the finish sheet says what changes and can undo it', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final db = AppDatabase(NativeDatabase.memory());
    final templates = TemplateRepository(db);
    late int tid;
    late UserSettings settings;
    final ids = <int>[];
    await tester.runAsync(() async {
      final exercises = ExerciseRepository(db);
      Future<Exercise> create(String name) => exercises.create(
        name: name,
        muscleGroup: MuscleGroup.chest,
        trackingType: TrackingType.weights,
      );
      final bench = await create('Bench press');
      final row = await create('Row');
      tid = await templates.save(
        name: 'Push',
        items: [
          TemplateItem(exercise: bench, sets: [plan(80), plan(80)]),
          TemplateItem(exercise: row, sets: [plan(60)]),
        ],
      );
      final repo = WorkoutRepository(db);
      for (final kg in [80.0, 85.0]) {
        final id = await repo.start(templateId: tid);
        final set = (await repo.load(id))!.exercises.first.sets.first;
        await repo.writeSets([
          set.copyWith(
            loadKg: Value(kg),
            reps: const Value(5),
            isCompleted: true,
          ),
        ]);
        await repo.finish(id, bodyweightKg: null);
        ids.add(id);
      }
      settings = await SettingsRepository(db).get();
    });
    Future<void> settle() async {
      for (var i = 0; i < 3; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump();
      }
    }

    Future<void> open(int id) async {
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            databaseProvider.overrideWithValue(db),
            initialSettingsProvider.overrideWithValue(settings),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: Scaffold(body: FinishSummarySheet(workoutId: id)),
          ),
        ),
      );
      await settle();
    }

    Future<List<List<SetPlan>>> stored() async => [
      for (final i in (await tester.runAsync(() => templates.get(tid)))!.items)
        i.sets,
    ];

    // Skipping sets is no reason to offer an update.
    await open(ids.first);
    expect(find.text('Workout complete'), findsOneWidget);
    expect(find.textContaining('Update'), findsNothing);
    expect(find.text('Save as template'), findsNothing);

    await open(ids.last);
    const change = 'Push: higher target for Bench press';
    expect(find.text('Changes to $change'), findsOneWidget);
    // Nothing changed in time and sets, so they say nothing.
    expect(find.textContaining('±'), findsNothing);
    final done = tester.getTopLeft(find.text('Done'));
    await tester.tap(find.text('Update template'));
    await settle();
    expect(await stored(), [
      [plan(85), plan(80)],
      [plan(60)],
    ]);
    expect(find.text('Saved to $change'), findsOneWidget);
    expect(tester.getTopLeft(find.text('Done')), done);
    await tester.tap(find.text('Undo'));
    await settle();
    expect(await stored(), [
      [plan(80), plan(80)],
      [plan(60)],
    ]);
    expect(find.text('Changes to $change'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
    await tester.runAsync(db.close);
  });
}
