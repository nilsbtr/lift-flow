import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lift_flow/data/backup_service.dart';
import 'package:lift_flow/data/database.dart';
import 'package:lift_flow/data/equipment_repository.dart';
import 'package:lift_flow/data/exercise_repository.dart';
import 'package:lift_flow/data/settings_repository.dart';
import 'package:lift_flow/data/workout_repository.dart';
import 'package:lift_flow/domain/equipment.dart';
import 'package:lift_flow/domain/loading.dart';
import 'package:lift_flow/domain/units.dart';
import 'package:lift_flow/features/gym/exercise_editor_sheet.dart';
import 'package:lift_flow/features/workout/next_load.dart';
import 'package:lift_flow/features/workout/workout_controller.dart';
import 'package:lift_flow/features/workout/workout_screen.dart';
import 'package:lift_flow/providers.dart';
import 'package:lift_flow/theme/app_theme.dart';
import 'package:lift_flow/widgets/bar_view.dart';
import 'package:material_ui/material_ui.dart';

const kg = WeightUnit.kg;

Exercise exercise({
  Equipment equipment = Equipment.barbell,
  PlateEntry entry = PlateEntry.total,
  bool takesPlates = false,
}) => Exercise(
  id: 1,
  name: 'Lift',
  muscleGroup: MuscleGroup.chest,
  trackingType: TrackingType.weights,
  loadMode: LoadMode.none,
  isArchived: false,
  createdAt: DateTime(2025),
  equipment: equipment,
  perSide: false,
  perDumbbell: false,
  secondaryMuscles: const [],
  takesPlates: takesPlates,
  plateEntry: entry,
);

WorkoutSet set(int id, {double? load, bool done = false}) => WorkoutSet(
  id: id,
  workoutExerciseId: 1,
  position: 0,
  loadKg: load,
  isCompleted: done,
  setType: SetType.normal,
);

void main() {
  group('entries', () {
    final plates = defaultPlatesKg(kg);
    BarSetup bar(PlateEntry entry, [double barKg = 20]) =>
        BarSetup(barKg, plates, entry: entry);

    test('the same bar reads the same however it is entered', () {
      expect(bar(PlateEntry.total).load(100).perSide, [25, 15]);
      expect(bar(PlateEntry.oneSide).load(40).perSide, [25, 15]);
      expect(bar(PlateEntry.oneEnd).load(40).perSide, [25, 15]);
      expect(PlateEntry.total.toTotal(100, 20), 100);
      expect(PlateEntry.oneSide.toTotal(40, 20), 100);
      expect(PlateEntry.oneEnd.toTotal(40, 20), 60);
      for (final e in PlateEntry.values) {
        expect(e.fromTotal(e.toTotal(40, 20), 20), 40, reason: e.name);
      }
    });

    test('what is left over is in the entered weight', () {
      expect(bar(PlateEntry.total).load(101).remainderKg, closeTo(1, 1e-9));
      expect(bar(PlateEntry.oneSide).load(41).remainderKg, closeTo(1, 1e-9));
      expect(bar(PlateEntry.oneSide).load(0).remainderKg, 0);
      expect(bar(PlateEntry.oneSide).describe(0, kg), 'Empty bar');
      expect(bar(PlateEntry.oneSide, 0).describe(0, kg), 'No plates');
      expect(bar(PlateEntry.total).describe(15, kg), 'Lighter than the bar');
    });

    test('lb plates load exactly on one side', () {
      const lb = WeightUnit.lb;
      final setup = BarSetup(
        defaultBarKg(lb),
        defaultPlatesKg(lb),
        entry: PlateEntry.oneSide,
      );
      expect(setup.describe(unitToKg(92.5, lb), lb), '2 $kTimes 45 · 2.5');
    });

    test('the smallest step is one plate where one side is entered', () {
      expect(loadStep(Equipment.barbell, kg, plates), 2.5);
      for (final e in [PlateEntry.oneSide, PlateEntry.oneEnd]) {
        expect(loadStep(Equipment.barbell, kg, plates, e), 1.25);
      }
      expect(loadStep(Equipment.dumbbell, kg, plates), 2.5);
    });

    test('volume counts one side twice', () {
      expect(exercise().doubleLoad, isFalse);
      expect(exercise(entry: PlateEntry.oneSide).doubleLoad, isTrue);
      expect(exercise(entry: PlateEntry.oneEnd).doubleLoad, isFalse);
    });

    test('warm-ups ramp by the loaded bar', () {
      List<double> ramp(PlateEntry entry, double work, double step) => [
        for (final w in DraftExercise(
          id: 1,
          exercise: exercise(entry: entry),
          sets: [set(1, load: work)],
          previous: const [],
          stepKg: step,
          barKg: 20,
        ).warmups())
          w.loadKg,
      ];
      // 20, 50, 70 and 85 kg on the bar, entered as a total or as one side.
      expect(ramp(PlateEntry.total, 100, 2.5), [20, 50, 70, 85]);
      expect(ramp(PlateEntry.oneSide, 40, 1.25), [0, 15, 25, 32.5]);
      // 50, 70 and 85 % of a 60 kg end: 30, 42.5 and 51.25 kg with the bar.
      expect(ramp(PlateEntry.oneEnd, 40, 1.25), [0, 10, 22.5, 31.25]);
    });

    test('the next set is the first open one', () {
      DraftExercise draft(List<WorkoutSet> sets) => DraftExercise(
        id: 1,
        exercise: exercise(),
        sets: sets,
        previous: const [],
      );
      final d = draft([set(1, load: 80, done: true), set(2), set(3, load: 90)]);
      expect(d.nextOpen, 1);
      expect(d.loadAt(1), 80, reason: 'hinted from the set above');
      expect(d.loadAt(2), 90);
      expect(draft([set(1, done: true)]).nextOpen, isNull);
      expect(draft([set(1)]).loadAt(0), isNull);
    });
  });

  test('plates keep to their sleeve and grow with their weight', () {
    expect(plateWidth(100, 0), 0);
    expect(plateWidth(100, 1), 15);
    expect(plateWidth(100, 40) * 40, closeTo(100, 1e-9));
    final shares = [
      for (final p in const [1.25, 2.5, 5.0, 10.0, 20.0, 25.0]) plateShare(p),
    ];
    expect(shares, [...shares]..sort());
    expect(plateShare(25), 1);
    expect(plateShare(50), 1);
  });

  group('repository', () {
    late AppDatabase db;
    late ExerciseRepository exercises;
    setUp(() {
      db = AppDatabase(NativeDatabase.memory());
      exercises = ExerciseRepository(db);
    });
    tearDown(() => db.close());

    Future<Exercise> create(
      Equipment q, {
      TrackingType type = TrackingType.weights,
      int? customId,
      bool takesPlates = false,
      PlateEntry entry = PlateEntry.oneSide,
    }) => exercises.create(
      name: 'Lift ${q.name} ${type.name} $takesPlates',
      muscleGroup: MuscleGroup.chest,
      trackingType: type,
      equipment: q,
      customEquipmentId: customId,
      takesPlates: takesPlates,
      plateEntry: entry,
    );

    test('only plate-loaded exercises keep an entry', () async {
      (bool, PlateEntry) of(Exercise e) => (e.takesPlates, e.plateEntry);
      const side = PlateEntry.oneSide;
      const total = PlateEntry.total;
      expect(of(await create(Equipment.barbell)), (false, side));
      expect(of(await create(Equipment.machine, takesPlates: true)), (
        true,
        side,
      ));
      expect(of(await create(Equipment.machine)), (false, total));
      expect(of(await create(Equipment.dumbbell, takesPlates: true)), (
        false,
        total,
      ));
      expect(
        of(await create(Equipment.barbell, type: TrackingType.bodyweight)),
        (false, total),
      );
      final trap = await EquipmentRepository(db)
          .save(name: 'Trap bar', barWeightKg: 25);
      expect(of(await create(Equipment.other, customId: trap.id)), (
        false,
        side,
      ));
    });

    test('a plate-loaded machine has no bar', () async {
      final s = await SettingsRepository(db).get();
      final press = exercise(equipment: Equipment.machine, takesPlates: true);
      expect(loadingOf(press, s, const {}), (barKg: 0.0, stepKg: 2.5));
      final stack = exercise(equipment: Equipment.machine);
      expect(loadingOf(stack, s, const {}).barKg, isNull);
      final side = exercise(entry: PlateEntry.oneSide);
      expect(loadingOf(side, s, const {}), (barKg: 20.0, stepKg: 1.25));
    });

    test('changing the entry recalculates volume', () async {
      final e = await create(Equipment.barbell, entry: PlateEntry.total);
      final repo = WorkoutRepository(db);
      final id = await repo.start();
      final (_, sets) = await repo.addExercise(id, e.id, position: 0);
      await repo.writeSets([
        sets[0].copyWith(
          loadKg: const Value(40),
          reps: const Value(10),
          isCompleted: true,
        ),
      ]);
      await repo.finish(id, bodyweightKg: null);
      Future<double> volume({PlateEntry? entry, Equipment? equipment}) async {
        await exercises.update(
          e.id,
          name: e.name,
          muscleGroup: e.muscleGroup,
          trackingType: e.trackingType,
          loadMode: e.loadMode,
          equipment: equipment,
          plateEntry: entry,
        );
        final stored = (await repo.load(id))!.workout.totalVolumeKg;
        final facts = await repo.setFacts([e.id]);
        expect(facts.single.volume, stored);
        return stored;
      }

      expect(await volume(entry: PlateEntry.oneSide), 800);
      expect(await volume(), 800, reason: 'left out keeps it');
      expect(await volume(entry: PlateEntry.oneEnd), 400);
      expect(await volume(entry: PlateEntry.oneSide), 800);
      // A dumbbell takes no plates, so the entry goes.
      expect(await volume(equipment: Equipment.dumbbell), 400);
    });

    test('backups carry the plates, older ones default', () async {
      await create(Equipment.machine, takesPlates: true);
      final backup = BackupService(db);
      final bytes = await backup.export();
      await backup.deleteAll();
      await backup.import(bytes);
      final e = await db.select(db.exercises).getSingle();
      expect((e.takesPlates, e.plateEntry), (true, PlateEntry.oneSide));

      final json = jsonDecode(utf8.decode(bytes)) as Map<String, Object?>;
      Uint8List encode() => Uint8List.fromList(utf8.encode(jsonEncode(json)));
      final raw =
          (json['exercises']! as List<Object?>).single! as Map<String, Object?>;
      raw['plateEntry'] = 'half';
      expect(
        () => parseBackup(encode()),
        throwsA(isA<BackupFormatException>()),
      );
      raw
        ..remove('takesPlates')
        ..remove('plateEntry');
      json['version'] = 5;
      final old = parseBackup(encode()).exercises.single;
      expect(
        (old.takesPlates.value, old.plateEntry.value),
        (false, PlateEntry.total),
      );
    });
  });

  group('widgets', () {
    late AppDatabase db;
    late UserSettings settings;
    late int id;

    /// A live workout with one exercise per case, its two sets 10 kg apart.
    Future<void> seed(
      WidgetTester tester,
      List<(Equipment, PlateEntry, double)> cases,
    ) => tester.runAsync(() async {
      db = AppDatabase(NativeDatabase.memory());
      final repo = WorkoutRepository(db);
      await SettingsRepository(db).write(
        const AppSettingsCompanion(
          autoStartRest: Value(false),
          setMenuHintSeen: Value(true),
        ),
      );
      settings = await SettingsRepository(db).get();
      id = await repo.start();
      for (final (i, (q, entry, load)) in cases.indexed) {
        final e = await ExerciseRepository(db).create(
          name: 'Lift $i',
          muscleGroup: MuscleGroup.chest,
          trackingType: TrackingType.weights,
          equipment: q,
          takesPlates: q == Equipment.machine,
          plateEntry: entry,
        );
        final (_, sets) = await repo.addExercise(
          id,
          e.id,
          position: i,
          sets: 2,
        );
        await repo.writeSets([
          for (final (n, s) in sets.indexed)
            s.copyWith(loadKg: Value(load + 10 * n), reps: const Value(5)),
        ]);
      }
    });

    Widget app(double scale, {ThemeData? theme, Widget? home}) => ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(db),
        initialSettingsProvider.overrideWithValue(settings),
      ],
      child: MaterialApp(
        theme: theme ?? AppTheme.light(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: home ?? WorkoutScreen(workoutId: id),
      ),
    );

    Future<void> settle(WidgetTester tester) async {
      await tester.runAsync(pumpEventQueue);
      await tester.pumpAndSettle();
    }

    Future<void> close(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(() async {
        await pumpEventQueue();
        await db.close();
      });
    }

    void view(WidgetTester tester, Size size) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
    }

    testWidgets('the bar follows the next open set', (tester) async {
      view(tester, const Size(411, 1200));
      await seed(tester, [(Equipment.barbell, PlateEntry.total, 100)]);
      await tester.pumpWidget(app(1));
      await settle(tester);
      expect(find.text('Next: Set 1'), findsOneWidget);
      expect(find.text('100 kg'), findsOneWidget);
      expect(tester.getSize(find.byType(NextLoad)).height, lessThan(56));
      expect(
        find.bySemanticsLabel('Next: Set 1 · 100 kg. Per side: 25 · 15'),
        findsOneWidget,
      );

      await tester.enterText(find.byType(TextField).first, '60');
      await settle(tester);
      expect(find.text('60 kg'), findsOneWidget);
      expect(
        find.bySemanticsLabel('Next: Set 1 · 60 kg. Per side: 20'),
        findsOneWidget,
      );

      await tester.tap(find.byTooltip('Complete set').first);
      await settle(tester);
      expect(find.text('Next: Set 2'), findsOneWidget);
      expect(find.text('110 kg'), findsOneWidget);
      await tester.tap(find.byTooltip('Complete set').first);
      await settle(tester);
      expect(find.byType(BarView), findsNothing);
      await close(tester);
    });

    testWidgets('what is left over says what it counts', (tester) async {
      view(tester, const Size(411, 1400));
      await seed(tester, [
        (Equipment.barbell, PlateEntry.total, 101),
        (Equipment.barbell, PlateEntry.oneSide, 21),
        (Equipment.barbell, PlateEntry.total, 21.5),
      ]);
      await tester.pumpWidget(app(1));
      await settle(tester);
      expect(find.text('1 kg left over'), findsOneWidget);
      expect(find.text('1 kg left over per side'), findsOneWidget);
      expect(find.text('1.5 kg left over'), findsOneWidget);
      await close(tester);
    });

    testWidgets('each way to enter a load reads right', (tester) async {
      view(tester, const Size(411, 2400));
      await seed(tester, [
        (Equipment.barbell, PlateEntry.oneSide, 40),
        (Equipment.barbell, PlateEntry.oneEnd, 40),
        (Equipment.machine, PlateEntry.oneSide, 60),
        (Equipment.dumbbell, PlateEntry.total, 20),
      ]);
      await tester.pumpWidget(app(1));
      await settle(tester);
      for (final label in [
        'Next: Set 1 · 40 kg per side · 100 kg total. Per side: 25 · 15',
        'Next: Set 1 · 40 kg on one end. One end: 25 · 15',
        'Next: Set 1 · 60 kg per side · 120 kg total. Per side: 2 × 25 · 10',
      ]) {
        expect(find.bySemanticsLabel(label), findsOneWidget);
      }
      for (final detail in ['100 kg total', '40 kg', '120 kg total']) {
        expect(find.text(detail), findsOneWidget);
      }
      expect(find.byType(BarView), findsNWidgets(3), reason: 'no dumbbell');
      expect(find.text('KG / SIDE'), findsNWidgets(2));

      await tester.tap(find.text('1').at(1));
      await settle(tester);
      expect(find.text('Plates on one end'), findsOneWidget);
      expect(find.byType(BarView), findsNWidgets(4));
      await close(tester);
    });

    testWidgets('replacing with another entry clears the loads', (
      tester,
    ) async {
      view(tester, const Size(411, 1200));
      await seed(tester, [(Equipment.barbell, PlateEntry.total, 100)]);
      await tester.pumpWidget(app(1));
      await settle(tester);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(WorkoutScreen)),
      );
      DraftExercise ex() => container
          .read(workoutEditorProvider(id))
          .requireValue
          .exercises
          .single;
      await tester.runAsync(() async {
        final press = await ExerciseRepository(db).create(
          name: 'Leg press',
          muscleGroup: MuscleGroup.quads,
          trackingType: TrackingType.weights,
          equipment: Equipment.machine,
          takesPlates: true,
          plateEntry: PlateEntry.oneSide,
        );
        final editor = container.read(workoutEditorProvider(id).notifier);
        expect(await editor.replaceExercise(ex().id, press), isNotNull);
      });
      await settle(tester);
      expect(ex().barKg, 0);
      expect(ex().sets.every((s) => s.loadKg == null), isTrue);
      expect(find.byType(BarView), findsNothing, reason: 'no weight yet');
      await close(tester);
    });

    for (final theme in [AppTheme.light(), AppTheme.dark()]) {
      testWidgets('fits 320 dp at text scale 2, ${theme.brightness.name}', (
        tester,
      ) async {
        view(tester, const Size(320, 4000));
        await seed(tester, [
          (Equipment.barbell, PlateEntry.total, 478.75),
          (Equipment.szBar, PlateEntry.total, 5),
          (Equipment.machine, PlateEntry.oneSide, 999),
          (Equipment.barbell, PlateEntry.oneEnd, 0),
        ]);
        await tester.pumpWidget(app(2, theme: theme));
        await settle(tester);
        expect(tester.takeException(), isNull);
        expect(find.text('Lighter than the bar'), findsOneWidget);
        expect(find.text('Empty bar'), findsOneWidget);
        // Too many plates for their labels, so they are written out.
        expect(find.text('9 × 25 · 2.5 · 1.25'), findsOneWidget);
        await close(tester);
      });
    }

    testWidgets('a past workout shows no next load', (tester) async {
      view(tester, const Size(411, 1200));
      await seed(tester, [(Equipment.barbell, PlateEntry.total, 100)]);
      await tester.runAsync(
        () => db
            .update(db.workouts)
            .write(WorkoutsCompanion(endedAt: Value(DateTime.now()))),
      );
      await tester.pumpWidget(app(1));
      await settle(tester);
      expect(find.byType(TextField), findsWidgets);
      expect(find.byType(BarView), findsNothing);
      await close(tester);
    });

    testWidgets('the editor asks how plates are entered', (tester) async {
      view(tester, const Size(320, 640));
      await tester.runAsync(() async {
        db = AppDatabase(NativeDatabase.memory());
        settings = await SettingsRepository(db).get();
      });
      Exercise? saved;
      await tester.pumpWidget(
        app(
          1,
          home: Builder(
            builder: (context) => Scaffold(
              body: FilledButton(
                onPressed: () => unawaited(
                  showExerciseEditor(context).then((e) => saved = e),
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      Future<void> tap(Finder f) async {
        await tester.ensureVisible(f);
        await tester.pumpAndSettle();
        await tester.tap(f);
        await tester.pumpAndSettle();
      }

      await tester.enterText(find.byType(TextField).first, 'Zercher thing');
      await tap(find.text('Main muscle'));
      await tap(find.widgetWithText(ListTile, 'Quads'));

      final options = find.text('Weight you enter'.toUpperCase());
      expect(options, findsNothing);
      await tap(find.widgetWithText(ChoiceChip, 'Barbell'));
      expect(options, findsOneWidget);
      expect(find.text('The bar and all plates.'), findsOneWidget);
      expect(find.text('Loaded with plates'), findsNothing);
      await tap(find.widgetWithText(ChoiceChip, 'Machine'));
      expect(options, findsNothing);
      await tap(find.text('Loaded with plates'));
      expect(find.text('All plates together.'), findsOneWidget);
      await tap(find.widgetWithText(ChoiceChip, 'Per side'));
      expect(
        find.text('The plates on one side. Volume counts the plates of both.'),
        findsOneWidget,
      );
      await tap(find.text('Create'));
      await settle(tester);
      expect(
        (saved?.takesPlates, saved?.plateEntry),
        (true, PlateEntry.oneSide),
      );
      expect(tester.takeException(), isNull);
      await close(tester);
    });
  });
}
