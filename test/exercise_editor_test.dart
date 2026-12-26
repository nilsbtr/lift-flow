import 'dart:async';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lift_flow/data/database.dart';
import 'package:lift_flow/data/equipment_repository.dart';
import 'package:lift_flow/data/exercise_repository.dart';
import 'package:lift_flow/data/settings_repository.dart';
import 'package:lift_flow/data/template_repository.dart';
import 'package:lift_flow/data/workout_repository.dart';
import 'package:lift_flow/domain/set_plan.dart';
import 'package:lift_flow/features/gym/exercise_editor_screen.dart';
import 'package:lift_flow/features/gym/exercise_setup.dart';
import 'package:lift_flow/features/gym/exercise_summary.dart';
import 'package:lift_flow/features/workout/workout_screen.dart';
import 'package:lift_flow/providers.dart';
import 'package:lift_flow/theme/app_theme.dart';
import 'package:lift_flow/widgets/adaptive.dart';
import 'package:lift_flow/widgets/body_map.dart';
import 'package:lift_flow/widgets/picture_tile.dart';
import 'package:lift_flow/widgets/section_label.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  late AppDatabase db;
  late ExerciseRepository exercises;
  late WorkoutRepository workouts;
  tearDown(() => db.close());

  Future<void> settle(WidgetTester tester) async {
    await tester.runAsync(pumpEventQueue);
    await tester.pumpAndSettle();
  }

  // The database closes in tearDown: here it would wait for its streams.
  Future<void> close(WidgetTester tester) async {
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> tap(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await settle(tester);
  }

  Future<void> pumpApp(
    WidgetTester tester,
    Widget home, {
    Size size = const Size(411, 890),
    double scale = 1,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late UserSettings settings;
    late Map<int, CustomEquipment> custom;
    await tester.runAsync(() async {
      settings = await SettingsRepository(db).get();
      custom = await EquipmentRepository(db).all();
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          initialSettingsProvider.overrideWithValue(settings),
          initialCustomEquipmentProvider.overrideWithValue(custom),
        ],
        child: MaterialApp(
          theme: AppTheme.dark(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: AdaptiveTheme(child: child!),
          ),
          home: home,
        ),
      ),
    );
    await settle(tester);
  }

  /// Opens the editor, of what [seed] creates if anything. Returns what it
  /// saved.
  Future<Exercise? Function()> open(
    WidgetTester tester, {
    Future<Exercise?> Function()? seed,
    String? name,
    double? bodyweightKg = 80,
    Size size = const Size(411, 890),
    double scale = 1,
  }) async {
    Exercise? existing;
    await tester.runAsync(() async {
      db = AppDatabase(NativeDatabase.memory());
      exercises = ExerciseRepository(db);
      workouts = WorkoutRepository(db);
      await SettingsRepository(db)
          .write(AppSettingsCompanion(bodyweightKg: Value(bodyweightKg)));
      existing = await seed?.call();
    });
    Exercise? saved;
    await pumpApp(
      tester,
      Builder(
        builder: (context) => Scaffold(
          body: FilledButton(
            onPressed: () => unawaited(
              showExerciseEditor(
                context,
                existing: existing,
                initialName: name,
              ).then((e) => saved = e),
            ),
            child: const Text('Open'),
          ),
        ),
      ),
      size: size,
      scale: scale,
    );
    await tap(tester, find.text('Open'));
    return () => saved;
  }

  Future<Exercise> create(
    TrackingType type, {
    String name = 'Move',
    MuscleGroup muscle = MuscleGroup.core,
    LoadMode mode = LoadMode.none,
    Equipment equipment = Equipment.none,
    PlateEntry entry = PlateEntry.total,
  }) => exercises.create(
    name: name,
    muscleGroup: muscle,
    trackingType: type,
    loadMode: mode,
    equipment: equipment,
    plateEntry: entry,
  );

  Future<void> log(Exercise e, List<double?> loads, {int reps = 8}) async {
    final id = await workouts.start();
    final (_, sets) = await workouts.addExercise(
      id,
      e.id,
      position: 0,
      sets: loads.length,
    );
    await workouts.writeSets([
      for (final (i, kg) in loads.indexed)
        sets[i].copyWith(
          loadKg: Value(kg),
          reps: Value(reps),
          isCompleted: true,
        ),
    ]);
    await workouts.finish(id, bodyweightKg: 80);
  }

  Finder tile(String title) => find.widgetWithText(PictureTile, title);
  Finder chip(String label) => find.widgetWithText(ChoiceChip, label);
  Finder button(String label) => find.widgetWithText(FilledButton, label);
  Finder half(String text) =>
      find.descendant(of: find.byType(LoggedCard), matching: find.text(text));

  List<PictureTile> tiles(WidgetTester tester) => [
    ...tester.widgetList<PictureTile>(find.byType(PictureTile)),
  ];
  List<String> enabled(WidgetTester tester) => [
    for (final t in tiles(tester))
      if (t.onTap != null) t.title,
  ];
  List<String> selected(WidgetTester tester) => [
    for (final t in tiles(tester))
      if (t.selected) t.title,
  ];
  List<String> notices(WidgetTester tester) => [
    for (final h in tester.widgetList<HintText>(find.byType(HintText)))
      if (h.notice) h.text,
  ];

  Future<void> name(WidgetTester tester, String text) async {
    await tester.enterText(find.byType(TextField).first, text);
    await settle(tester);
  }

  group('a new exercise', () {
    testWidgets('that its name explains needs no question', (tester) async {
      final saved = await open(tester);
      expect(find.byType(SetupStrip), findsNothing);
      expect(tester.widget<FilledButton>(button('Next')).onPressed, isNull);
      await name(tester, ' Weighted  pull-up');
      expect(find.byType(SetupStrip), findsOneWidget);
      await tester.testTextInput.receiveAction(TextInputAction.next);
      await settle(tester);

      expect(find.text('New exercise'), findsOneWidget);
      expect(half('Bodyweight'), findsOneWidget);
      expect(find.text('Also biceps'), findsOneWidget);
      await tap(tester, button('Create'));
      final e = saved()!;
      expect(
        (e.name, e.trackingType, e.loadMode, e.muscleGroup),
        (
          'Weighted pull-up',
          TrackingType.bodyweight,
          LoadMode.added,
          MuscleGroup.back,
        ),
      );
      await close(tester);
    });

    testWidgets('is asked step by step (narrow, large text)', (tester) async {
      final saved = await open(
        tester,
        name: 'Zercher thing',
        size: const Size(320, 640),
        scale: 2,
      );
      // A name from the search is taken over.
      expect(find.text('What do you use?'), findsOneWidget);
      expect(selected(tester), isEmpty);
      await tap(tester, tile('Dumbbell'));
      expect(find.text('What does one rep look like?'), findsOneWidget);
      expect(selected(tester), isEmpty);
      await tap(tester, tile('Two, one leg at a time'));

      expect(find.text('Which muscles work?'), findsOneWidget);
      expect(tester.widget<FilledButton>(button('Next')).onPressed, isNull);
      await tap(tester, chip('Quads'));
      await tap(tester, find.text('Also works'));
      await tap(tester, chip('Glutes'));
      await tap(tester, chip('Calves'));
      await tap(tester, chip('Calves'));
      await tap(tester, button('Next'));

      expect(half('Two dumbbells'), findsOneWidget);
      expect(half('Weight of one'), findsOneWidget);
      expect(half('Reps per side'), findsOneWidget);
      expect(
        find.text('Volume counts both dumbbells, for each side.'),
        findsOneWidget,
      );
      await tap(tester, button('Create'));
      final e = saved()!;
      expect(
        (e.equipment, e.perDumbbell, e.perSide, e.muscleGroup),
        (Equipment.dumbbell, true, true, MuscleGroup.quads),
      );
      expect(e.secondaryMuscles, [MuscleGroup.glutes]);
      await close(tester);
    });

    testWidgets('goes back one question, and asks before it is lost', (
      tester,
    ) async {
      await open(tester);
      await name(tester, 'Bench press');
      await tap(tester, button('Next'));
      expect(
        [
          for (final t in tiles(tester))
            if (t.likely) t.title,
        ],
        ['Barbell'],
      );
      await tap(tester, tile('Dumbbell'));
      await tester.binding.handlePopRoute();
      await settle(tester);
      expect(find.text('What do you use?'), findsOneWidget);
      expect(selected(tester), ['Dumbbell']);
      await tap(tester, find.byType(BackButton));
      expect(find.text('What is it called?'), findsOneWidget);
      expect(find.widgetWithText(TextField, 'Bench press'), findsOneWidget);

      await tap(tester, find.byType(CloseButton));
      expect(find.byType(AlertDialog), findsOneWidget);
      await tap(tester, find.text('Cancel'));
      expect(find.text('What is it called?'), findsOneWidget);
      // Another name asks for its own equipment, the answer stays.
      await name(tester, 'Bench dip');
      await tap(tester, button('Next'));
      expect(find.text('What does one rep look like?'), findsOneWidget);
      await close(tester);
    });

    testWidgets('can’t have the name of another one', (tester) async {
      await open(
        tester,
        seed: () async {
          await create(TrackingType.weights, name: 'Bench press');
          return null;
        },
      );
      await name(tester, 'bench press');
      await tap(tester, button('Next'));
      expect(
        find.text('You already have an exercise with this name'),
        findsOneWidget,
      );
      expect(find.text('What is it called?'), findsOneWidget);
      await name(tester, 'Pull-up');
      await tap(tester, button('Next'));
      await name(tester, 'Bench press');
      await tap(tester, button('Create'));
      expect(
        find.text('You already have an exercise with this name'),
        findsOneWidget,
      );
      await name(tester, '');
      await tap(tester, button('Create'));
      expect(find.text('Give it a name'), findsOneWidget);
      await close(tester);
    });

    testWidgets('of cardio skips the muscles and has its own distance', (
      tester,
    ) async {
      final saved = await open(tester, name: 'Lake lap');
      await tap(tester, tile('Cardio'));
      expect(enabled(tester), ['Distance', 'Time', 'Distance and weight']);
      await tap(tester, tile('Distance'));
      expect(half('In kilometers'), findsOneWidget);
      await tap(tester, half('Distance'));
      expect(chip('Kilometers'), findsOneWidget);
      expect(tile('One side at a time'), findsNothing);
      await tap(tester, chip('Meters'));
      await tap(tester, button('Done'));
      expect(half('In meters'), findsOneWidget);
      await tap(tester, button('Create'));
      final e = saved()!;
      expect(
        (e.trackingType, e.distanceUnit, e.muscleGroup),
        (TrackingType.distance, DistanceUnit.m, MuscleGroup.other),
      );
      await close(tester);
    });

    testWidgets('of cardio can have a muscle', (tester) async {
      final saved = await open(tester, name: 'Lake lap');
      await tap(tester, tile('Cardio'));
      await tap(tester, tile('Time'));
      expect(find.byType(MusclesCard), findsNothing);
      await tap(tester, find.text('Add muscles'));
      // None of them is the main one.
      expect(find.text('Main muscle'), findsNothing);
      await tap(tester, chip('Quads'));
      await tap(tester, chip('Glutes'));
      await tap(tester, button('Done'));
      expect(find.text('Quads, glutes'), findsOneWidget);
      expect(half('Cardio'), findsOneWidget);
      // It is still cardio.
      await tap(tester, half('Time'));
      expect(selected(tester), contains('Time'));
      await tap(tester, button('Done'));
      await tap(tester, button('Create'));
      expect(
        (saved()?.trackingType, saved()?.muscleGroup),
        (TrackingType.duration, MuscleGroup.other),
      );
      expect(saved()?.secondaryMuscles, [
        MuscleGroup.quads,
        MuscleGroup.glutes,
      ]);
      await close(tester);
    });

    testWidgets('asks no more than its name leaves open', (tester) async {
      await open(tester);
      Future<void> goes(String text, List<String> taps) async {
        await name(tester, text);
        await tap(tester, button('Next'));
        for (final t in taps) {
          await tap(tester, tile(t));
        }
        expect(button('Create'), findsOneWidget, reason: text);
        await tap(tester, find.byType(BackButton));
        for (final _ in taps) {
          await tap(tester, find.byType(BackButton));
        }
        expect(find.text('What is it called?'), findsOneWidget);
      }

      await goes('Incline dumbbell press', []);
      await goes('Rowing machine', []);
      await goes('Weighted dip', []);
      await close(tester);
    });

    testWidgets('of the usual kind needs only its equipment', (tester) async {
      final saved = await open(tester, name: 'Wide lat pulldown');
      // Another one asks, and the usual one is still known afterwards.
      await tap(tester, tile('Dumbbell'));
      expect(find.text('What does one rep look like?'), findsOneWidget);
      await tap(tester, find.byType(BackButton));
      await tap(tester, tile('Cable'));
      expect(half('Cable'), findsOneWidget);
      await tap(tester, button('Create'));
      expect(
        (saved()?.equipment, saved()?.perDumbbell, saved()?.perSide),
        (Equipment.cable, false, false),
      );
      await close(tester);
    });

    testWidgets('can have a weight of any kind', (tester) async {
      final saved = await open(tester, name: 'Farmer’s walk');
      expect(find.textContaining('logged sets'), findsNothing);
      expect(enabled(tester), containsAll(['Other weight', 'Cardio']));
      await tap(tester, tile('Other weight'));
      expect(half('Weight'), findsOneWidget);
      await tap(tester, button('Create'));
      expect(
        (saved()?.equipment, saved()?.trackingType, saved()?.loadMode),
        (Equipment.other, TrackingType.distance, LoadMode.added),
      );
      await close(tester);
    });

    testWidgets('that sounds like cardio can be done with the body', (
      tester,
    ) async {
      final saved = await open(tester, name: 'Stair hop');
      await tap(tester, half('Cardio'));
      await tap(tester, find.text('Change equipment'));
      expect(
        enabled(tester),
        containsAll([for (final k in Kit.values) k.label]),
      );
      await tap(tester, tile('Bodyweight'));
      await tap(tester, tile('Bodyweight'));
      // Cardio says nothing about the main muscle.
      await tap(tester, find.text('Pick a muscle'));
      await tap(tester, chip('Quads'));
      await tap(tester, button('Done'));
      await tap(tester, button('Create'));
      expect(
        (saved()?.trackingType, saved()?.muscleGroup),
        (TrackingType.bodyweight, MuscleGroup.quads),
      );
      await close(tester);
    });

    testWidgets('keeps its weight of any kind when it is timed', (
      tester,
    ) async {
      final saved = await open(tester, name: 'Sandbag thing');
      await tap(tester, tile('Other weight'));
      await tap(tester, chip('Core'));
      await tap(tester, button('Next'));
      await tap(tester, half('Reps'));
      await tap(tester, tile('Time'));
      await tap(tester, button('Done'));
      expect(half('Weight'), findsOneWidget);
      expect(half('Bodyweight'), findsNothing);
      await tap(tester, button('Create'));
      expect(
        (saved()?.equipment, saved()?.trackingType, saved()?.loadMode),
        (Equipment.other, TrackingType.duration, LoadMode.added),
      );
      await close(tester);
    });

    testWidgets('can’t have a name too long for a backup', (tester) async {
      await open(tester);
      await name(tester, '${'a' * 58}💪💪');
      await tap(tester, button('Next'));
      expect(find.text('This name is too long'), findsOneWidget);
      await close(tester);
    });

    testWidgets('can be given up at any question', (tester) async {
      final saved = await open(tester, name: 'Zercher thing');
      await tap(tester, tile('Dumbbell'));
      expect(find.byType(BackButton), findsOneWidget);
      await tap(tester, find.byType(CloseButton));
      await tap(tester, find.text('Discard'));
      expect(find.text('Open'), findsOneWidget);
      expect(saved(), isNull);
      await close(tester);
    });

    testWidgets('on the body weight asks for it if it is unknown', (
      tester,
    ) async {
      await open(tester, name: 'Push-up', bodyweightKg: null);
      expect(notices(tester), ['Volume and e1RM need your body weight.']);
      await tap(tester, find.text('Set body weight'));
      await tester.enterText(find.byType(TextField).last, '80');
      await tap(
        tester,
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Save'),
        ),
      );
      expect(notices(tester), isEmpty);
      await close(tester);
    });

    testWidgets('can say how its plates are entered', (tester) async {
      final saved = await open(tester, name: 'Zercher thing');
      await tap(tester, tile('Plate machine'));
      await tap(tester, chip('Quads'));
      await tap(tester, button('Next'));
      expect(half('All plates'), findsOneWidget);
      await tap(tester, half('Plate machine'));
      expect(find.text('Which weight do you enter?'), findsOneWidget);
      expect(selected(tester), ['All plates']);
      await tap(tester, tile('Plates on one side'));
      expect(
        find.text('Volume counts the plates on both sides.'),
        findsOneWidget,
      );
      await tap(tester, button('Create'));
      expect(
        (saved()?.takesPlates, saved()?.plateEntry),
        (true, PlateEntry.oneSide),
      );
      await close(tester);
    });

    testWidgets('can use equipment of the user', (tester) async {
      final saved = await open(tester, name: 'Zercher thing');
      // The EZ bar shows its weight and can be changed on the spot.
      await tap(tester, tile('EZ bar'));
      await tap(tester, chip('Back'));
      await tap(tester, button('Next'));
      await tap(tester, half('EZ bar'));
      await tap(tester, find.text('Bar: 10 kg'));
      await tester.enterText(find.byType(TextField).last, '7.5');
      await tap(tester, find.text('Save'));
      expect(find.text('Bar: 7.5 kg'), findsOneWidget);

      await tap(tester, find.text('Change equipment'));
      await tap(tester, tile('Add your own'));
      await tap(tester, find.text('Loaded with plates'));
      await tap(tester, button('Add'));
      expect(find.text('Give it a name'), findsOneWidget);
      expect(find.text('Enter a weight'), findsOneWidget);
      await tester.enterText(find.byType(TextField).at(0), 'Trap bar');
      await tester.enterText(find.byType(TextField).last, '25');
      await tap(tester, button('Add'));

      expect(half('Trap bar'), findsOneWidget);
      await tap(tester, half('Trap bar'));
      expect(find.text('Trap bar: 25 kg'), findsOneWidget);
      await tap(tester, find.byType(BackButton));
      await tap(tester, button('Create'));
      final q = (await tester.runAsync(
        () => db.select(db.customEquipments).getSingle(),
      ))!;
      expect((q.name, q.barWeightKg), ('Trap bar', 25));
      expect(
        (saved()?.equipment, saved()?.customEquipmentId),
        (Equipment.other, q.id),
      );
      await close(tester);
    });

    testWidgets('takes the muscles from a tap on the body', (tester) async {
      await open(tester, name: 'Zercher thing');
      await tap(tester, tile('Barbell'));
      List<String> on() => [
        for (final c in tester.widgetList<ChoiceChip>(find.byType(ChoiceChip)))
          if (c.selected) (c.label as Text).data!,
      ];
      Future<void> hit(double x, double y) async {
        final map = tester.getRect(find.byType(BodyMap).last);
        await tester.tapAt(map.topLeft + Offset(x * map.width, y * map.height));
        await settle(tester);
      }

      await hit(0.21, 0.22);
      expect(on(), ['Chest']);
      // Another main muscle, until the ones that help are asked for.
      await hit(0.75, 0.27);
      expect(on(), ['Back']);
      await tap(tester, find.text('Also works'));
      await hit(0.21, 0.22);
      expect(on(), ['Chest', 'Back']);
      await hit(0.21, 0.22);
      expect(on(), ['Back']);
      await close(tester);
    });
  });

  testWidgets('the card on top leads to each part and back', (tester) async {
    await open(tester, name: 'Zercher thing');
    Finder part(String text) =>
        find.descendant(of: find.byType(SetupStrip), matching: find.text(text));
    await tap(tester, tile('Machine'));
    expect(find.text('Which muscles work?'), findsOneWidget);
    await tap(tester, part('Reps'));
    expect(find.text('What do you count?'), findsOneWidget);
    await tap(tester, tile('One side at a time'));
    await tap(tester, button('Done'));
    expect(find.text('Which muscles work?'), findsOneWidget);
    expect(part('Reps per side'), findsOneWidget);
    await tap(tester, part('Machine'));
    expect(selected(tester), ['Machine']);
    // What isn’t known yet can’t be skipped to.
    await tap(tester, tile('Dumbbell'));
    await tap(tester, part('Count'));
    expect(find.text('What does one rep look like?'), findsOneWidget);

    // Back takes an answer that wasn’t confirmed away again.
    await tap(tester, tile('Both together'));
    await tap(tester, part('Reps'));
    await tap(tester, tile('Time'));
    expect(part('Time'), findsOneWidget);
    await tap(tester, find.byType(BackButton));
    expect(find.text('Which muscles work?'), findsOneWidget);
    expect(part('Reps'), findsOneWidget);
    await close(tester);
  });

  testWidgets('Back leaves an answer as it was, a tap keeps it', (
    tester,
  ) async {
    await open(tester, name: 'Dumbbell floor press');
    await tap(tester, tile('Both together'));
    await tap(tester, half('Two dumbbells'));
    await tap(tester, find.text('Change equipment'));
    await tap(tester, tile('Kettlebell'));
    expect(find.text('What does one rep look like?'), findsOneWidget);
    await tap(tester, find.byType(BackButton));
    expect(half('Two dumbbells'), findsOneWidget);

    // Other equipment asks its own question or none, and Back from the last
    // page never leads to one that is gone.
    await tap(tester, half('Two dumbbells'));
    await tap(tester, find.text('Change equipment'));
    await tap(tester, tile('Other weight'));
    expect(half('Weight'), findsOneWidget);
    expect(find.byType(BackButton), findsNothing);
    expect(find.byType(CloseButton), findsOneWidget);
    await close(tester);
  });

  testWidgets('a long name from the search is cut and can be saved', (
    tester,
  ) async {
    final saved = await open(tester, name: 'Pull-up ${'very ' * 12}slow');
    await tap(tester, button('Create'));
    expect(saved()?.name.length, lessThanOrEqualTo(60));
    await close(tester);
  });

  group('an existing exercise', () {
    Future<Exercise?> Function() bench(List<double?> loads, {int reps = 8}) =>
        () async {
          final e = await create(
            TrackingType.weights,
            name: 'Bench press',
            equipment: Equipment.barbell,
          );
          await log(e, loads, reps: reps);
          return e;
        };

    testWidgets('only offers what its logged weights allow', (tester) async {
      await open(
        tester,
        seed: () async {
          final e = await create(TrackingType.bodyweight, mode: LoadMode.added);
          await log(e, [10]);
          return e;
        },
      );
      const why = 'The others don’t fit your logged sets.';
      expect(find.text('Edit exercise'), findsOneWidget);
      await tap(tester, half('Bodyweight'));
      expect(enabled(tester), ['Weighted']);
      expect(find.text(why), findsOneWidget);
      await tap(tester, tile('Weighted'));
      await tap(tester, half('Reps'));
      expect(enabled(tester), ['Reps', 'Both together', 'One side at a time']);
      expect(find.text(why), findsOneWidget);
      // Nothing was changed, so there is nothing to discard.
      await tap(tester, button('Done'));
      await tap(tester, find.byType(CloseButton));
      expect(find.text('Edit exercise'), findsNothing);
      await close(tester);
    });

    testWidgets('without weights can drop the body weight', (tester) async {
      final saved = await open(
        tester,
        seed: () async {
          final e = await create(TrackingType.bodyweight);
          await log(e, [null]);
          return e;
        },
      );
      await tap(tester, half('Bodyweight'));
      expect(enabled(tester), [
        'Bodyweight',
        'Weighted',
        'Assisted',
        'Reps only',
      ]);
      await tap(tester, tile('Reps only'));
      await tap(tester, button('Save'));
      expect(saved()?.trackingType, TrackingType.reps);
      await close(tester);
    });

    testWidgets('can’t get equipment that misreads its sets', (tester) async {
      await open(tester, seed: bench([80]));
      await tap(tester, half('Barbell'));
      await tap(tester, find.text('Change equipment'));
      expect(enabled(tester), isNot(contains('Bodyweight')));
      expect(enabled(tester), isNot(contains('Cardio')));
      expect(enabled(tester), containsAll(['Dumbbell', 'Machine', 'Band']));
      // Two dumbbells aren’t assumed, the numbers are those of one bar.
      await tap(tester, tile('Dumbbell'));
      expect(selected(tester), ['One in both hands']);
      await close(tester);
    });

    testWidgets('for time can get a weight with its equipment', (tester) async {
      final saved = await open(
        tester,
        seed: () => create(TrackingType.duration, name: 'Hold'),
      );
      await tap(tester, half('Bodyweight'));
      await tap(tester, find.text('Change equipment'));
      await tap(tester, tile('Barbell'));
      expect(half('Time'), findsOneWidget);
      await tap(tester, half('Barbell'));
      expect(find.text('Is there a weight to log?'), findsOneWidget);
      await tap(tester, tile('With a weight'));
      await tap(tester, button('Save'));
      expect(
        (saved()?.trackingType, saved()?.equipment, saved()?.loadMode),
        (TrackingType.duration, Equipment.barbell, LoadMode.added),
      );
      await close(tester);
    });

    testWidgets('leaves the question of equipment that is deleted', (
      tester,
    ) async {
      late int id;
      await open(
        tester,
        seed: () async {
          final q = await EquipmentRepository(db)
              .save(name: 'Trap bar', barWeightKg: 25);
          id = q.id;
          return exercises.create(
            name: 'Deadlift',
            muscleGroup: MuscleGroup.back,
            trackingType: TrackingType.weights,
            equipment: Equipment.other,
            customEquipmentId: id,
          );
        },
      );
      await tap(tester, half('Trap bar'));
      expect(find.text('Which weight do you enter?'), findsOneWidget);
      final context = tester.element(find.byType(ExerciseEditorScreen));
      await tester.runAsync(
        () =>
            ProviderScope.containerOf(context)
                .read(customEquipmentProvider.notifier)
                .delete(id),
      );
      await settle(tester);
      expect(find.text('Which weight do you enter?'), findsNothing);
      expect(half('Weight'), findsOneWidget);
      await close(tester);
    });

    testWidgets('of an old group can take a single muscle', (tester) async {
      final saved = await open(
        tester,
        seed: () => create(
          TrackingType.weights,
          name: 'Hammer curl',
          muscle: MuscleGroup.arms,
        ),
      );
      expect(notices(tester), hasLength(1));
      await tap(tester, find.byType(MusclesCard));
      await tap(tester, find.text('Use Biceps'));
      await tap(tester, button('Done'));
      expect(notices(tester), isEmpty);
      await tap(tester, button('Save'));
      expect(saved()?.muscleGroup, MuscleGroup.biceps);
      await close(tester);
    });

    Future<List<(double?, int?)>> stored(WidgetTester tester) async =>
        (await tester.runAsync(
          () async => [
            for (final s in await db.select(db.workoutSets).get())
              (s.loadKg, s.reps),
          ],
        ))!;

    testWidgets('asks what the numbers were and converts them', (tester) async {
      final saved = await open(tester, seed: bench([80, 100]));
      await tap(tester, half('Barbell'));
      await tap(tester, tile('Plates on one side'));
      await tap(tester, button('Save'));
      expect(find.text('What did you enter so far?'), findsOneWidget);
      expect(tester.widget<FilledButton>(button('Save').last).onPressed, null);
      expect(find.text('40 kg per side × 8'), findsOneWidget);

      // Backing out changes nothing and keeps the page.
      await tap(tester, find.byTooltip('Close').last);
      expect(find.text('What did you enter so far?'), findsNothing);
      expect(saved(), isNull);
      expect(await stored(tester), [(80, 8), (100, 8)]);

      await tap(tester, button('Save'));
      await tap(tester, find.text('Bar and plates').last);
      await tap(tester, button('Save').last);
      expect(saved()?.plateEntry, PlateEntry.oneSide);
      expect(await stored(tester), [(30, 8), (40, 8)]);
      await close(tester);
    });

    testWidgets('can keep the numbers as they are', (tester) async {
      final saved = await open(tester, seed: bench([80], reps: 7));
      await tap(tester, half('Reps'));
      await tap(tester, tile('One side at a time'));
      await tap(tester, button('Done'));
      await tap(tester, button('Save'));
      expect(find.text('Reps of both sides together'), findsOneWidget);
      expect(find.textContaining('1 odd number is rounded up'), findsOneWidget);
      await tap(tester, find.text('Already reps per side'));
      await tap(tester, button('Save').last);
      expect(saved()?.perSide, isTrue);
      expect(await stored(tester), [(80, 7)]);
      await close(tester);
    });

    testWidgets('keeps them when a set is lighter than the bar', (
      tester,
    ) async {
      final saved = await open(tester, seed: bench([15, 40]));
      await tap(tester, half('Barbell'));
      await tap(tester, tile('Plates on one side'));
      await tap(tester, button('Save'));
      expect(find.textContaining('lighter than the 20 kg bar'), findsOneWidget);
      await tap(tester, find.text('Bar and plates').last);
      await tap(tester, button('Save').last);
      expect(saved()?.plateEntry, PlateEntry.oneSide);
      expect(await stored(tester), [(15, 8), (40, 8)]);
      await close(tester);
    });

    testWidgets('says which weight it was with other equipment', (
      tester,
    ) async {
      final saved = await open(tester, seed: bench([80]));
      await tap(tester, half('Barbell'));
      await tap(tester, find.text('Change equipment'));
      await tap(tester, tile('Dumbbell'));
      await tap(tester, tile('Both together'));
      await tap(tester, button('Save'));
      expect(find.text('Weight of both together'), findsOneWidget);
      expect(find.text('Already weight of one'), findsOneWidget);
      expect(find.text('40 kg each × 8'), findsOneWidget);
      await tap(tester, find.text('Weight of both together'));
      await tap(tester, button('Save').last);
      expect(saved()?.perDumbbell, isTrue);
      expect(await stored(tester), [(40, 8)]);
      await close(tester);
    });

    testWidgets('without its weight asks nothing about the planned one', (
      tester,
    ) async {
      final saved = await open(
        tester,
        seed: () async {
          final e = await exercises.create(
            name: 'Dumbbell fly',
            muscleGroup: MuscleGroup.chest,
            trackingType: TrackingType.weights,
            equipment: Equipment.dumbbell,
            perDumbbell: true,
          );
          await TemplateRepository(db).save(
            name: 'Push',
            items: [
              TemplateItem(
                exercise: e,
                sets: const [SetPlan(loadKg: 20, repsMin: 10)],
              ),
            ],
          );
          return e;
        },
      );
      await tap(tester, half('Two dumbbells'));
      await tap(tester, find.text('Change equipment'));
      await tap(tester, tile('Band'));
      await tap(tester, tile('It resists you'));
      await tap(tester, button('Save'));
      expect(saved()?.trackingType, TrackingType.reps);
      final plan = await tester.runAsync(
        () => db.select(db.templateSets).getSingle(),
      );
      expect(plan?.loadKg, isNot(40));
      await close(tester);
    });

    testWidgets('of a carry converts the weight, not the distance', (
      tester,
    ) async {
      await open(
        tester,
        seed: () async {
          final e = await exercises.create(
            name: 'Farmer’s carry',
            muscleGroup: MuscleGroup.forearms,
            trackingType: TrackingType.distance,
            loadMode: LoadMode.added,
            equipment: Equipment.dumbbell,
          );
          final id = await workouts.start();
          final (_, sets) = await workouts.addExercise(
            id,
            e.id,
            position: 0,
            sets: 1,
          );
          await workouts.writeSets([
            sets[0].copyWith(
              loadKg: const Value(48),
              distanceM: const Value(40),
              isCompleted: true,
            ),
          ]);
          await workouts.finish(id, bodyweightKg: 80);
          return e;
        },
      );
      await tap(tester, half('One dumbbell'));
      await tap(tester, tile('One in each hand'));
      await tap(tester, button('Save'));
      expect(find.text('48 kg × 40 m'), findsNWidgets(2));
      expect(find.text('24 kg each × 40 m'), findsOneWidget);
      await close(tester);
    });

    testWidgets('changed in a workout shows its converted sets there', (
      tester,
    ) async {
      late int id;
      await tester.runAsync(() async {
        db = AppDatabase(NativeDatabase.memory());
        exercises = ExerciseRepository(db);
        workouts = WorkoutRepository(db);
        final e = (await bench([100])())!;
        id = await workouts.start();
        await workouts.addExercise(id, e.id, position: 0, sets: 2);
      });
      await pumpApp(tester, WorkoutScreen(workoutId: id));
      // Typed and not stored yet when the editor opens.
      await tester.enterText(find.byType(TextField).first, '80');
      await tester.tap(find.byTooltip('Exercise options'));
      await tester.pumpAndSettle();
      await tap(tester, find.text('Edit exercise'));
      await tap(tester, half('Barbell'));
      await tap(tester, tile('Plates on one side'));
      await tap(tester, button('Save'));
      expect(find.textContaining('2 logged sets'), findsOneWidget);
      await tap(tester, find.text('Bar and plates').last);
      await tap(tester, button('Save').last);
      expect(find.text('KG / SIDE'), findsOneWidget);
      final load = tester.widget<TextField>(find.byType(TextField).first);
      expect(load.controller!.text, '30');
      expect(find.textContaining('40 × 8'), findsWidgets);
      expect(await stored(tester), [(40, 8), (30, null), (null, null)]);
      await close(tester);
    });
  });
}
