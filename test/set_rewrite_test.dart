import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lift_flow/data/backup_service.dart';
import 'package:lift_flow/data/database.dart';
import 'package:lift_flow/data/exercise_repository.dart';
import 'package:lift_flow/data/settings_repository.dart';
import 'package:lift_flow/data/template_repository.dart';
import 'package:lift_flow/data/workout_repository.dart';
import 'package:lift_flow/domain/set_plan.dart';
import 'package:lift_flow/domain/set_rewrite.dart';
import 'package:lift_flow/features/workout/workout_controller.dart';
import 'package:lift_flow/providers.dart';

const _total = EntryRule(barKg: 20);
const _side = EntryRule(entry: PlateEntry.oneSide, barKg: 20);
const _end = EntryRule(entry: PlateEntry.oneEnd, barKg: 20);
const _pair = EntryRule(pair: true);
const _oneArm = EntryRule(perSide: true);
const _both = EntryRule();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  SetRewrite rewrite(EntryRule from, EntryRule to) =>
      SetRewrite.between(from, to)!;

  group('numbers', () {
    test('move between the bar with its plates, one side and one end', () {
      expect(rewrite(_total, _side).load(80), 30);
      expect(rewrite(_side, _total).load(30), 80);
      expect(rewrite(_total, _end).load(60), 40);
      expect(rewrite(_end, _side).load(40), 20);
      expect(rewrite(_total, _side).load(null), null);
      // Nothing entered is the empty bar.
      expect(rewrite(_side, _total).load(0), 20);
    });

    test('move between one of a pair and both together', () {
      expect(rewrite(_both, _pair).load(50), 25);
      expect(rewrite(_pair, _both).load(25), 50);
    });

    test('halve reps and times, and round half a rep up', () {
      final x = rewrite(_both, _oneArm);
      expect((x.count(12), x.count(7), x.count(null)), (6, 4, null));
      expect((x.rounds(12), x.rounds(7)), (false, true));
      expect(x.load(40), 40);
      expect(rewrite(_oneArm, _both).count(7), 14);
    });

    test('leave help alone and never go below the empty bar', () {
      final x = rewrite(_total, _side);
      expect(x.load(-20), -20);
      expect((x.load(15), x.rulesOut(15), x.rulesOut(20)), (0, true, false));
      expect(rewrite(_side, _total).rulesOut(5), isFalse);
    });

    test('the bar only matters when it is part of one of them', () {
      expect(rewrite(_total, _side).usesBar, isTrue);
      expect(rewrite(_side, _end).usesBar, isFalse);
      expect(
        rewrite(_both, const EntryRule(entry: PlateEntry.oneSide)).usesBar,
        isFalse,
        reason: 'a machine has none',
      );
    });

    test('nothing happens when the numbers mean the same', () {
      expect(SetRewrite.between(_side, _side), null);
      expect(SetRewrite.between(_both, _total), null, reason: 'another bar');
      // 20 kg for 10 reps are that either way, and as much volume.
      expect(SetRewrite.between(_pair, _oneArm), null);
    });

    test('of a hold ask for the time when it was that of both sides', () {
      // 10 kg in each hand for 30 s, or in one hand after the other.
      final x = SetRewrite.between(
        _pair,
        _oneArm,
        type: TrackingType.duration,
      )!;
      expect((x.changesLoad, x.load(10)), (false, 10));
      expect((x.changesCount, x.count(30)), (true, 15));
      expect(
        SetRewrite.between(_pair, _pair, type: TrackingType.duration),
        null,
      );
    });

    test('plates stay plates on another bar', () {
      // A T-bar machine, whose bar is unknown, and a barbell.
      const machine = EntryRule(entry: PlateEntry.oneEnd);
      final x = rewrite(machine, _side);
      expect((x.load(30), x.usesBar, x.rulesOut(5)), (15, false, false));
      expect(rewrite(_side, machine).load(15), 30);
    });

    test('the bar is the one that the total counts', () {
      const ezSide = EntryRule(entry: PlateEntry.oneSide, barKg: 10);
      const sled = EntryRule(entry: PlateEntry.oneSide);
      expect(rewrite(_total, ezSide).load(80), 30);
      expect(rewrite(ezSide, _total).load(30), 80);
      final x = rewrite(_total, sled);
      expect((x.load(80), x.rulesOut(15), x.barKg), (30, true, 20));
      expect(rewrite(sled, _total).load(30), 80);
      expect(rewrite(_side, _both).load(30), 60);
      expect(rewrite(_pair, _side).rulesOut(8), isFalse);
    });

    test('on top of the body weight, two hands are not two sides', () {
      SetRewrite? body(EntryRule from, EntryRule to) =>
          SetRewrite.between(from, to, type: TrackingType.bodyweight);
      final x = body(_pair, _oneArm)!;
      expect((x.load(10), x.count(10)), (20, 5));
      final back = body(_oneArm, _pair)!;
      expect((back.load(20), back.count(5)), (10, 10));
      expect(body(_pair, _pair), null);
    });

    test('a range of reps can come down to one number', () {
      final x = rewrite(_both, _oneArm);
      expect(x.range(5, 6), (min: 3, max: null));
      expect(x.range(8, 12), (min: 4, max: 6));
      expect(x.range(7, null), (min: 4, max: null));
      expect(x.range(null, null), (min: null, max: null));
      expect(rewrite(_total, _side).range(5, 8), (min: 5, max: 8));
    });
  });

  group('stored', () {
    late AppDatabase db;
    late ExerciseRepository exercises;
    late WorkoutRepository workouts;
    setUp(() {
      db = AppDatabase(NativeDatabase.memory());
      exercises = ExerciseRepository(db);
      workouts = WorkoutRepository(db);
    });
    tearDown(() => db.close());

    Future<Exercise> bench() => exercises.create(
      name: 'Bench press',
      muscleGroup: MuscleGroup.chest,
      trackingType: TrackingType.weights,
      equipment: Equipment.barbell,
    );

    Future<int> log(
      Exercise e,
      List<(double, int, SetType)> logged, {
      bool finish = true,
    }) async {
      final id = await workouts.start();
      final (_, sets) = await workouts.addExercise(
        id,
        e.id,
        position: 0,
        sets: logged.length,
      );
      await workouts.writeSets([
        for (final (i, (kg, reps, type)) in logged.indexed)
          sets[i].copyWith(
            loadKg: Value(kg),
            reps: Value(reps),
            setType: type,
            isCompleted: true,
          ),
      ]);
      if (finish) await workouts.finish(id, bodyweightKg: 80);
      return id;
    }

    Future<Exercise> save(
      Exercise e, {
      required PlateEntry entry,
      bool perSide = false,
      SetRewrite? rewrite,
    }) async {
      await exercises.update(
        e.id,
        name: e.name,
        muscleGroup: e.muscleGroup,
        trackingType: e.trackingType,
        loadMode: e.loadMode,
        equipment: e.equipment,
        plateEntry: entry,
        perSide: perSide,
        rewrite: rewrite,
      );
      return (await exercises.getById(e.id))!;
    }

    Future<List<(double?, int?)>> stored() async => [
      for (final s in await db.select(db.workoutSets).get()) (s.loadKg, s.reps),
    ];

    const working = SetType.normal;
    const warmup = SetType.warmup;

    test('sets, plans and the volume follow, other exercises don’t', () async {
      final e = await bench();
      final other = await exercises.create(
        name: 'Squat',
        muscleGroup: MuscleGroup.quads,
        trackingType: TrackingType.weights,
        equipment: Equipment.barbell,
      );
      await log(e, [(15, 10, warmup), (80, 8, working), (100, 5, working)]);
      await log(other, [(120, 5, working)]);
      final templates = TemplateRepository(db);
      final template = await templates.save(
        name: 'Push',
        items: [
          TemplateItem(
            exercise: e,
            sets: const [SetPlan(loadKg: 90, repsMin: 5, repsMax: 8)],
          ),
        ],
      );

      final x = rewrite(_total, _side);
      final preview = await exercises.previewRewrite(e.id, x);
      expect(
        (preview.sets, preview.targets, preview.tooLight, preview.rounded),
        (3, 1, 0, 0),
        reason: 'a lighter warm-up rules nothing out',
      );
      expect(preview.last?.loadKg, 100);

      await save(e, entry: PlateEntry.oneSide, rewrite: x);
      expect(await stored(), [(0, 10), (30, 8), (40, 5), (120, 5)]);
      final plan = (await templates.get(template))!.items.single.sets.single;
      expect((plan.loadKg, plan.repsMin, plan.repsMax), (35, 5, 8));
      final done = await db.select(db.workouts).get();
      // The bar is no part of it any more.
      expect([for (final w in done) w.totalVolumeKg], [2 * (240 + 200), 600]);
    });

    test('keeping the numbers changes only what they count', () async {
      final e = await bench();
      await log(e, [(80, 8, working)]);
      await save(e, entry: PlateEntry.oneSide);
      expect(await stored(), [(80, 8)]);
      expect((await db.select(db.workouts).getSingle()).totalVolumeKg, 1280);
    });

    test('a working set below the bar is told, and odd reps are', () async {
      final e = await bench();
      await log(e, [(15, 7, working), (30, 8, working)]);
      final preview = await exercises.previewRewrite(
        e.id,
        rewrite(
          _total,
          const EntryRule(entry: PlateEntry.oneSide, barKg: 20, perSide: true),
        ),
      );
      expect((preview.sets, preview.tooLight, preview.rounded), (2, 1, 1));
    });

    test('more than a set can hold can’t be converted', () async {
      final e = await bench();
      await save(e, entry: PlateEntry.total, perSide: true);
      await log(e, [(20, 500, working)]);
      final x = rewrite(_oneArm, _both);
      expect((await exercises.previewRewrite(e.id, x)).isPossible, isTrue);
      await log(e, [(20, 501, working)]);
      final logged = await exercises.previewRewrite(e.id, x);
      expect((logged.tooMuch, logged.isPossible), (1, false));
    });

    test('targets are checked and rounded like sets', () async {
      final e = await bench();
      final templates = TemplateRepository(db);
      Future<RewritePreview> plan(SetPlan p, SetRewrite x) async {
        await templates.save(
          name: 'Push',
          items: [
            TemplateItem(exercise: e, sets: [p]),
          ],
        );
        return exercises.previewRewrite(e.id, x);
      }

      final odd = await plan(
        const SetPlan(repsMin: 5, repsMax: 8),
        rewrite(_both, _oneArm),
      );
      expect((odd.targets, odd.rounded, odd.isPossible), (1, 1, true));
      // Planned reps end at 100.
      final many = await plan(
        const SetPlan(repsMin: 60),
        rewrite(_oneArm, _both),
      );
      expect((many.tooMuch, many.isPossible), (1, false));
    });

    test('a planned warm-up done as a working set rules nothing out', () async {
      final e = await bench();
      final id = await log(e, [(40, 5, working)]);
      final set = (await workouts.load(id))!.exercises.single.sets.single;
      Future<int> tooLight(SetType planned, SetType done) async {
        await workouts.writeSets([
          set.copyWith(
            setType: done,
            targetType: Value(planned),
            targetLoadKg: const Value(15),
          ),
        ]);
        final x = rewrite(_total, _side);
        return (await exercises.previewRewrite(e.id, x)).tooLight;
      }

      expect(await tooLight(warmup, working), 0);
      expect(await tooLight(working, warmup), 1);
    });

    test('more reps than can be planned are no target', () async {
      final e = await bench();
      await save(e, entry: PlateEntry.total, perSide: true);
      final id = await log(e, [(20, 60, working)]);
      await save(e, entry: PlateEntry.total, rewrite: rewrite(_oneArm, _both));
      expect(await stored(), [(20, 120)]);
      final templates = TemplateRepository(db);
      final items = await templates.itemsFromWorkout(id);
      expect(items.single.sets.single, const SetPlan());
      final template = await templates.save(name: 'Pump', items: items);

      // Older versions saved them.
      await db
          .update(db.templateSets)
          .write(const TemplateSetsCompanion(repsMin: Value(120)));
      final backup = BackupService(db);
      await backup.import(await backup.export());
      final plan = (await templates.get(template))!.items.single.sets.single;
      expect(plan, const SetPlan());
      expect(await stored(), [(20, 120)]);
    });

    test('an empty bar and the targets of an open workout count too', () async {
      final e = await bench();
      await save(e, entry: PlateEntry.oneSide);
      await log(e, [(0, 8, working)]);
      final toTotal = rewrite(_side, _total);
      final bar = await exercises.previewRewrite(e.id, toTotal);
      expect((bar.sets, bar.targets), (1, 0));

      final id = await workouts.start();
      final (_, sets) = await workouts.addExercise(id, e.id, position: 0);
      await workouts.writeSets([
        sets.first.copyWith(targetLoadKg: const Value(30)),
      ]);
      final both = await exercises.previewRewrite(e.id, toTotal);
      expect((both.sets, both.targets), (1, 1));
      await save(e, entry: PlateEntry.total, rewrite: toTotal);
      final after = await db.select(db.workoutSets).get();
      expect(after.first.loadKg, 20);
      expect(after[1].targetLoadKg, 80);
    });

    test('there is nothing to ask without numbers of that kind', () async {
      final e = await bench();
      await log(e, [(0, 8, working)]);
      final x = rewrite(_total, _side);
      expect((await exercises.previewRewrite(e.id, x)).isEmpty, isTrue);
      final y = rewrite(_both, _oneArm);
      expect((await exercises.previewRewrite(e.id, y)).sets, 1);
    });

    test('an open workout follows with its sets and hints', () async {
      final e = await bench();
      await log(e, [(100, 5, working)]);
      final id = await log(e, [(80, 8, working)], finish: false);
      final container = ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(db),
          initialSettingsProvider.overrideWithValue(
            await SettingsRepository(db).get(),
          ),
        ],
      );
      addTearDown(container.dispose);
      final provider = workoutEditorProvider(id);
      container.listen(provider, (_, _) {});
      await container.read(provider.future);
      final editor = container.read(provider.notifier);
      DraftExercise ex() =>
          container.read(provider).requireValue.exercises.single;

      // Typed just now, so it isn’t stored yet.
      editor.setLoad(ex().id, ex().sets.single.id, 90);
      await editor.writeOut();
      final saved = await save(
        e,
        entry: PlateEntry.oneSide,
        rewrite: rewrite(_total, _side),
      );
      await editor.refreshExercise(saved);
      expect(ex().sets.single.loadKg, 35);
      expect(ex().previous.single.loadKg, 40);
      expect(ex().exercise.plateEntry, PlateEntry.oneSide);
      await editor.writeOut();
      expect(await stored(), [(40, 5), (35, 8)]);
    });
  });
}
