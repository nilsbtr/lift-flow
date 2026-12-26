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
import 'package:lift_flow/domain/exercise_search.dart';
import 'package:lift_flow/domain/muscles.dart';
import 'package:lift_flow/features/gym/exercise_editor_sheet.dart';
import 'package:lift_flow/features/workout/workout_controller.dart';
import 'package:lift_flow/providers.dart';
import 'package:lift_flow/theme/app_theme.dart';
import 'package:lift_flow/widgets/body_map.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  late AppDatabase db;
  late EquipmentRepository equipment;
  late ExerciseRepository exercises;

  void open() {
    db = AppDatabase(NativeDatabase.memory());
    equipment = EquipmentRepository(db);
    exercises = ExerciseRepository(db);
  }

  Future<Exercise> create(Equipment q, {int? customId, String name = 'Curl'}) =>
      exercises.create(
        name: name,
        muscleGroup: MuscleGroup.biceps,
        trackingType: TrackingType.weights,
        equipment: q,
        customEquipmentId: customId,
      );

  test('every muscle group is in exactly one region', () {
    final all = [for (final (_, groups) in muscleRegions) ...groups];
    expect(all.toSet(), MuscleGroup.values.toSet());
    expect(all, hasLength(MuscleGroup.values.length));
  });

  group('repository', () {
    setUp(open);
    tearDown(() => db.close());

    test(
      'names are normalized and unique, also against built-in ones',
      () async {
        final trap = await equipment.save(
          name: ' Trap   bar ',
          barWeightKg: 25,
        );
        expect((trap.name, trap.barWeightKg), ('Trap bar', 25));
        final taken = throwsA(isA<DuplicateNameException>());
        await expectLater(equipment.save(name: 'trap BAR'), taken);
        await expectLater(equipment.save(name: 'ez bar'), taken);
        // A built-in kind that came later may have the same name.
        final id = await db
            .into(db.customEquipments)
            .insert(CustomEquipmentsCompanion.insert(name: 'Band'));
        await equipment.save(id: id, name: 'Band', stepKg: 1);
        await expectLater(equipment.save(id: trap.id, name: 'Band'), taken);
        // Keeping its own name is fine, and plates rule out a step.
        final edited = await equipment.save(
          id: trap.id,
          name: 'Trap bar',
          barWeightKg: 30,
          stepKg: 1,
        );
        expect(
          (edited.id, edited.barWeightKg, edited.stepKg),
          (trap.id, 30, null),
        );
        await equipment.save(name: 'tube', stepKg: 5);
        expect(
          [for (final q in (await equipment.all()).values) q.name],
          ['Band', 'Trap bar', 'tube'],
        );
      },
    );

    test('deleting equipment keeps its exercises as Other', () async {
      final trap = await equipment.save(name: 'Trap bar', barWeightKg: 25);
      final e = await create(Equipment.other, customId: trap.id);
      expect(await equipment.usage(trap.id), 1);
      await equipment.delete(trap.id);
      final kept = (await exercises.getById(e.id))!;
      expect((kept.equipment, kept.customEquipmentId), (Equipment.other, null));
    });

    test('only Other keeps custom equipment', () async {
      final trap = await equipment.save(name: 'Trap bar', barWeightKg: 25);
      final cable = await create(Equipment.cable, customId: trap.id);
      expect(cable.customEquipmentId, null);
      Future<Exercise> update({Equipment? q, int? customId}) async {
        await exercises.update(
          cable.id,
          name: 'Curl',
          muscleGroup: MuscleGroup.biceps,
          trackingType: TrackingType.weights,
          loadMode: LoadMode.none,
          equipment: q,
          customEquipmentId: customId,
        );
        return (await exercises.getById(cable.id))!;
      }

      final moved = await update(q: Equipment.other, customId: trap.id);
      expect(moved.customEquipmentId, trap.id);
      expect((await update()).customEquipmentId, trap.id);
      expect((await update(q: Equipment.machine)).customEquipmentId, null);
    });

    test('bar, step, label and search follow the equipment', () async {
      final trap = await equipment.save(name: 'Trap bar', barWeightKg: 25);
      final band = await equipment.save(name: 'Tube', stepKg: 1);
      final custom = {trap.id: trap, band.id: band};
      final s = await SettingsRepository(db).get();
      final onTrap = await create(Equipment.other, customId: trap.id);
      final onBand = await create(
        Equipment.other,
        customId: band.id,
        name: 'Pull-apart',
      );
      final sz = await create(Equipment.szBar, name: 'Preacher curl');
      final machine = await create(Equipment.machine, name: 'Press');

      expect(loadingOf(onTrap, s, custom), (barKg: 25.0, stepKg: 2.5));
      expect(loadingOf(onBand, s, custom), (barKg: null, stepKg: 1.0));
      expect(loadingOf(sz, s, custom), (barKg: 10.0, stepKg: 2.5));
      expect(loadingOf(machine, s, custom), (barKg: null, stepKg: 2.5));

      expect(exerciseSubtitle(onTrap, custom), 'Trap bar');
      expect(exerciseSubtitle(onTrap), 'Weights');
      expect(exerciseSubtitle(sz), 'EZ bar');
      List<String> find(String q) => [
        for (final e in rankExercises(
          [onTrap, onBand, sz, machine],
          query: q,
          custom: custom,
        ).exercises)
          e.name,
      ];
      expect(find('trap'), ['Curl']);
      expect(find('ez curl'), ['Preacher curl']);
      expect(find('sz'), ['Preacher curl']);
    });

    test('a backup keeps custom equipment and the EZ bar', () async {
      final trap = await equipment.save(name: 'Trap bar', barWeightKg: 25);
      await create(Equipment.other, customId: trap.id);
      await SettingsRepository(db)
          .write(const AppSettingsCompanion(szBarWeightKg: Value(7.5)));
      final backup = BackupService(db);
      final bytes = await backup.export();
      await backup.deleteAll();
      expect(await equipment.all(), isEmpty);
      await backup.import(bytes);
      expect((await equipment.all()).values, [trap]);
      final e = await db.select(db.exercises).getSingle();
      expect((e.equipment, e.customEquipmentId), (Equipment.other, trap.id));
      expect((await SettingsRepository(db).get()).szBarWeightKg, 7.5);

      Map<String, Object?> json() =>
          jsonDecode(utf8.decode(bytes)) as Map<String, Object?>;
      Uint8List encode(Map<String, Object?> m) =>
          Uint8List.fromList(utf8.encode(jsonEncode(m)));
      // Version 4 files know neither.
      final old = json()
        ..['version'] = 4
        ..remove('equipment');
      for (final e in old['exercises']! as List<Object?>) {
        (e! as Map<String, Object?>)
          ..remove('customEquipmentId')
          ..['equipment'] = 'cable';
      }
      (old['settings']! as Map<String, Object?>).remove('szBarWeightKg');
      final parsed = parseBackup(encode(old));
      expect(parsed.equipment, isEmpty);
      expect(parsed.settings.szBarWeightKg.value, null);
      // A dangling reference is refused.
      expect(
        () => parseBackup(encode(json()..['equipment'] = <Object?>[])),
        throwsA(isA<BackupFormatException>()),
      );
    });

    test('a backup may hold equipment with a built-in name', () async {
      await db.batch((b) {
        b.insertAll(db.customEquipments, [
          CustomEquipmentsCompanion.insert(name: 'Band'),
          CustomEquipmentsCompanion.insert(name: 'EZ bar'),
        ]);
      });
      final backup = BackupService(db);
      await backup.import(await backup.export());
      final names = [for (final q in (await equipment.all()).values) q.name];
      expect(names, ['Band', 'EZ bar']);
    });

    test('CSV names custom equipment', () async {
      final trap = await equipment.save(name: 'Trap bar', barWeightKg: 25);
      final e = await create(Equipment.other, customId: trap.id);
      final repo = WorkoutRepository(db);
      final id = await repo.start();
      final (row, _) = await repo.addExercise(id, e.id, position: 0, sets: 0);
      await db
          .into(db.workoutSets)
          .insert(
            WorkoutSetsCompanion.insert(
              workoutExerciseId: row.id,
              position: 0,
              loadKg: const Value(100),
              reps: const Value(5),
              isCompleted: const Value(true),
            ),
          );
      await db
          .update(db.workouts)
          .write(WorkoutsCompanion(endedAt: Value(DateTime.now())));
      final csv = utf8.decode(await BackupService(db).exportCsv(WeightUnit.kg));
      expect(csv, contains(',Trap bar,'));
    });

    test('a workout loads custom equipment and follows its changes', () async {
      final trap = await equipment.save(name: 'Trap bar', barWeightKg: 25);
      final e = await create(Equipment.other, customId: trap.id);
      final id = await WorkoutRepository(db).start();
      await WorkoutRepository(db).addExercise(id, e.id, position: 0, sets: 1);
      TestWidgetsFlutterBinding.ensureInitialized();
      final container = ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(db),
          initialSettingsProvider.overrideWithValue(
            await SettingsRepository(db).get(),
          ),
          initialCustomEquipmentProvider.overrideWithValue({trap.id: trap}),
        ],
      );
      addTearDown(container.dispose);
      final sub = container.listen(workoutEditorProvider(id), (_, _) {});
      final d = await container.read(workoutEditorProvider(id).future);
      final ex = d.exercises.single;
      expect((ex.barKg, ex.stepKg), (25, 2.5));
      container
          .read(workoutEditorProvider(id).notifier)
          .setLoad(ex.id, ex.sets.single.id, 100);
      expect(sub.read().requireValue.exercises.single.warmups().first, (
        loadKg: 25.0,
        reps: 10,
      ));
      final own = container.read(customEquipmentProvider.notifier);
      await own.save(id: trap.id, name: 'Trap bar', barWeightKg: 30);
      expect(sub.read().requireValue.exercises.single.barKg, 30);
      await own.delete(trap.id);
      expect(sub.read().requireValue.exercises.single.barKg, null);
    });
  });

  testWidgets('adding your own equipment in the exercise editor', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(411, 890);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late UserSettings settings;
    await tester.runAsync(() async {
      open();
      settings = await SettingsRepository(db).get();
    });
    Future<void> settle() async {
      await tester.runAsync(pumpEventQueue);
      await tester.pumpAndSettle();
    }

    Future<void> tap(Finder f) async {
      await tester.ensureVisible(f);
      await tester.pumpAndSettle();
      await tester.tap(f);
      await settle();
    }

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          initialSettingsProvider.overrideWithValue(settings),
        ],
        child: MaterialApp(
          theme: AppTheme.dark(),
          home: Builder(
            builder: (context) => Scaffold(
              body: FilledButton(
                onPressed: () => unawaited(showExerciseEditor(context)),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tap(find.text('Open'));
    await tester.enterText(find.byType(TextField).first, 'Zercher thing');
    await tap(find.text('Main muscle'));
    await tap(find.widgetWithText(ListTile, 'Back'));

    // The EZ bar shows its weight and can be changed on the spot.
    await tap(find.widgetWithText(ChoiceChip, 'EZ bar'));
    await tap(find.text('Bar: 10 kg'));
    await tester.enterText(find.byType(TextField).last, '7.5');
    await tap(find.text('Save'));
    expect(find.text('Bar: 7.5 kg'), findsOneWidget);

    await tap(find.text('Add your own'));
    await tap(find.text('Loaded with plates'));
    await tap(find.text('Add'));
    expect(find.text('Give it a name'), findsOneWidget);
    expect(find.text('Enter a weight'), findsOneWidget);
    await tester.enterText(find.byType(TextField).at(1), 'Trap bar');
    await tester.enterText(find.byType(TextField).last, '25');
    await tap(find.text('Add'));
    expect(
      tester
          .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Trap bar'))
          .selected,
      isTrue,
    );
    expect(find.text('Trap bar: 25 kg'), findsOneWidget);
    expect(find.widgetWithText(ChoiceChip, 'Other'), findsNothing);

    await tap(find.text('Create'));
    final e = (await tester.runAsync(
      () => db.select(db.exercises).getSingle(),
    ))!;
    final q = (await tester.runAsync(
      () => db.select(db.customEquipments).getSingle(),
    ))!;
    expect(
      (e.name, e.equipment, e.customEquipmentId),
      ('Zercher thing', Equipment.other, q.id),
    );
    expect((q.name, q.barWeightKg), ('Trap bar', 25));

    await tester.pumpWidget(const SizedBox());
    await settle();
    await tester.runAsync(db.close);
  });

  test('a tap on the body finds each muscle', () {
    for (final (at, group) in const [
      (Offset(68, 50), MuscleGroup.chest),
      (Offset(85, 47), MuscleGroup.shoulders),
      (Offset(88, 66), MuscleGroup.biceps),
      (Offset(96, 87), MuscleGroup.forearms),
      (Offset(61, 78), MuscleGroup.core),
      (Offset(72, 75), MuscleGroup.core),
      (Offset(71, 125), MuscleGroup.quads),
      (Offset(69, 172), MuscleGroup.calves),
      // The second body.
      (Offset(173, 45), MuscleGroup.back),
      (Offset(183, 70), MuscleGroup.back),
      (Offset(172, 94), MuscleGroup.back),
      (Offset(196, 46), MuscleGroup.shoulders),
      (Offset(200, 66), MuscleGroup.triceps),
      (Offset(208, 87), MuscleGroup.forearms),
      (Offset(179, 112), MuscleGroup.glutes),
      (Offset(184, 135), MuscleGroup.hamstrings),
      (Offset(184, 167), MuscleGroup.calves),
    ]) {
      expect(BodyMap.muscleAt(at), group, reason: '$at');
      // The other half of the same body.
      final middle = at.dx < 112 ? 56 : 168;
      expect(BodyMap.muscleAt(Offset(2 * middle - at.dx, at.dy)), group);
    }
    expect(BodyMap.muscleAt(const Offset(56, 10)), isNull);
  });
}
