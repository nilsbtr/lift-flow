import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:lift_flow/data/backup_service.dart';
import 'package:lift_flow/data/database.dart';
import 'package:lift_flow/data/equipment_repository.dart';
import 'package:lift_flow/data/exercise_repository.dart';
import 'package:lift_flow/data/settings_repository.dart';
import 'package:lift_flow/data/template_repository.dart';
import 'package:lift_flow/data/workout_repository.dart';
import 'package:lift_flow/domain/equipment.dart';
import 'package:lift_flow/domain/exercise_catalog.dart';
import 'package:lift_flow/domain/exercise_search.dart';
import 'package:lift_flow/domain/logged_sets.dart';
import 'package:lift_flow/domain/records.dart';
import 'package:lift_flow/domain/set_plan.dart';
import 'package:lift_flow/domain/stats.dart';
import 'package:lift_flow/domain/units.dart';
import 'package:lift_flow/features/gym/exercise_detail_screen.dart';
import 'package:lift_flow/features/gym/exercise_editor_sheet.dart';
import 'package:lift_flow/features/workout/workout_controller.dart';
import 'package:lift_flow/features/workout/workout_screen.dart';
import 'package:lift_flow/providers.dart';
import 'package:lift_flow/theme/app_theme.dart';
import 'package:lift_flow/widgets/body_map.dart';
import 'package:lift_flow/widgets/section_label.dart';
import 'package:material_ui/material_ui.dart';

const _weights = TrackingType.weights;
const _body = TrackingType.bodyweight;
const _reps = TrackingType.reps;

late AppDatabase db;
late ExerciseRepository exercises;
late WorkoutRepository workouts;

void _open() {
  db = AppDatabase(NativeDatabase.memory());
  exercises = ExerciseRepository(db);
  workouts = WorkoutRepository(db);
}

Future<Exercise> _create(
  TrackingType type, {
  LoadMode mode = LoadMode.none,
  Equipment equipment = Equipment.none,
  int? customId,
  bool pair = false,
  PlateEntry entry = PlateEntry.total,
}) => exercises.create(
  name: 'Move',
  muscleGroup: MuscleGroup.core,
  trackingType: type,
  loadMode: mode,
  equipment: equipment,
  customEquipmentId: customId,
  perDumbbell: pair,
  plateEntry: entry,
);

/// Logs a set per load, 10 reps each, at a body weight of 80 kg.
Future<int> _log(Exercise e, List<double?> loads, {bool finish = true}) async {
  final id = await workouts.start();
  final (_, sets) = await workouts.addExercise(
    id,
    e.id,
    position: 0,
    sets: loads.length,
  );
  await workouts.writeSets([
    for (final (i, load) in loads.indexed)
      sets[i].copyWith(
        loadKg: Value(load),
        reps: const Value(10),
        isCompleted: true,
      ),
  ]);
  if (finish) await workouts.finish(id, bodyweightKg: 80);
  return id;
}

Future<Exercise> _update(
  Exercise e, {
  TrackingType? type,
  LoadMode? mode,
  Equipment? equipment,
  bool? pair,
}) async {
  await exercises.update(
    e.id,
    name: e.name,
    muscleGroup: e.muscleGroup,
    trackingType: type ?? e.trackingType,
    loadMode: mode ?? e.loadMode,
    equipment: equipment,
    perDumbbell: pair,
  );
  return (await exercises.getById(e.id))!;
}

void main() {
  test('logged sets rule out types and loads that would misread them', () {
    const none = LoggedSets();
    const plain = LoggedSets(any: true);
    const added = LoggedSets(any: true, added: true);
    const assisted = LoggedSets(any: true, assisted: true);
    expect(none.allowsType(_weights, TrackingType.distance), isTrue);
    expect(plain.allowsType(_weights, _body), isFalse);
    expect(plain.allowsType(_weights, _weights), isTrue);
    // The same numbers, with or without the body weight.
    expect(plain.allowsType(_body, _reps), isTrue);
    expect(plain.allowsType(_reps, _body), isTrue);
    expect(added.allowsType(_body, _reps), isFalse);

    List<LoadMode> modes(LoggedSets l, LoadMode from) => [
      for (final m in LoadMode.values)
        if (l.allowsMode(from, m)) m,
    ];
    expect(modes(plain, LoadMode.none), LoadMode.values);
    expect(modes(added, LoadMode.added), [LoadMode.added]);
    expect(modes(assisted, LoadMode.assisted), [LoadMode.assisted]);
    // Changed by an older version: it can stay or be put right.
    expect(modes(added, LoadMode.none), [LoadMode.none, LoadMode.added]);
  });

  group('repository', () {
    setUp(_open);
    tearDown(() => db.close());

    test('knows what was logged', () async {
      final e = await _create(_body, mode: LoadMode.added);
      (bool, bool, bool) flags(LoggedSets l) => (l.any, l.added, l.assisted);
      expect(flags(await exercises.loggedSets(e.id)), (false, false, false));
      // Being in a workout is not enough, but it can't be deleted any more.
      final id = await workouts.start();
      final (_, sets) = await workouts.addExercise(
        id,
        e.id,
        position: 0,
        sets: 3,
      );
      expect(flags(await exercises.loggedSets(e.id)), (false, false, false));
      expect(await exercises.isUsed(e.id), isTrue);
      // A typed set counts before its ✓.
      await workouts.writeSets([sets[0].copyWith(reps: const Value(5))]);
      expect(flags(await exercises.loggedSets(e.id)), (true, false, false));
      await workouts.writeSets([sets[1].copyWith(loadKg: const Value(10))]);
      expect(flags(await exercises.loggedSets(e.id)), (true, true, false));
      await workouts.writeSets([sets[2].copyWith(loadKg: const Value(-10))]);
      expect(flags(await exercises.loggedSets(e.id)), (true, true, true));
    });

    test('keeps the load mode that logged weights need', () async {
      final e = await _create(_body, mode: LoadMode.added);
      await _log(e, [10]);
      for (final m in [LoadMode.none, LoadMode.assisted]) {
        expect((await _update(e, mode: m)).loadMode, LoadMode.added);
      }
      expect((await _update(e, type: _reps)).trackingType, _body);
      // The type is free as long as nothing was logged.
      final id = await workouts.start();
      final live = await exercises.create(
        name: 'New',
        muscleGroup: MuscleGroup.core,
        trackingType: _weights,
      );
      await workouts.addExercise(id, live.id, position: 0);
      expect((await _update(live, type: _reps)).trackingType, _reps);
    });

    test('a planned weight is known and rules out nothing', () async {
      final e = await _create(_weights, equipment: Equipment.barbell);
      Future<void> plan(double? kg) => TemplateRepository(db).save(
        name: 'Day',
        items: [
          TemplateItem(
            exercise: e,
            sets: [SetPlan(loadKg: kg, repsMin: 5)],
          ),
        ],
      );
      await plan(null);
      expect((await exercises.loggedSets(e.id)).hasWeights, isFalse);
      await plan(100);
      final l = await exercises.loggedSets(e.id);
      expect(
        (l.any, l.added, l.planned, l.hasWeights),
        (false, false, true, true),
      );
      expect(l.allowsType(_weights, _reps), isTrue);
    });

    test('bodyweight and reps only trade places, with the volume', () async {
      final e = await _create(_body);
      final id = await _log(e, [null, null]);
      Future<double> volume() async =>
          (await workouts.load(id))!.workout.totalVolumeKg;
      expect(await volume(), 1600);
      expect((await _update(e, type: _reps)).trackingType, _reps);
      expect(await volume(), 0);
      expect((await _update(e, type: _body)).trackingType, _body);
      expect(await volume(), 1600);
    });

    test('reps only leaves no zero weights behind', () async {
      final e = await _create(_body, mode: LoadMode.added);
      await _log(e, [0]);
      await _update(e, type: _reps);
      expect((await db.select(db.workoutSets).getSingle()).loadKg, null);
    });

    test('weights it no longer takes still count as entered', () async {
      final e = await _create(
        _body,
        mode: LoadMode.added,
        equipment: Equipment.dumbbell,
        pair: true,
      );
      final id = await _log(e, [10]);
      Future<double> volume() async =>
          (await workouts.load(id))!.workout.totalVolumeKg;
      expect(await volume(), 1000);
      // Older versions allowed this.
      for (final m in [LoadMode.none, LoadMode.assisted]) {
        await db
            .update(db.exercises)
            .write(ExercisesCompanion(loadMode: Value(m)));
        // The editor doesn’t ask about pairs then.
        final kept = await _update(e.copyWith(loadMode: m), pair: false);
        expect((kept.perDumbbell, await volume()), (true, 1000));
      }
      final now = await _update(e, mode: LoadMode.added, pair: false);
      expect((now.perDumbbell, await volume()), (false, 900));
    });

    test('a target it can’t have doesn’t come back', () async {
      final e = await _create(
        _body,
        mode: LoadMode.added,
        equipment: Equipment.dumbbell,
        pair: true,
      );
      final templates = TemplateRepository(db);
      final id = await templates.save(
        name: 'Push',
        items: [
          TemplateItem(
            exercise: e,
            sets: const [SetPlan(loadKg: 10, repsMin: 5)],
          ),
        ],
      );
      Future<SetPlan> plan() async =>
          (await templates.get(id))!.items.single.sets.single;
      // Other edits leave it alone.
      await _update(e);
      expect(await plan(), const SetPlan(loadKg: 10, repsMin: 5));
      final none = await _update(e, mode: LoadMode.none, pair: false);
      await _update(none, mode: LoadMode.added, pair: false);
      expect(await plan(), const SetPlan(repsMin: 5));

      // Older versions left it in the template.
      await db
          .update(db.exercises)
          .write(const ExercisesCompanion(loadMode: Value(LoadMode.none)));
      await db
          .update(db.templateSets)
          .write(const TemplateSetsCompanion(loadKg: Value(10)));
      await _update(none, mode: LoadMode.added);
      expect(await plan(), const SetPlan(repsMin: 5));
    });

    test('knows whether templates plan reps or a time', () async {
      final templates = TemplateRepository(db);
      Future<(bool, bool)> planned(TrackingType type, SetPlan plan) async {
        await db.delete(db.workoutTemplates).go();
        await db.delete(db.exercises).go();
        final e = await _create(type);
        await templates.save(
          name: 'A',
          items: [
            TemplateItem(exercise: e, sets: [plan]),
          ],
        );
        final l = await exercises.loggedSets(e.id);
        expect(l.any, isFalse);
        return (l.hasWeights, l.hasCounts);
      }

      expect(await planned(_weights, const SetPlan()), (false, false));
      expect(await planned(_weights, const SetPlan(loadKg: 40)), (true, false));
      expect(await planned(_reps, const SetPlan(repsMin: 8)), (false, true));
      expect(
        await planned(TrackingType.duration, const SetPlan(seconds: 30)),
        (false, true),
      );
    });

    test('a backup of version 7 has no distance unit', () async {
      await exercises.create(
        name: 'Swim',
        muscleGroup: MuscleGroup.fullBody,
        trackingType: TrackingType.distance,
        distanceUnit: DistanceUnit.m,
      );
      final bytes = await BackupService(db).export();
      Uint8List file(int version, void Function(Map<String, Object?>) edit) {
        final m = jsonDecode(utf8.decode(bytes)) as Map<String, Object?>;
        m['version'] = version;
        edit((m['exercises']! as List<Object?>).single! as Map<String, Object?>);
        return Uint8List.fromList(utf8.encode(jsonEncode(m)));
      }

      final old = parseBackup(file(7, (e) => e.remove('distanceUnit')));
      expect(old.exercises.single.distanceUnit.value, null);
      expect(
        () => parseBackup(file(8, (e) => e['distanceUnit'] = 'ft')),
        throwsA(isA<BackupFormatException>()),
      );
    });

    test('a backup can’t give reps only a weight', () async {
      final e = await _create(_reps);
      await _log(e, [10]);
      final backup = BackupService(db);
      await backup.import(await backup.export());
      final set = await db.select(db.workoutSets).getSingle();
      expect((set.loadKg, set.reps), (null, 10));
    });

    test('a backup restores loads that no longer fit the exercise', () async {
      final e = await _create(_body, mode: LoadMode.added);
      await _log(e, [10, 0, null]);
      // Older versions allowed this.
      for (final m in LoadMode.values) {
        await db
            .update(db.exercises)
            .write(ExercisesCompanion(loadMode: Value(m)));
        final backup = BackupService(db);
        await backup.import(await backup.export());
        final sets = await db.select(db.workoutSets).get();
        expect([for (final s in sets) s.loadKg], [10, 0, null]);
        expect((await db.select(db.exercises).getSingle()).loadMode, m);
      }
    });

    test('a backup keeps reps only, bands and the distance unit', () async {
      await exercises.adopt(
        exerciseCatalog.singleWhere((e) => e.name == 'Band pull-apart'),
      );
      await exercises.create(
        name: 'Swim',
        muscleGroup: MuscleGroup.fullBody,
        trackingType: TrackingType.distance,
        distanceUnit: DistanceUnit.m,
      );
      final before = await db.select(db.exercises).get();
      final backup = BackupService(db);
      await backup.import(await backup.export());
      expect(await db.select(db.exercises).get(), before);
      expect(
        [for (final e in before) (e.trackingType, e.equipment, e.distanceUnit)],
        [
          (_reps, Equipment.band, null),
          (TrackingType.distance, Equipment.none, DistanceUnit.m),
        ],
      );
      // Other edits leave the unit alone.
      expect((await _update(before.last)).distanceUnit, DistanceUnit.m);
    });

    test('weights of one side survive the loss of their equipment', () async {
      final equipment = EquipmentRepository(db);
      final sled = await equipment.save(name: 'Sled', barWeightKg: 0);
      final e = await _create(
        _weights,
        equipment: Equipment.other,
        customId: sled.id,
        entry: PlateEntry.oneSide,
      );
      final id = await _log(e, [40]);
      await equipment.delete(sled.id);
      final kept = await _update(e, equipment: Equipment.other);
      expect(kept.plateEntry, PlateEntry.oneSide);
      expect((await workouts.load(id))!.workout.totalVolumeKg, 800);
    });
  });

  group('reps only', () {
    SetFact fact(TrackingType type, {int reps = 12, double? load}) => SetFact(
      workoutId: 1,
      startedAt: DateTime(2026),
      exerciseId: 1,
      type: type,
      mode: LoadMode.none,
      loadKg: load,
      reps: reps,
      bodyweightKg: 80,
    );

    test('has reps and no load, volume or rep maxes', () {
      final f = fact(_reps);
      expect((f.isLogged, f.volume, f.strengthLoad), (true, 0, null));
      expect(metricsFor(_reps, LoadMode.none), [TrendMetric.reps]);
      expect(metricValue(TrendMetric.reps, [f]), 12);
      expect(hasRepMaxes(_reps, LoadMode.none), isFalse);
      expect(
        fmtSet(type: _reps, loadKg: null, reps: 12, unit: WeightUnit.kg),
        '12 reps',
      );
      expect(LoadMode.added.forType(_reps), LoadMode.none);
      final e = exerciseCatalog.singleWhere((e) => e.name == 'Crunch');
      expect(exerciseSubtitle(e), 'Reps only');
      expect(takesLoad(e), isFalse);
      expect(
        const SetPlan(loadKg: 20, repsMin: 8, repsMax: 12).fitting(e),
        const SetPlan(repsMin: 8, repsMax: 12),
      );
    });
  });

  group('a running workout', () {
    late ProviderContainer container;
    late WorkoutEditor editor;

    setUp(() {
      TestWidgetsFlutterBinding.ensureInitialized();
      _open();
    });
    tearDown(() async {
      container.dispose();
      await pumpEventQueue();
      await db.close();
    });

    Future<DraftExercise Function()> start(int id) async {
      container = ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(db),
          initialSettingsProvider.overrideWithValue(
            await SettingsRepository(db).get(),
          ),
        ],
      );
      final provider = workoutEditorProvider(id);
      container.listen(provider, (_, _) {});
      await container.read(provider.future);
      editor = container.read(provider.notifier);
      return () => container.read(provider).requireValue.exercises.single;
    }

    test('keeps a weight that the exercise no longer has', () async {
      final e = await _create(_body, mode: LoadMode.added);
      final id = await _log(e, [20], finish: false);
      await db
          .update(db.exercises)
          .write(const ExercisesCompanion(loadMode: Value(LoadMode.none)));
      final ex = await start(id);
      final set = ex().sets.single.id;
      editor
        ..toggleDone(ex().id, set)
        ..toggleDone(ex().id, set);
      expect(
        (ex().sets.single.isCompleted, ex().sets.single.loadKg),
        (true, 20),
      );
    });

    test('counts its bests the new way after a change of type', () async {
      final e = await _create(_reps);
      await _log(e, [null]);
      final id = await workouts.start();
      await workouts.addExercise(id, e.id, position: 0);
      final ex = await start(id);
      expect((ex().bests?.mostReps, ex().bests?.e1rm), (10, null));
      await editor.refreshExercise(await _update(e, type: _body));
      expect(ex().bests?.e1rm, greaterThan(80));
    });

    test('follows a change of type made before it was opened', () async {
      final e = await _create(_weights);
      final id = await workouts.start();
      final (_, sets) = await workouts.addExercise(id, e.id, position: 0);
      await workouts.writeSets([
        sets.single.copyWith(
          setType: SetType.warmup,
          targetType: const Value(SetType.warmup),
          targetLoadKg: const Value(40),
          targetRepsMin: const Value(10),
        ),
      ]);
      await _update(e, type: TrackingType.duration);
      final ex = await start(id);
      final set = ex().sets.single;
      expect((set.setType, set.targetType), (SetType.normal, SetType.normal));
      expect(set.plan.hasTarget, isFalse);
    });

    test('drops the stopwatch and warm-ups after a change of type', () async {
      final e = await _create(TrackingType.duration);
      final id = await workouts.start();
      await workouts.addExercise(id, e.id, position: 0);
      final ex = await start(id);
      final watch = setStopwatchProvider;
      container.listen(watch, (_, _) {});
      container.read(watch.notifier).start(ex().sets.single.id);
      await editor.refreshExercise(await _update(e));
      expect(container.read(watch), isNotNull);
      final weights = await _update(e, type: _weights);
      await editor.refreshExercise(weights);
      expect(container.read(watch), isNull);

      editor.setType(ex().id, ex().sets.single.id, SetType.warmup);
      await editor.writeOut();
      final timed = await _update(weights, type: TrackingType.duration);
      await editor.refreshExercise(timed);
      expect(ex().sets.single.setType, SetType.normal);
    });

    test('drops the stopwatch and set types that no longer fit', () async {
      final plank = await _create(TrackingType.duration);
      final id = await workouts.start();
      await workouts.addExercise(id, plank.id, position: 0);
      final ex = await start(id);
      final watch = setStopwatchProvider;
      container.listen(watch, (_, _) {});
      container.read(watch.notifier).start(ex().sets.single.id);
      final press = await exercises.create(
        name: 'Press',
        muscleGroup: MuscleGroup.chest,
        trackingType: _weights,
      );
      await editor.replaceExercise(ex().id, press);
      expect(container.read(watch), isNull);

      editor.setType(ex().id, ex().sets.single.id, SetType.warmup);
      await editor.replaceExercise(ex().id, plank);
      expect(ex().sets.single.setType, SetType.normal);
    });
  });

  test('the estimated max on top of the body weight counts both weights', () {
    SetFact split({required bool pair}) => SetFact(
      workoutId: 1,
      startedAt: DateTime(2026),
      exerciseId: 1,
      type: _body,
      mode: LoadMode.added,
      loadKg: 20,
      reps: 5,
      bodyweightKg: 80,
      doubleLoad: pair,
    );
    expect(split(pair: false).strengthLoad, 100);
    expect(split(pair: true).strengthLoad, 120);
  });

  test('column headings say which weight and which reps', () {
    final e = exerciseCatalog.first;
    String heads(Exercise e) =>
        '${loadHeader(e, WeightUnit.kg)}, ${countHeader(e)}';
    expect(heads(e), 'KG, REPS');
    expect(
      heads(e.copyWith(perDumbbell: true, perSide: true)),
      'KG EACH, REPS / SIDE',
    );
    expect(
      heads(e.copyWith(plateEntry: PlateEntry.oneSide)),
      'KG / SIDE, REPS',
    );
    expect(heads(e.copyWith(plateEntry: PlateEntry.oneEnd)), 'KG / END, REPS');
    expect(
      heads(e.copyWith(trackingType: _body, loadMode: LoadMode.assisted)),
      '${kMinus}KG, REPS',
    );
    expect(
      heads(e.copyWith(trackingType: TrackingType.duration, perSide: true)),
      'KG, TIME / SIDE',
    );
  });

  test('SZ and EZ find the same bar', () {
    final curl = exerciseCatalog.singleWhere((e) => e.name == 'EZ bar curl');
    for (final q in ['sz', 'ez', 'sz bar curl', 'SZ-Bar']) {
      expect(
        rankExercises(exerciseCatalog, query: q).exercises,
        contains(curl),
        reason: q,
      );
    }
    // Who took it under its old name isn't offered it again.
    expect(
      suggestedExercises([curl.copyWith(name: 'SZ bar curl')]),
      isNot(contains(curl)),
    );
  });

  group('editor', () {
    late UserSettings settings;
    tearDown(() => db.close());

    Future<void> settle(WidgetTester tester) async {
      await tester.runAsync(pumpEventQueue);
      await tester.pumpAndSettle();
    }

    // The database closes in tearDown: here it would wait for its streams.
    Future<void> close(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    }

    Widget app(Widget home, {Map<int, CustomEquipment> custom = const {}}) =>
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            initialSettingsProvider.overrideWithValue(settings),
            initialCustomEquipmentProvider.overrideWithValue(custom),
          ],
          child: MaterialApp(theme: AppTheme.dark(), home: home),
        );

    Future<void> tap(WidgetTester tester, Finder f) async {
      await tester.ensureVisible(f);
      await tester.pumpAndSettle();
      await tester.tap(f);
      await settle(tester);
    }

    Finder chip(String label) => find.widgetWithText(ChoiceChip, label);

    List<String> enabled(WidgetTester tester, List<String> labels) => [
      for (final l in labels)
        if (tester.widget<ChoiceChip>(chip(l)).onSelected != null) l,
    ];

    List<String> notices(WidgetTester tester) => [
      for (final h in tester.widgetList<HintText>(find.byType(HintText)))
        if (h.notice) h.text,
    ];

    /// Opens the editor of what [seed] creates.
    Future<Exercise? Function()> open(
      WidgetTester tester,
      Future<Exercise?> Function() seed, {
      double? bodyweightKg = 80,
      String? name,
    }) async {
      tester.view.physicalSize = const Size(411, 890);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      Exercise? existing;
      var custom = <int, CustomEquipment>{};
      await tester.runAsync(() async {
        _open();
        await SettingsRepository(db)
            .write(AppSettingsCompanion(bodyweightKg: Value(bodyweightKg)));
        settings = await SettingsRepository(db).get();
        existing = await seed();
        custom = await EquipmentRepository(db).all();
      });
      Exercise? saved;
      await tester.pumpWidget(
        app(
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
          custom: custom,
        ),
      );
      await tap(tester, find.text('Open'));
      return () => saved;
    }

    const types = ['Weights', 'Bodyweight', 'Reps only', 'Time', 'Distance'];
    const modes = ['Unweighted', 'Weighted', 'Assisted'];

    testWidgets('logged weights lock the type and the load', (tester) async {
      await open(tester, () async {
        final e = await _create(_body, mode: LoadMode.added);
        await _log(e, [10]);
        return e;
      });
      expect(enabled(tester, types), ['Bodyweight']);
      expect(enabled(tester, modes), ['Weighted']);
      expect(
        find.text('The other types don’t fit your logged sets.'),
        findsOneWidget,
      );
      expect(
        find.text('The others don’t fit your logged sets.'),
        findsOneWidget,
      );
      expect(notices(tester), isEmpty);
      await close(tester);
    });

    testWidgets('sets without a weight can drop the body weight', (
      tester,
    ) async {
      final saved = await open(tester, () async {
        final e = await _create(_body);
        await _log(e, [null]);
        return e;
      });
      expect(enabled(tester, types), ['Bodyweight', 'Reps only']);
      expect(enabled(tester, modes), modes);
      await tap(tester, chip('Reps only'));
      expect(notices(tester), ['Past volume will be recalculated.']);
      expect(find.text('Unweighted'), findsNothing);
      await tap(tester, find.text('Save'));
      expect(saved()?.trackingType, _reps);
      await close(tester);
    });

    testWidgets('changes to how logged sets count are announced', (
      tester,
    ) async {
      await open(tester, () async {
        final e = await _create(
          _weights,
          equipment: Equipment.barbell,
          entry: PlateEntry.oneSide,
        );
        await _log(e, [40]);
        return e;
      });
      const weights =
          'When you save, you can convert the weights entered so far.';
      const reps = 'When you save, you can convert the reps entered so far.';
      expect(notices(tester), isEmpty);
      await tap(tester, chip('One end'));
      expect(notices(tester), [weights]);
      await tap(tester, chip('Per side'));
      expect(notices(tester), isEmpty);
      await tap(tester, find.text('Reps per side'));
      expect(notices(tester), [reps]);
      await tap(tester, find.text('Reps per side'));
      // So is what another equipment changes along the way.
      await tap(tester, chip('Machine'));
      expect(notices(tester), [weights]);
      await tap(tester, chip('Dumbbell'));
      expect(notices(tester), [weights]);
      expect(
        tester.widget<ChoiceChip>(chip('Total')).selected,
        isTrue,
        reason: 'logged weights are not made a pair',
      );
      await tap(tester, chip('Each of two'));
      expect(notices(tester), [weights]);

      // Back where it started, there is nothing to discard.
      await tap(tester, chip('Barbell'));
      expect(tester.widget<ChoiceChip>(chip('Per side')).selected, isTrue);
      await tap(tester, find.byTooltip('Close'));
      expect(find.text('Edit exercise'), findsNothing);
      await close(tester);
    });

    testWidgets('planned reps are announced without a logged set', (
      tester,
    ) async {
      await open(tester, () async {
        final e = await _create(_weights);
        await TemplateRepository(db).save(
          name: 'Push',
          items: [
            TemplateItem(exercise: e, sets: const [SetPlan(repsMin: 8)]),
          ],
        );
        return e;
      });
      await tap(tester, find.text('Reps per side'));
      expect(notices(tester), [
        'When you save, you can convert the reps entered so far.',
      ]);
      await close(tester);
    });

    testWidgets('equipment edited from the form counts at once', (
      tester,
    ) async {
      await open(tester, () async {
        final trap = await EquipmentRepository(
          db,
        ).save(name: 'Trap bar', barWeightKg: 25);
        final e = await _create(
          _weights,
          equipment: Equipment.other,
          customId: trap.id,
        );
        await _log(e, [80]);
        return e;
      });
      await tap(tester, chip('Per side'));
      expect(notices(tester), hasLength(1));
      final container = ProviderScope.containerOf(
        tester.element(find.byType(ExerciseEditorSheet)),
      );
      final trap = container.read(customEquipmentProvider).values.single;
      await tester.runAsync(
        () => container
            .read(customEquipmentProvider.notifier)
            .save(id: trap.id, name: trap.name),
      );
      await settle(tester);
      expect(chip('Per side'), findsNothing);
      expect(notices(tester), isEmpty);
      await close(tester);
    });

    testWidgets('a new exercise asks for what its type needs', (tester) async {
      final saved = await open(tester, () async => null, bodyweightKg: null);
      await tester.enterText(find.byType(TextField).first, 'Swim');
      await tap(tester, find.text('Main muscle'));
      await tap(tester, find.widgetWithText(ListTile, 'Back'));

      // Bands mostly have no weight to enter.
      expect(find.text('Use Reps only'), findsNothing);
      await tap(tester, chip('Band'));
      await tap(tester, find.text('Use Reps only'));
      expect(tester.widget<ChoiceChip>(chip('Reps only')).selected, isTrue);
      expect(find.text('Use Reps only'), findsNothing);

      // Without a body weight there is a way to set it.
      await tap(tester, chip('Bodyweight'));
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

      await tap(tester, chip('Distance'));
      expect(enabled(tester, modes.take(2).toList()), hasLength(2));
      expect(chip('Assisted'), findsNothing);
      expect(find.text('Reps per side'), findsNothing);
      expect(tester.widget<ChoiceChip>(chip('Kilometers')).selected, isTrue);
      await tap(tester, chip('Meters'));
      await tap(tester, find.text('Create'));
      final e = saved()!;
      expect(
        (e.trackingType, e.distanceUnit),
        (TrackingType.distance, DistanceUnit.m),
      );
      expect(e.distanceIn(WeightUnit.kg), DistanceUnit.m);
      await close(tester);
    });

    List<String> selected(WidgetTester tester) => [
      for (final c in tester.widgetList<ChoiceChip>(find.byType(ChoiceChip)))
        if (c.selected) (c.label as Text).data!,
    ];
    const filled = 'Filled in from the name. Change what doesn’t fit.';
    Future<void> type(WidgetTester tester, String name) async {
      await tester.enterText(find.byType(TextField).first, name);
      await settle(tester);
    }

    testWidgets('a name fills in the form until it is changed', (tester) async {
      final saved = await open(tester, () async => null);
      expect(find.text(filled), findsNothing);
      await type(tester, 'Dumbbell bench press');
      expect(selected(tester), ['Weights', 'Dumbbell', 'Each of two']);
      expect(find.text('Chest'), findsOneWidget);
      expect(find.text('Shoulders, Triceps'), findsOneWidget);
      expect(find.text(filled), findsOneWidget);
      // Another name starts over.
      await type(tester, 'Weighted pull-up');
      expect(selected(tester), ['Bodyweight', 'Weighted', 'None']);
      expect(find.text('Back'), findsOneWidget);
      await type(tester, 'Zercher thing');
      expect(selected(tester), ['Weights', 'None']);
      expect(find.text(filled), findsNothing);

      // What the user has set stays, the rest still follows.
      await type(tester, 'Bench press');
      await tap(tester, chip('Per side'));
      expect(find.text(filled), findsNothing);
      await type(tester, 'Cable curl');
      expect(selected(tester), ['Weights', 'Barbell', 'Per side']);
      expect(find.text('Biceps'), findsOneWidget);
      await tap(tester, find.text('Main muscle'));
      await tap(tester, find.widgetWithText(ListTile, 'Triceps'));
      await type(tester, 'Plank');
      expect(selected(tester), ['Weights', 'Barbell', 'Per side']);
      await tap(tester, find.text('Create'));
      final e = saved()!;
      expect(
        (e.name, e.muscleGroup, e.equipment, e.plateEntry),
        ('Plank', MuscleGroup.triceps, Equipment.barbell, PlateEntry.oneSide),
      );
      await close(tester);
    });

    testWidgets('a name from the search is read, cut and no change', (
      tester,
    ) async {
      final saved = await open(
        tester,
        () async => null,
        name: 'Pull-up ${'very ' * 12}slow',
      );
      expect(find.text(filled), findsOneWidget);
      await tap(tester, find.byTooltip('Close'));
      expect(
        find.text('New exercise'),
        findsNothing,
        reason: 'nothing to lose',
      );
      await tap(tester, find.text('Open'));
      await tap(tester, find.text('Create'));
      expect(saved()?.name.length, lessThanOrEqualTo(60));
      expect(saved()?.muscleGroup, MuscleGroup.back);
      await close(tester);
    });

    testWidgets('a name that is too long for a backup is told', (tester) async {
      final saved = await open(tester, () async => null, name: 'Pull-up');
      // Each counts as one character and is stored as several.
      await type(tester, 'Pull-up ${'🏋️' * 30}');
      await tap(tester, find.text('Create'));
      expect(find.text('This name is too long'), findsOneWidget);
      expect(saved(), isNull);
      await type(tester, 'Pull-up');
      await tap(tester, find.text('Create'));
      expect(saved()?.name, 'Pull-up');
      await close(tester);
    });

    testWidgets('an existing exercise doesn’t follow its name', (tester) async {
      final saved = await open(tester, () => _create(_weights));
      await type(tester, 'Plank');
      expect(selected(tester), ['Weights', 'None']);
      expect(find.text(filled), findsNothing);
      await tap(tester, find.text('Save'));
      expect(saved()?.trackingType, _weights);
      await close(tester);
    });

    testWidgets('muscles are picked on a body', (tester) async {
      final saved = await open(tester, () async => null, name: 'Zercher thing');
      Future<void> tapBody(Offset at) async {
        final map = find.byType(BodyMap);
        final scale = tester.getSize(map).height / 218;
        await tester.tapAt(tester.getTopLeft(map) + at * scale);
        await settle(tester);
      }

      const chest = Offset(46, 50);
      const back = Offset(173, 50);
      const quads = Offset(71, 125);
      await tap(tester, find.text('Main muscle'));
      await tapBody(quads);
      expect(find.byType(BodyMap), findsNothing);
      expect(find.text('Quads'), findsOneWidget);

      await tap(tester, find.text('Also works'));
      for (final at in [chest, back, quads, chest]) {
        await tapBody(at);
      }
      await tap(tester, find.text('Done'));
      await tap(tester, find.text('Create'));
      expect(saved()?.muscleGroup, MuscleGroup.quads);
      expect(saved()?.secondaryMuscles, [MuscleGroup.back]);
      await close(tester);
    });

    Future<Exercise?> Function() bench(List<double?> loads) => () async {
      final e = await _create(_weights, equipment: Equipment.barbell);
      await _log(e, loads);
      return e;
    };
    Future<List<(double?, int?)>> stored(WidgetTester tester) async =>
        (await tester.runAsync(
          () async => [
            for (final s in await db.select(db.workoutSets).get())
              (s.loadKg, s.reps),
          ],
        ))!;
    Finder save() => find.widgetWithText(FilledButton, 'Save').last;
    const asks = 'What did you enter so far?';

    testWidgets('logged sets are converted when saving', (tester) async {
      final saved = await open(tester, bench([80, 100]));
      await tap(tester, chip('Per side'));
      await tap(tester, save());
      expect(find.text(asks), findsOneWidget);
      expect(tester.widget<FilledButton>(save()).onPressed, isNull);
      expect(find.text('40 kg per side × 10'), findsOneWidget);

      // Backing out changes nothing and keeps the form.
      await tap(tester, find.byTooltip('Close').last);
      expect(find.text(asks), findsNothing);
      expect(find.text('Edit exercise'), findsOneWidget);
      expect(await stored(tester), [(80, 10), (100, 10)]);

      await tap(tester, save());
      await tap(tester, find.text('Bar and plates'));
      await tap(tester, save());
      expect(saved()?.plateEntry, PlateEntry.oneSide);
      expect(await stored(tester), [(30, 10), (40, 10)]);
      await close(tester);
    });

    testWidgets('logged sets can keep their numbers', (tester) async {
      final saved = await open(tester, bench([80]));
      await tap(tester, find.text('Reps per side'));
      await tap(tester, save());
      await tap(tester, find.text('Already reps per side'));
      await tap(tester, save());
      expect(saved()?.perSide, isTrue);
      expect(await stored(tester), [(80, 10)]);
      await close(tester);
    });

    testWidgets('sets lighter than the bar can only be kept', (tester) async {
      final saved = await open(tester, bench([15, 40]));
      await tap(tester, chip('Per side'));
      await tap(tester, save());
      expect(
        find.textContaining('lighter than the 20\u00A0kg bar'),
        findsOneWidget,
      );
      await tap(tester, save());
      expect(saved()?.plateEntry, PlateEntry.oneSide);
      expect(await stored(tester), [(15, 10), (40, 10)]);
      await close(tester);
    });

    testWidgets('saving asks nothing when the numbers mean the same', (
      tester,
    ) async {
      final saved = await open(tester, bench([80]));
      await tap(tester, chip('Cable'));
      expect(notices(tester), isEmpty);
      await tap(tester, save());
      expect(find.text(asks), findsNothing);
      expect(saved()?.equipment, Equipment.cable);
      await close(tester);
    });

    testWidgets('an open workout shows its converted sets', (tester) async {
      tester.view.physicalSize = const Size(411, 890);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      late int id;
      await tester.runAsync(() async {
        _open();
        settings = await SettingsRepository(db).get();
        final e = (await bench([100])())!;
        id = await workouts.start();
        await workouts.addExercise(id, e.id, position: 0, sets: 2);
      });
      await tester.pumpWidget(app(WorkoutScreen(workoutId: id)));
      await settle(tester);
      // Typed and not stored yet when the editor opens.
      await tester.enterText(find.byType(TextField).first, '80');
      await tester.tap(find.byTooltip('Exercise options'));
      await tester.pumpAndSettle();
      await tap(tester, find.text('Edit exercise'));
      await tap(tester, chip('Per side'));
      await tap(tester, save());
      expect(find.textContaining('2 logged sets'), findsOneWidget);
      await tap(tester, find.text('Bar and plates'));
      await tap(tester, save());
      expect(find.text('KG / SIDE'), findsOneWidget);
      final load = tester.widget<TextField>(find.byType(TextField).first);
      expect(load.controller!.text, '30');
      expect(await stored(tester), [(40, 10), (30, null), (null, null)]);
      await close(tester);
    });

    testWidgets('kettlebells, cables and carries can be a pair', (
      tester,
    ) async {
      await open(tester, () async => null);
      expect(find.text('Each of two'), findsNothing);
      for (final q in ['Kettlebell', 'Cable']) {
        await tap(tester, chip(q));
        expect(tester.widget<ChoiceChip>(chip('Total')).selected, isTrue);
        expect(
          find.text('One ${q.toLowerCase()}, or two added up.'),
          findsOneWidget,
        );
      }
      await tap(tester, chip('Dumbbell'));
      expect(
        find.text('Enter the weight of one. Volume counts both.'),
        findsOneWidget,
      );
      // Both at once count four times the weight.
      expect(find.textContaining('split squat'), findsNothing);
      await tap(tester, find.text('Reps per side'));
      expect(find.textContaining('split squat'), findsOneWidget);
      await tap(tester, chip('Total'));
      expect(find.textContaining('split squat'), findsNothing);
      // A carry has no volume to talk about.
      await tap(tester, chip('Distance'));
      expect(chip('Each of two'), findsNothing);
      await tap(tester, chip('Weighted'));
      await tap(tester, chip('Each of two'));
      expect(find.text('Enter the weight of one.'), findsOneWidget);
      expect(tester.widget<ChoiceChip>(chip('Meters')).selected, isTrue);
      expect(tester.takeException(), isNull);
      await close(tester);
    });

    testWidgets('an archived exercise with sessions offers no delete', (
      tester,
    ) async {
      late Exercise used;
      late Exercise unused;
      await tester.runAsync(() async {
        _open();
        settings = await SettingsRepository(db).get();
        used = await _create(_weights);
        await _log(used, [40]);
        await exercises.setArchived(used.id, true);
        unused = await exercises.create(
          name: 'Unused',
          muscleGroup: MuscleGroup.core,
          trackingType: _weights,
        );
        await exercises.setArchived(unused.id, true);
      });
      for (final (e, delete) in [
        (used, findsNothing),
        (unused, findsOneWidget),
      ]) {
        final router = GoRouter(
          routes: [
            GoRoute(
              path: '/',
              builder: (_, _) => ExerciseDetailScreen(exerciseId: e.id),
            ),
          ],
        );
        addTearDown(router.dispose);
        await tester.pumpWidget(
          ProviderScope(
            key: ValueKey(e.id),
            overrides: [
              databaseProvider.overrideWithValue(db),
              initialSettingsProvider.overrideWithValue(settings),
            ],
            child: MaterialApp.router(
              theme: AppTheme.dark(),
              routerConfig: router,
            ),
          ),
        );
        await settle(tester);
        await tap(tester, find.byTooltip('Exercise options'));
        expect(find.text('Restore exercise'), findsOneWidget);
        expect(find.text('Delete exercise'), delete);
        await tester.tapAt(Offset.zero);
        await settle(tester);
      }
      await close(tester);
    });

    testWidgets('stays open until the open workouts have followed', (
      tester,
    ) async {
      late Exercise e;
      await tester.runAsync(() async {
        _open();
        settings = await SettingsRepository(db).get();
        e = await _create(_weights);
      });
      final followed = Completer<void>();
      await tester.pumpWidget(
        app(
          Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => showExerciseEditor(
                  context,
                  existing: e,
                  onSaved: (_) => followed.future,
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      await tap(tester, find.text('Open'));
      await tap(tester, find.text('Save'));
      final sheet = find.byType(ExerciseEditorSheet);
      expect(sheet, findsOneWidget);
      await tester.binding.handlePopRoute();
      await settle(tester);
      expect(sheet, findsOneWidget, reason: 'nothing to type over yet');
      followed.complete();
      await settle(tester);
      expect(sheet, findsNothing);
      await close(tester);
    });

    testWidgets('a kind the user added themselves shows once', (tester) async {
      await tester.runAsync(() async {
        _open();
        settings = await SettingsRepository(db).get();
      });
      const band = CustomEquipment(id: 1, name: 'band');
      await tester.pumpWidget(
        app(
          const Scaffold(body: ExerciseEditorSheet()),
          custom: const {1: band},
        ),
      );
      await settle(tester);
      expect(find.widgetWithText(ChoiceChip, 'band'), findsOneWidget);
      expect(find.widgetWithText(ChoiceChip, 'Band'), findsNothing);
      await close(tester);
    });

    testWidgets('reps only is logged with the reps alone', (tester) async {
      tester.view.physicalSize = const Size(411, 890);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      late int id;
      await tester.runAsync(() async {
        _open();
        settings = await SettingsRepository(db).get();
        final e = await _create(_weights);
        id = await workouts.start();
        await workouts.addExercise(id, e.id, position: 0, sets: 2);
      });
      await tester.pumpWidget(app(WorkoutScreen(workoutId: id)));
      await settle(tester);
      expect(find.text('KG'), findsOneWidget);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(WorkoutScreen)),
      );
      final provider = workoutEditorProvider(id);
      DraftExercise ex() =>
          container.read(provider).requireValue.exercises.single;

      // It became one while the workout was running.
      await tester.runAsync(() async {
        await workouts.writeSets([
          ex().sets.first.copyWith(
            setType: SetType.drop,
            targetLoadKg: const Value(40),
            targetRepsMin: const Value(15),
          ),
        ]);
        container.invalidate(provider);
        await container.read(provider.future);
        await container
            .read(provider.notifier)
            .refreshExercise(await _update(ex().exercise, type: _reps));
        await pumpEventQueue();
      });
      await settle(tester);
      final first = ex().sets.first;
      expect((first.targetLoadKg, first.targetRepsMin), (null, 15));
      final stored = await tester.runAsync(
        () => (db.select(
          db.workoutSets,
        )..where((s) => s.id.equals(first.id))).getSingle(),
      );
      expect(stored!.targetLoadKg, null);

      expect(find.text('KG'), findsNothing);
      expect(find.text('Add warm-up'), findsNothing);
      await tester.enterText(find.byType(TextField).first, '12');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await settle(tester);
      expect(ex().sets.first.isCompleted, isTrue);
      expect((ex().sets.first.loadKg, ex().sets.first.reps), (null, 12));
      expect(ex().hintFor(1), (load: null, reps: 12, increase: false));
      await close(tester);
    });
  });
}
