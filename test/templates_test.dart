import 'dart:convert';
import 'dart:typed_data';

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
import 'package:lift_flow/domain/supersets.dart';
import 'package:lift_flow/domain/template_sections.dart';
import 'package:lift_flow/domain/units.dart';
import 'package:lift_flow/features/gym/gym_screen.dart';
import 'package:lift_flow/features/gym/template_card.dart';
import 'package:lift_flow/features/gym/template_editor_screen.dart';
import 'package:lift_flow/features/gym/template_folders.dart';
import 'package:lift_flow/providers.dart';
import 'package:lift_flow/theme/app_icons.dart';
import 'package:lift_flow/theme/app_theme.dart';
import 'package:lift_flow/theme/tokens.dart';
import 'package:lift_flow/widgets/common.dart';
import 'package:lift_flow/widgets/set_type.dart';
import 'package:material_ui/material_ui.dart';

Future<Exercise> exercise(
  AppDatabase db,
  String name, {
  TrackingType type = TrackingType.weights,
  LoadMode mode = LoadMode.none,
}) => ExerciseRepository(db).create(
  name: name,
  muscleGroup: MuscleGroup.chest,
  trackingType: type,
  loadMode: mode,
);

void narrow(WidgetTester tester, {double scale = 1, double height = 1400}) {
  tester.view.physicalSize = Size(320, height);
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

/// The round ink of every set label has to lie on its material, which cuts it
/// off otherwise.
void expectRoundInk(WidgetTester tester) {
  final buttons = find.byType(SetTypeButton);
  expect(buttons, findsWidgets);
  for (final e in buttons.evaluate()) {
    final button = find.byWidget(e.widget);
    final ink = find.descendant(
      of: button,
      matching: find.byType(InkResponse),
    );
    final w = tester.widget<InkResponse>(ink);
    expect(w.containedInkWell, isFalse);
    final circle = Rect.fromCircle(
      center: tester.getCenter(ink),
      radius: w.radius!,
    );
    final box = Material.of(tester.element(ink)) as RenderBox;
    final ground = box.localToGlobal(Offset.zero) & box.size;
    expect(ground.intersect(circle), circle);
  }
}

/// The text field of a set in the editor, e.g. `field('Min reps', '2')`.
Finder field(String what, String set) => find.descendant(
  of: find.byWidgetPredicate(
    (w) =>
        w is Semantics &&
        (w.properties.label ?? '').startsWith(
          RegExp('$what( in [^,]+)?, ${set == 'A' ? 'AMRAP' : 'Set $set'}, '),
        ),
  ),
  matching: find.byType(TextField),
);

String textOf(WidgetTester tester, Finder f) =>
    tester.widget<TextField>(f).controller!.text;

void main() {
  test('rep fields give a range whatever is in them', () {
    expect(repsFromFields('', ''), (min: null, max: null));
    expect(repsFromFields('8', ''), (min: 8, max: null));
    expect(repsFromFields('8', '8'), (min: 8, max: null));
    expect(repsFromFields(' 8 ', '12'), (min: 8, max: 12));
    expect(repsFromFields('', '12'), (min: 12, max: null));
    expect(repsFromFields('12', '8'), (min: 8, max: 12));
    expect(repsFromFields('0', '999'), (min: 1, max: 100));
    expect(repsFromFields('x', '8'), (min: 8, max: null));
  });

  group('superset groups', () {
    test('normalize drops singletons, splits and renumbers', () {
      expect(normalizeGroups([1, null, 2, 2, 3]), [null, null, 1, 1, null]);
      expect(normalizeGroups([1, 2, 1]), [null, null, null]);
      expect(normalizeGroups([5, 5, null, 5, 5]), [1, 1, null, 2, 2]);
      expect(normalizeGroups(const []), isEmpty);
    });

    test('toggle links, merges and unlinks', () {
      expect(toggleLinkWithNext([null, null, null], 0), [1, 1, null]);
      expect(toggleLinkWithNext([1, 1, null], 1), [1, 1, 1]);
      expect(toggleLinkWithNext([1, 1, null, 2, 2], 2), [1, 1, 2, 2, 2]);
      expect(toggleLinkWithNext([1, 1, 1, 2, 2], 2), [1, 1, 1, 1, 1]);
      expect(toggleLinkWithNext([1, 1, 1], 0), [null, 1, 1]);
      // The left part is a pair, the right part alone and cleaned up.
      expect(toggleLinkWithNext([1, 1, 1], 1), [1, 1, null]);
      expect(toggleLinkWithNext([1, 1], 0), [null, null]);
      // The last exercise has no next one.
      expect(toggleLinkWithNext([null, 1, 1], 2), [null, 1, 1]);
    });

    test('reorder keeps supersets together', () {
      List<int> reorderGroupIndices(List<int?> groups, int from, int to) {
        final g = normalizeGroups(groups);
        return moveGrouped([
          for (var i = 0; i < g.length; i++) i,
        ], from, to, (i) => g[i], nearest: true);
      }

      final g = <int?>[null, 1, 1, null];
      expect(reorderGroupIndices(g, 3, 0), [3, 0, 1, 2]);
      // Inside the superset: reorders its members.
      expect(reorderGroupIndices(g, 1, 2), [0, 2, 1, 3]);
      // Dragging a member out moves the whole superset.
      expect(reorderGroupIndices(g, 1, 0), [1, 2, 0, 3]);
      expect(reorderGroupIndices(g, 2, 3), [0, 3, 1, 2]);
      // Dropping inside another superset snaps to its nearer edge.
      expect(reorderGroupIndices(g, 0, 1), [0, 1, 2, 3]);
      expect(reorderGroupIndices(g, 0, 2), [1, 2, 0, 3]);
      expect(reorderGroupIndices([1, 1, 2, 2, null], 4, 1), [4, 0, 1, 2, 3]);
      expect(reorderGroupIndices([1, 1, 2, 2, null], 4, 2), [0, 1, 4, 2, 3]);
    });

    test('items are cleaned up with their exercises', () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final a = await exercise(db, 'A');
      final b = await exercise(db, 'B');
      final c = await exercise(db, 'C');
      final items = [
        TemplateItem.uniform(exercise: a, targetSets: 3, supersetGroup: 4),
        TemplateItem.uniform(exercise: b, targetSets: 3, supersetGroup: 4),
        TemplateItem.uniform(exercise: c, targetSets: 3, supersetGroup: 9),
      ];
      expect(
        [for (final i in normalizedSupersets(items)) i.supersetGroup],
        [1, 1, null],
      );
      // Removing one member of a pair leaves no superset.
      expect(
        [
          for (final i in normalizedSupersets(items.sublist(1)))
            i.supersetGroup,
        ],
        [null, null],
      );
    });
  });

  group('plans', () {
    Exercise of(
      TrackingType type, [
      LoadMode mode = LoadMode.none,
    ]) => Exercise(
      id: 1,
      name: 'X',
      muscleGroup: MuscleGroup.chest,
      trackingType: type,
      loadMode: mode,
      isArchived: false,
      createdAt: DateTime(2025),
      equipment: Equipment.none,
      perSide: false,
      perDumbbell: false,
      secondaryMuscles: const [],
      takesPlates: false,
      plateEntry: PlateEntry.total,
    );
    final weights = of(TrackingType.weights);
    final pullUp = of(TrackingType.bodyweight, LoadMode.added);
    final assisted = of(TrackingType.bodyweight, LoadMode.assisted);
    final plank = of(TrackingType.duration);
    final carry = of(TrackingType.distance, LoadMode.added);

    test('read like the set they ask for', () {
      String fmt(SetPlan p, Exercise e) => fmtPlan(p, e, WeightUnit.kg);
      const range = SetPlan(loadKg: 80, repsMin: 8, repsMax: 12);
      expect(fmt(range, weights), '80 kg $kTimes 8–12');
      expect(fmt(const SetPlan(loadKg: 80), weights), '80 kg');
      expect(fmt(const SetPlan(repsMin: 8, repsMax: 12), weights), '8–12 reps');
      expect(fmt(const SetPlan(repsMin: 1), weights), '1 rep');
      expect(
        fmt(const SetPlan(type: SetType.amrap, repsMin: 5), weights),
        '5+ reps',
      );
      expect(fmt(const SetPlan(), weights), '');
      expect(
        fmt(const SetPlan(loadKg: 10, repsMin: 5), pullUp),
        '+10 kg $kTimes 5',
      );
      expect(
        fmt(const SetPlan(loadKg: -20, repsMin: 5), assisted),
        '${kMinus}20 kg $kTimes 5',
      );
      expect(fmt(const SetPlan(seconds: 90), plank), '1:30');
      expect(
        fmt(const SetPlan(loadKg: 32, metres: 40), carry),
        '32 kg $kTimes 40 m',
      );
    });

    test('keep only what the exercise records', () {
      const all = SetPlan(
        loadKg: 20,
        repsMin: 8,
        repsMax: 12,
        seconds: 60,
        metres: 100,
      );
      expect(
        all.fitting(weights),
        const SetPlan(loadKg: 20, repsMin: 8, repsMax: 12),
      );
      expect(all.fitting(plank), const SetPlan(seconds: 60));
      expect(all.fitting(carry), const SetPlan(loadKg: 20, metres: 100));
      expect(all.fitting(assisted), const SetPlan(repsMin: 8, repsMax: 12));
      expect(
        all.copyWith(type: SetType.amrap).fitting(weights),
        const SetPlan(type: SetType.amrap, loadKg: 20, repsMin: 8),
      );
    });

    test('an edit carries down to equal sets of the same type', () {
      const a = SetPlan(repsMin: 8);
      const b = SetPlan(repsMin: 10);
      const w = SetPlan(type: SetType.warmup, repsMin: 8);
      List<int> linked(List<SetPlan> plans, int i) =>
          linkedBelow(plans, i, (p) => p.repsMin);
      expect(linked([a, a, a], 0), [1, 2]);
      expect(linked([a, a, a], 1), [2]);
      expect(linked([a, b, a], 0), isEmpty);
      expect(linked([w, a, w, a], 1), [3]);
      expect(linked([w, a, w, a], 0), [2]);
    });

    test('equal neighbours are one run', () {
      const a = SetPlan(repsMin: 8);
      const w = SetPlan(type: SetType.warmup, repsMin: 8);
      expect(planRuns([w, a, a, w]), [
        (start: 0, end: 1),
        (start: 1, end: 3),
        (start: 3, end: 4),
      ]);
      expect(planRuns(const []), isEmpty);
    });

    test('from before sets had targets', () {
      List<SetPlan> legacy(List<SetType>? last) => plansFromLegacy(
        sets: 3,
        repsMin: 6,
        repsMax: 10,
        loadKg: 60,
        lastTypes: last,
      );
      const range = SetPlan(repsMin: 6, repsMax: 10);
      // The weight only counted until there was a session.
      expect(
        legacy(null),
        List.filled(3, range.copyWith(loadKg: () => 60)),
      );
      expect(legacy(const [SetType.warmup, SetType.failure]), [
        const SetPlan(type: SetType.warmup),
        range,
        range,
      ]);
    });
  });

  group('duplicate names', () {
    test('add copy, then count', () {
      expect(duplicateName('Push A', const []), 'Push A copy');
      expect(duplicateName('Push A', ['Push A copy']), 'Push A copy 2');
      expect(
        duplicateName('Push A', ['push a copy', 'Push A copy 2']),
        'Push A copy 3',
      );
      // A copy of a copy does not stack suffixes.
      expect(
        duplicateName('Push A copy', ['Push A', 'Push A copy']),
        'Push A copy 2',
      );
      expect(
        duplicateName('Push A copy 2', ['Push A', 'Push A copy 2']),
        'Push A copy',
      );
    });

    test('fit the name length limit', () {
      final long = 'L' * 60;
      final first = duplicateName(long, const []);
      expect(first.length, 60);
      expect(first.endsWith(' copy'), isTrue);
      final second = duplicateName(long, [first]);
      expect(second.length, 60);
      expect(second.endsWith(' copy 2'), isTrue);
      expect(second, isNot(first));
    });
  });

  group('repository', () {
    late AppDatabase db;
    late TemplateRepository repo;
    late Exercise bench;
    late Exercise row;
    late Exercise curl;

    setUp(() async {
      db = AppDatabase(NativeDatabase.memory());
      repo = TemplateRepository(db);
      bench = await exercise(db, 'Bench press');
      row = await exercise(db, 'Row');
      curl = await exercise(db, 'Curl');
    });
    tearDown(() => db.close());

    Future<List<String>> names() async => [
      for (final d in await repo.watchAll().first) d.template.name,
    ];

    test('new fields survive the editor save path', () async {
      final items = normalizedSupersets([
        TemplateItem.uniform(
          exercise: bench,
          targetSets: 4,
          repsMin: 6,
          repsMax: 10,
          restSeconds: 150,
          targetWeightKg: 82.5,
          supersetGroup: 7,
        ),
        TemplateItem.uniform(exercise: row, targetSets: 3, supersetGroup: 7),
        // A group of one is cleaned up.
        TemplateItem.uniform(exercise: curl, targetSets: 2, supersetGroup: 8),
      ]);
      final id = await repo.save(name: 'Upper', items: items);
      final got = (await repo.get(id))!.items;
      expect(got[0].restSeconds, 150);
      expect(
        got[0].sets,
        List.filled(4, const SetPlan(loadKg: 82.5, repsMin: 6, repsMax: 10)),
      );
      expect([for (final i in got) i.supersetGroup], [1, 1, null]);
      expect(got[1].restSeconds, isNull);
      expect(got[1].sets, List.filled(3, const SetPlan()));
    });

    test('supersets survive template, workout and back', () async {
      final items = normalizedSupersets([
        TemplateItem.uniform(exercise: bench, targetSets: 3, supersetGroup: 1),
        TemplateItem.uniform(exercise: row, targetSets: 3, supersetGroup: 1),
        TemplateItem.uniform(exercise: curl, targetSets: 3),
        TemplateItem.uniform(exercise: bench, targetSets: 3, supersetGroup: 2),
        TemplateItem.uniform(exercise: row, targetSets: 3, supersetGroup: 2),
        TemplateItem.uniform(exercise: curl, targetSets: 3, supersetGroup: 2),
      ]);
      final groups = [for (final i in items) i.supersetGroup];
      expect(groups, [1, 1, null, 2, 2, 2]);
      final id = await repo.save(name: 'Mixed', items: items);
      final workouts = WorkoutRepository(db);
      final wid = await workouts.start(templateId: id);
      final back = await repo.itemsFromWorkout(wid);
      expect([for (final i in back) i.supersetGroup], groups);
      final copy = await repo.save(name: 'Copy', items: back);
      expect([
        for (final i in (await repo.get(copy))!.items) i.supersetGroup,
      ], groups);
    });

    test('every set keeps its own plan, into the workout and back', () async {
      const plans = [
        SetPlan(type: SetType.warmup, loadKg: 40, repsMin: 10),
        SetPlan(loadKg: 100, repsMin: 3, repsMax: 5),
        SetPlan(type: SetType.drop, loadKg: 80, repsMin: 8),
        SetPlan(type: SetType.failure, loadKg: 60),
      ];
      final id = await repo.save(
        name: 'Push',
        items: [TemplateItem(exercise: bench, sets: plans)],
      );
      expect((await repo.get(id))!.items.single.sets, plans);

      final workouts = WorkoutRepository(db);
      final wid = await workouts.start(templateId: id);
      final sets = (await workouts.load(wid))!.exercises.single.sets;
      expect([for (final s in sets) s.plan], plans);
      expect([for (final s in sets) s.setType], [for (final p in plans) p.type]);

      // The working set is beaten, the drop set missed, and the warm-up ends
      // in failure, which wasn’t planned.
      await workouts.writeSets([
        for (final (s, kg, type) in [
          (sets[0], 40.0, SetType.failure),
          (sets[1], 105.0, SetType.normal),
          (sets[2], 75.0, SetType.drop),
          (sets[3], 60.0, SetType.failure),
        ])
          s.copyWith(
            loadKg: Value(kg),
            reps: const Value(5),
            setType: type,
            isCompleted: true,
          ),
      ]);
      await workouts.finish(wid, bodyweightKg: null);
      final back = (await repo.itemsFromWorkout(wid)).single.sets;
      expect(back, [
        const SetPlan(loadKg: 40, repsMin: 10),
        const SetPlan(loadKg: 105, repsMin: 3, repsMax: 5),
        plans[2],
        plans[3],
      ]);
      expect(await db.select(db.templateSets).get(), hasLength(4));
      // Saving again replaces the sets, and deleting takes them along.
      await repo.save(
        id: id,
        name: 'Push',
        items: [TemplateItem(exercise: bench, sets: back.sublist(0, 2))],
      );
      expect((await repo.get(id))!.items.single.sets, back.sublist(0, 2));
      expect(await db.select(db.templateSets).get(), hasLength(2));
      await repo.delete(id);
      expect(await db.select(db.templateSets).get(), isEmpty);
    });

    test('a workout without targets gives the range of its reps', () async {
      final workouts = WorkoutRepository(db);
      final wid = await workouts.start();
      final (_, sets) = await workouts.addExercise(
        wid,
        bench.id,
        position: 0,
        sets: 3,
      );
      await workouts.writeSets([
        for (final (i, s) in sets.indexed)
          s.copyWith(
            loadKg: const Value(60),
            reps: Value(12 - 2 * i),
            isCompleted: true,
          ),
      ]);
      await workouts.finish(wid, bodyweightKg: null);
      expect(
        (await repo.itemsFromWorkout(wid)).single.sets,
        List.filled(3, const SetPlan(repsMin: 8, repsMax: 12)),
      );
    });

    test('a template follows an exercise that changed its type', () async {
      final id = await repo.save(
        name: 'Push',
        items: [
          TemplateItem.uniform(exercise: bench, repsMin: 8, targetWeightKg: 60),
        ],
      );
      await (db.update(db.exercises)..where((e) => e.id.equals(bench.id)))
          .write(
            const ExercisesCompanion(
              trackingType: Value(TrackingType.duration),
            ),
          );
      expect(
        (await repo.get(id))!.items.single.sets,
        List.filled(3, const SetPlan()),
      );
    });

    test('plans survive a backup', () async {
      final pull = await exercise(
        db,
        'Assisted pull-up',
        type: TrackingType.bodyweight,
        mode: LoadMode.assisted,
      );
      const plans = [
        SetPlan(loadKg: -30, repsMin: 8, repsMax: 10),
        SetPlan(type: SetType.amrap, loadKg: -20, repsMin: 5),
      ];
      final id = await repo.save(
        name: 'Pull',
        items: [
          TemplateItem(exercise: pull, sets: plans),
          TemplateItem.uniform(exercise: curl, targetSets: 2),
        ],
      );
      final workouts = WorkoutRepository(db);
      final wid = await workouts.start(templateId: id);
      final live = (await workouts.load(wid))!;
      await workouts.writeSets([
        for (final s in live.exercises.first.sets)
          s.copyWith(reps: const Value(8), isCompleted: true),
      ]);
      await workouts.finish(wid, bodyweightKg: 80);
      final backup = BackupService(db);
      await backup.import(await backup.export());
      final items = (await repo.get(id))!.items;
      expect([for (final i in items) i.sets], [
        plans,
        List.filled(2, const SetPlan()),
      ]);
      final sets = (await workouts.load(wid))!.exercises.single.sets;
      expect([for (final s in sets) s.plan], plans);
    });

    test('a backup from before sets had targets is converted', () async {
      Map<String, Object?> item(int exerciseId) => {
        'exerciseId': exerciseId,
        'position': exerciseId,
        'targetSets': 3,
        'repsMin': 6,
        'repsMax': 10,
        'restSeconds': null,
        'targetWeightKg': 60,
        'supersetGroup': null,
      };
      // A fresh export has everything a version 6 file had but the targets.
      final backup = BackupService(db);
      final json =
          jsonDecode(utf8.decode(await backup.export())) as Map<String, Object?>;
      json['version'] = 6;
      json['templates'] = [
        {
          'id': 1,
          'name': 'Push',
          'position': 0,
          'folderId': null,
          'items': [item(bench.id), item(row.id)],
        },
      ];
      json['workouts'] = [
        {
          'id': 1,
          'templateId': 1,
          'name': 'Push',
          'startedAt': '2025-01-05T18:00:00.000Z',
          'endedAt': '2025-01-05T19:00:00.000Z',
          'bodyweightKg': null,
          'totalSets': 1,
          'totalVolumeKg': 600,
          'exerciseCount': 1,
          'note': null,
          'exercises': [
            {
              'exerciseId': bench.id,
              'position': 0,
              'targetRepsMin': 6,
              'targetRepsMax': 10,
              'note': null,
              'supersetGroup': null,
              'restSeconds': null,
              'targetWeightKg': 60,
              'sets': [
                for (final (i, type) in ['warmup', 'normal'].indexed)
                  {
                    'position': i,
                    'loadKg': 60,
                    'reps': 10,
                    'isCompleted': true,
                    'completedAt': null,
                    'setType': type,
                    'rpe': null,
                    'note': null,
                    'durationSeconds': null,
                    'distanceM': null,
                  },
              ],
            },
          ],
        },
      ];
      await backup.import(Uint8List.fromList(utf8.encode(jsonEncode(json))));
      const range = SetPlan(repsMin: 6, repsMax: 10);
      expect([for (final i in (await repo.get(1))!.items) i.sets], [
        [const SetPlan(type: SetType.warmup), range, range],
        List.filled(3, range.copyWith(loadKg: () => 60)),
      ]);
      final sets = (await WorkoutRepository(db).load(1))!.exercises.single.sets;
      expect([for (final s in sets) s.plan], [
        const SetPlan(type: SetType.warmup),
        range,
      ]);
    });

    test('target weight converts at the UI edge only', () {
      final kg = unitToKg(185, WeightUnit.lb);
      expect(kg, closeTo(83.91, 0.01));
      expect(fmtWeight(kg, WeightUnit.lb), '185');
    });

    test('duplicate copies everything next to the original', () async {
      final folder = await repo.createFolder('Upper/lower');
      final a = await repo.save(
        name: 'Push A',
        folderId: folder,
        items: [
          TemplateItem.uniform(
            exercise: bench,
            targetSets: 4,
            repsMin: 5,
            restSeconds: 180,
            targetWeightKg: 100,
            supersetGroup: 1,
          ),
          TemplateItem.uniform(exercise: row, targetSets: 2, supersetGroup: 1),
        ],
      );
      await repo.save(name: 'Legs', items: const []);
      await repo.save(name: 'Pull', items: const []);

      final copy = (await repo.duplicate(a))!;
      expect(await names(), ['Push A', 'Push A copy', 'Legs', 'Pull']);
      final got = (await repo.get(copy))!;
      expect(got.template.folderId, folder);
      expect(got.items.length, 2);
      expect(got.items[0].exercise.id, bench.id);
      expect(got.items[0].restSeconds, 180);
      expect(
        got.items[0].sets,
        List.filled(4, const SetPlan(loadKg: 100, repsMin: 5)),
      );
      expect([for (final i in got.items) i.supersetGroup], [1, 1]);

      // Positions stay a clean sequence, so Home and Gym agree on the order.
      final all = await repo.watchAll().first;
      expect([for (final d in all) d.template.position], [0, 1, 2, 3]);

      // Another copy lands right after the original, with a new name.
      await repo.duplicate(a);
      expect(await names(), [
        'Push A',
        'Push A copy 2',
        'Push A copy',
        'Legs',
        'Pull',
      ]);
      // The original is untouched.
      expect((await repo.get(a))!.items.length, 2);
      expect(await repo.duplicate(9999), isNull);
    });

    test('folders keep, move and release templates', () async {
      final upper = await repo.createFolder('Upper');
      final home = await repo.createFolder('Home gym');
      final t1 = await repo.save(name: 'T1', items: const []);
      final t2 = await repo.save(name: 'T2', items: const [], folderId: upper);
      final t3 = await repo.save(name: 'T3', items: const [], folderId: upper);
      await repo.moveToFolder(t1, home);

      var s = groupTemplates(
        await repo.watchAll().first,
        await repo.watchFolders().first,
      );
      expect(s.unfiled, isEmpty);
      expect([for (final f in s.folders) f.folder.name], ['Upper', 'Home gym']);
      expect([for (final d in s.folders[0].templates) d.template.id], [t2, t3]);
      expect([for (final d in s.folders[1].templates) d.template.id], [t1]);

      await repo.reorderFolders([home, upper]);
      await repo.setFolderCollapsed(home, true);
      final folders = await repo.watchFolders().first;
      expect([for (final f in folders) f.name], ['Home gym', 'Upper']);
      expect([for (final f in folders) f.isCollapsed], [true, false]);

      // Saving leaves the folder alone unless it is told to move.
      await repo.save(id: t2, name: 'T2', items: const []);
      expect((await repo.get(t2))!.template.folderId, upper);
      await repo.save(id: t2, name: 'T2', items: const [], move: true);
      expect((await repo.get(t2))!.template.folderId, isNull);
      await repo.moveToFolder(t2, upper);

      await repo.moveToFolder(t2, null);
      await repo.deleteFolder(upper);
      s = groupTemplates(
        await repo.watchAll().first,
        await repo.watchFolders().first,
      );
      expect([for (final d in s.unfiled) d.template.id], [t2, t3]);
      expect(s.folders.single.folder.id, home);
      expect(await names(), ['T1', 'T2', 'T3']);
    });

    test('without folders the list is flat', () async {
      await repo.save(name: 'A', items: const []);
      await repo.save(name: 'B', items: const []);
      final s = groupTemplates(await repo.watchAll().first, const []);
      expect([for (final d in s.unfiled) d.template.name], ['A', 'B']);
      expect(s.folders, isEmpty);
    });

    test('reorder within a section leaves the others in place', () {
      expect(reorderWithin([1, 2, 3, 4, 5], [2, 4, 5], [5, 2, 4]), [
        1,
        5,
        3,
        2,
        4,
      ]);
      expect(reorderWithin([1, 2, 3], [1, 2, 3], [3, 1, 2]), [3, 1, 2]);
    });

    test('summary joins superset members', () {
      final items = [
        TemplateItem.uniform(exercise: bench, targetSets: 3, supersetGroup: 1),
        TemplateItem.uniform(exercise: row, targetSets: 3, supersetGroup: 1),
        TemplateItem.uniform(exercise: curl, targetSets: 3),
      ];
      expect(templateSummary(items), 'Bench press + Row · Curl');
      expect(templateSummary(const []), '');
    });
  });

  group('screens at 320 dp', () {
    late AppDatabase db;
    late TemplateRepository repo;
    late UserSettings settings;

    setUp(() => db = AppDatabase(NativeDatabase.memory()));
    tearDown(() => db.close());

    Widget app(
      Widget home, {
      List<TemplateFolder> folders = const [],
      List<TemplateDetail> templates = const [],
    }) => ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(db),
        initialSettingsProvider.overrideWithValue(settings),
        templateFoldersProvider.overrideWith((ref) => Stream.value(folders)),
        templatesProvider.overrideWith((ref) => Stream.value(templates)),
        exercisesProvider.overrideWith(
          (ref) => Stream.value(const <Exercise>[]),
        ),
        archivedExercisesProvider.overrideWith(
          (ref) => Stream.value(const <Exercise>[]),
        ),
      ],
      child: MaterialApp(theme: AppTheme.light(), home: home),
    );

    Future<void> settle(WidgetTester tester) async {
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump();
      await tester.pump();
    }

    for (final scale in [1.0, 1.6, 2.0]) {
      testWidgets('template editor row, text ×$scale', (tester) async {
        narrow(tester, scale: scale, height: 2400);
        final items = (await tester.runAsync(() async {
          repo = TemplateRepository(db);
          settings = await SettingsRepository(db).get();
          final a = await exercise(db, 'Bench press');
          final b = await exercise(db, 'Row');
          final c = await exercise(db, 'Curl');
          return [
            TemplateItem.uniform(
              exercise: a,
              targetSets: 3,
              repsMin: 6,
              restSeconds: 120,
              targetWeightKg: 82.5,
              supersetGroup: 1,
            ),
            TemplateItem.uniform(exercise: b, targetSets: 1, supersetGroup: 1),
            TemplateItem.uniform(exercise: c, targetSets: 3),
          ];
        }))!;
        await tester.pumpWidget(
          app(
            Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => TemplateEditorScreen(initialItems: items),
                    ),
                  ),
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('Superset · 1 of 2'), findsOneWidget);
        expect(find.text('Superset · 2 of 2'), findsOneWidget);
        expect(find.byType(SupersetLink), findsOneWidget);
        expect(find.text('Rest 2:00'), findsOneWidget);
        expect(find.text('3 exercises · 7 sets'), findsOneWidget);
        expect(find.text('82.5 kg $kTimes 6'), findsOneWidget);
        expect(find.text('No target'), findsNWidgets(2));

        // Closed cards can be dragged, open ones have options. The toggle is
        // the same in the same place.
        expect(find.byTooltip('Exercise options'), findsNothing);
        expect(find.byType(ReorderableDragStartListener), findsNWidgets(3));
        final toggle = tester.getCenter(find.byTooltip('Edit sets').first);
        await tester.tap(find.byTooltip('Edit sets').first);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(tester.getCenter(find.byTooltip('Hide sets')), toggle);
        expect(find.byTooltip('Exercise options'), findsOneWidget);
        expect(find.byType(ReorderableDragStartListener), findsNWidgets(2));
        expectRoundInk(tester);

        // A row per set. Exact reps need one field only.
        String at(String what, String set) => textOf(tester, field(what, set));
        expect(find.byType(TextField), findsNWidgets(1 + 3 * 2));
        await tester.enterText(find.byType(TextField).first, 'Upper');

        // Typing reps shows the max, and a value carries down to the sets that
        // had the same.
        await tester.showKeyboard(field('Min reps', '1'));
        await tester.pump();
        expect(field('Max reps', '2'), findsNothing);
        await tester.enterText(field('Max reps', '1'), '10');
        await tester.pump();
        expect(tester.takeException(), isNull);
        for (final set in ['1', '2', '3']) {
          expect((at('Min reps', set), at('Max reps', set)), ('6', '10'));
        }
        // From the second set on only.
        List<String> loads() => [
          for (final set in ['1', '2', '3']) at('Weight', set),
        ];
        await tester.enterText(field('Weight', '2'), '70');
        await tester.pump();
        expect(loads(), ['82.5', '70', '70']);
        // Passing through the value of a set doesn’t take it along.
        await tester.enterText(field('Weight', '1'), '70');
        await tester.enterText(field('Weight', '1'), '90');
        await tester.pump();
        expect(loads(), ['90', '70', '70']);

        // A typed set, which has no max, then one more.
        await tester.tap(find.text('3'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('AMRAP'));
        await tester.pumpAndSettle();
        expect(field('Reps', 'A'), findsOneWidget);
        expect(field('Max reps', 'A'), findsNothing);
        expect(find.text('+'), findsOneWidget);
        await tester.ensureVisible(find.text('Add warm-up'));
        await tester.tap(find.text('Add warm-up'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        // A deleted set can be brought back.
        await tester.tap(find.text('A'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Delete set'));
        await tester.tap(find.text('Delete set'));
        await tester.pumpAndSettle();
        expect(find.text('A'), findsNothing);
        await tester.tap(find.text('Undo'));
        await tester.pumpAndSettle();
        expect(find.text('A'), findsOneWidget);

        // Options: more rest, then unlink.
        await tester.tap(find.byTooltip('Exercise options'));
        await tester.pumpAndSettle();
        expect(find.text('Rest after each set'), findsOneWidget);
        await tester.tap(find.byTooltip('More rest'));
        await tester.pump();
        expect(find.text('2:15'), findsOneWidget);
        await tester.tap(find.byType(SwitchListTile));
        await tester.pump();
        await tester.ensureVisible(find.text('Done'));
        await tester.tap(find.text('Done'));
        await tester.pumpAndSettle();
        expect(find.text('Rest 2:15'), findsOneWidget);
        expect(find.textContaining('Superset'), findsNothing);
        expect(find.byType(SupersetLink), findsNothing);

        await tester.ensureVisible(find.byTooltip('Hide sets'));
        await tester.tap(find.byTooltip('Hide sets'));
        await tester.pumpAndSettle();
        expect(find.text('90 kg $kTimes 6–10'), findsOneWidget);
        expect(find.text('70 kg $kTimes 6–10'), findsOneWidget);
        expect(find.text('70 kg $kTimes 6+'), findsOneWidget);
        expect(tester.takeException(), isNull);

        // Link it again: a long press opens the options of a closed card.
        await tester.longPress(find.text('Bench press'));
        await tester.pumpAndSettle();
        await tester.tap(find.byType(SwitchListTile));
        await tester.pump();
        await tester.ensureVisible(find.text('Done'));
        await tester.tap(find.text('Done'));
        await tester.pumpAndSettle();
        expect(find.text('Superset · 1 of 2'), findsOneWidget);

        await tester.tap(find.text('Save'));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pumpAndSettle();
        expect(find.text('Open'), findsOneWidget);
        expect(tester.takeException(), isNull);

        final saved = (await tester.runAsync(() => repo.watchAll().first))!;
        expect(saved.single.template.name, 'Upper');
        final got = saved.single.items;
        expect(got[0].sets, const [
          SetPlan(type: SetType.warmup),
          SetPlan(loadKg: 90, repsMin: 6, repsMax: 10),
          SetPlan(loadKg: 70, repsMin: 6, repsMax: 10),
          SetPlan(type: SetType.amrap, loadKg: 70, repsMin: 6),
        ]);
        expect(got[0].restSeconds, 135);
        expect([for (final i in got) i.supersetGroup], [1, 1, null]);
      });
    }

    testWidgets('undo brings an exercise back into its superset', (
      tester,
    ) async {
      narrow(tester, height: 1600);
      final items = (await tester.runAsync(() async {
        repo = TemplateRepository(db);
        settings = await SettingsRepository(db).get();
        return [
          TemplateItem.uniform(
            exercise: await exercise(db, 'Bench press'),
            targetSets: 1,
            supersetGroup: 1,
          ),
          TemplateItem.uniform(
            exercise: await exercise(db, 'Row'),
            targetSets: 1,
            supersetGroup: 1,
          ),
        ];
      }))!;
      await tester.pumpWidget(app(TemplateEditorScreen(initialItems: items)));
      await settle(tester);

      await tester.tap(find.byTooltip('Edit sets').first);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Exercise options'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remove exercise'));
      await tester.pumpAndSettle();
      expect(find.text('Bench press removed'), findsOneWidget);
      expect(find.text('Bench press'), findsNothing);
      expect(find.byType(SupersetLink), findsNothing);

      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(find.text('Bench press'), findsOneWidget);
      expect(find.text('Superset · 1 of 2'), findsOneWidget);

      // Saving without a name leads to the field.
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('Give your template a name'), findsOneWidget);
      expect(tester.testTextInput.isVisible, isTrue);
    });

    testWidgets('screen readers hear that targets are per side', (
      tester,
    ) async {
      narrow(tester);
      final items = (await tester.runAsync(() async {
        settings = await SettingsRepository(db).get();
        final lunge = await exercise(db, 'Lunge');
        return [
          TemplateItem(
            exercise: lunge.copyWith(perSide: true),
            sets: const [SetPlan(repsMin: 8, repsMax: 12)],
          ),
        ];
      }))!;
      await tester.pumpWidget(app(TemplateEditorScreen(initialItems: items)));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Lunge'));
      await tester.pumpAndSettle();
      expect(field('Min reps per side', '1'), findsOneWidget);
      expect(field('Max reps per side', '1'), findsOneWidget);
    });

    testWidgets('a set keeps its fields when others come and go', (
      tester,
    ) async {
      narrow(tester, height: 2400);
      const plans = [
        SetPlan(repsMin: 1),
        SetPlan(repsMin: 2),
        SetPlan(repsMin: 3),
      ];
      final items = (await tester.runAsync(() async {
        settings = await SettingsRepository(db).get();
        return [
          TemplateItem(exercise: await exercise(db, 'Squat'), sets: plans),
        ];
      }))!;
      await tester.pumpWidget(app(TemplateEditorScreen(initialItems: items)));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Squat'));
      await tester.pumpAndSettle();

      List<String> reps() => [
        for (var i = 1; field('Min reps', '$i').evaluate().isNotEmpty; i++)
          textOf(tester, field('Min reps', '$i')),
      ];
      Future<void> delete() async {
        await tester.tap(find.byType(SetTypeButton).first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Delete set'));
        await tester.pumpAndSettle();
      }

      // A new set must not take the key of one that is still there.
      await delete();
      await tester.tap(find.text('Add set'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(reps(), ['2', '3', '3']);

      // Undo brings the set back to its place.
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(reps(), ['1', '2', '3', '3']);

      // Unless its place has been taken: a template holds only so many.
      await delete();
      while (reps().length < kMaxPlannedSets) {
        await tester.tap(find.text('Add set'));
        await tester.pump();
      }
      await tester.pumpAndSettle();
      expect(find.text('Undo'), findsNothing);
    });

    testWidgets('typing nonsense leaves the targets, clearing drops them', (
      tester,
    ) async {
      narrow(tester, height: 1600);
      final items = (await tester.runAsync(() async {
        settings = await SettingsRepository(db).get();
        return [
          TemplateItem(
            exercise: await exercise(db, 'Squat'),
            sets: List.filled(3, const SetPlan(loadKg: 82.5, repsMin: 5)),
          ),
        ];
      }))!;
      await tester.pumpWidget(app(TemplateEditorScreen(initialItems: items)));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Squat'));
      await tester.pumpAndSettle();
      List<String> loads() => [
        for (var i = 1; i <= 3; i++)
          textOf(tester, field('Weight in kg', '$i')),
      ];
      Future<void> type(String text) async {
        await tester.enterText(field('Weight in kg', '1'), text);
        await tester.pump();
      }

      await tester.tap(field('Weight in kg', '1'));
      await tester.pump();
      await type('.');
      expect(loads(), ['.', '82.5', '82.5']);
      await type('85');
      expect(loads(), ['85', '85', '85']);
      // A second separator is never taken.
      await type('85..5');
      expect(loads(), ['85', '85', '85']);
      await type('12345');
      expect(loads(), ['85', '85', '85']);
      await type('');
      expect(loads(), ['', '', '']);
    });

    testWidgets('a range typed into one set takes no other set along', (
      tester,
    ) async {
      narrow(tester, height: 1600);
      final items = (await tester.runAsync(() async {
        settings = await SettingsRepository(db).get();
        return [
          TemplateItem(
            exercise: await exercise(db, 'Squat'),
            sets: const [
              SetPlan(repsMin: 6, repsMax: 8),
              SetPlan(repsMin: 6, repsMax: 8),
              SetPlan(repsMin: 8, repsMax: 10),
            ],
          ),
        ];
      }))!;
      await tester.pumpWidget(app(TemplateEditorScreen(initialItems: items)));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Squat'));
      await tester.pumpAndSettle();
      final min = field('Min reps', '1');
      final max = field('Max reps', '1');
      await tester.tap(min);
      await tester.pump();
      // With the old max of 8 this is the 8–10 of the third set.
      await tester.enterText(min, '10');
      await tester.pump();
      await tester.tap(max);
      await tester.pump();
      await tester.enterText(max, '12');
      await tester.pump();
      List<String> reps(String set) => [
        textOf(tester, field('Min reps', set)),
        textOf(tester, field('Max reps', set)),
      ];
      expect(reps('2'), ['10', '12']);
      expect(reps('3'), ['8', '10']);
    });

    testWidgets('a zero clears a planned time like a load', (tester) async {
      narrow(tester, height: 1600);
      final items = (await tester.runAsync(() async {
        settings = await SettingsRepository(db).get();
        return [
          TemplateItem(
            exercise: await exercise(
              db,
              'Plank',
              type: TrackingType.duration,
            ),
            sets: List.filled(2, const SetPlan(seconds: 60)),
          ),
        ];
      }))!;
      await tester.pumpWidget(app(TemplateEditorScreen(initialItems: items)));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Plank'));
      await tester.pumpAndSettle();
      expect(textOf(tester, field('Time', '2')), '1:00');
      // The last digit would make it longer than a day, so it isn't taken.
      for (final text in ['25000', '2:50:000', 'soon']) {
        await tester.enterText(field('Time', '1'), text);
        await tester.pump();
        expect(textOf(tester, field('Time', '1')), '2:50:00');
      }
      expect(textOf(tester, field('Time', '2')), '2:50:00');
      await tester.tap(field('Time', '1'));
      await tester.pump();
      await tester.enterText(field('Time', '1'), '0');
      await tester.pump();
      expect(textOf(tester, field('Time', '2')), '');
      FocusManager.instance.primaryFocus!.unfocus();
      await tester.pump();
      expect(textOf(tester, field('Time', '1')), '');
    });

    testWidgets('undo for one exercise survives changes to a full one', (
      tester,
    ) async {
      narrow(tester, height: 3200);
      final items = (await tester.runAsync(() async {
        settings = await SettingsRepository(db).get();
        return [
          TemplateItem(
            exercise: await exercise(db, 'Squat'),
            sets: const [SetPlan(repsMin: 1), SetPlan(repsMin: 2)],
          ),
          TemplateItem(
            exercise: await exercise(db, 'Row'),
            sets: List.filled(kMaxPlannedSets, const SetPlan(repsMin: 8)),
          ),
        ];
      }))!;
      await tester.pumpWidget(app(TemplateEditorScreen(initialItems: items)));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Squat'));
      await tester.tap(find.text('Row'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(SetTypeButton).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete set'));
      await tester.pumpAndSettle();
      expect(find.text('Undo'), findsOneWidget);
      await tester.enterText(field('Weight in kg', '7'), '60');
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Undo'), findsOneWidget);
    });

    testWidgets('a template that is gone says so', (tester) async {
      narrow(tester, height: 900);
      settings = (await tester.runAsync(() => SettingsRepository(db).get()))!;
      repo = TemplateRepository(db);
      await tester.pumpWidget(app(const TemplateEditorScreen(templateId: 7)));
      await settle(tester);
      expect(find.text('Template not found'), findsOneWidget);
      expect(find.text('Save'), findsNothing);
    });

    testWidgets('the folder shows before there is one', (tester) async {
      narrow(tester, height: 900);
      settings = (await tester.runAsync(() => SettingsRepository(db).get()))!;
      repo = TemplateRepository(db);
      await tester.pumpWidget(app(const TemplateEditorScreen()));
      await settle(tester);
      await tester.tap(find.text('No folder'));
      await tester.pumpAndSettle();
      expect(find.text('No folder'), findsNWidgets(2));
      expect(find.text('New folder'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a double tap saves once', (tester) async {
      narrow(tester, height: 1200);
      settings = (await tester.runAsync(() => SettingsRepository(db).get()))!;
      repo = TemplateRepository(db);
      await tester.pumpWidget(app(const TemplateEditorScreen()));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, 'Push');
      await tester.pump();
      await tester.tap(find.text('Save'));
      await tester.tap(find.text('Save'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      final saved = (await tester.runAsync(() => repo.watchAll().first))!;
      expect(saved, hasLength(1));
    });

    testWidgets('a single value has the whole reps box', (tester) async {
      narrow(tester, height: 900);
      final items = (await tester.runAsync(() async {
        settings = await SettingsRepository(db).get();
        return [
          TemplateItem(
            exercise: await exercise(db, 'Squat'),
            sets: const [
              SetPlan(repsMin: 5),
              SetPlan(repsMin: 5, repsMax: 8),
            ],
          ),
        ];
      }))!;
      await tester.pumpWidget(app(TemplateEditorScreen(initialItems: items)));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Squat'));
      await tester.pumpAndSettle();
      double center(Finder f) => tester.getCenter(f).dx;
      expect(
        center(field('Min reps', '1')),
        closeTo(center(find.text('REPS')), 1),
      );
      expect(
        (center(field('Min reps', '2')) + center(field('Max reps', '2'))) / 2,
        closeTo(center(find.text('REPS')), 1),
      );

      // Every box of a row is equally high.
      final heights = {
        for (final box in find.byType(InputDecorator).evaluate().skip(1))
          box.size!.height,
      };
      expect(heights, hasLength(1));

      // It makes room for a max while typing, reached with the next key.
      await tester.tap(field('Min reps', '1'));
      await tester.pumpAndSettle();
      expect(field('Max reps', '1'), findsOneWidget);
      await tester.testTextInput.receiveAction(TextInputAction.next);
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(field('Max reps', '1')).focusNode!.hasFocus,
        isTrue,
      );
      // Tapping between the two lands in one of them.
      final box = tester.getRect(field('Min reps', '2')).expandToInclude(
        tester.getRect(field('Max reps', '2')),
      );
      FocusManager.instance.primaryFocus!.unfocus();
      await tester.pumpAndSettle();
      await tester.tapAt(box.center);
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(field('Min reps', '2')).focusNode!.hasFocus,
        isTrue,
      );
      await tester.tap(field('Min reps', '1'));
      await tester.pumpAndSettle();
      await tester.testTextInput.receiveAction(TextInputAction.next);
      await tester.pumpAndSettle();

      // And goes back to one value if none is entered.
      await tester.testTextInput.receiveAction(TextInputAction.next);
      await tester.pumpAndSettle();
      expect(field('Max reps', '1'), findsNothing);
      expect(
        tester.widget<TextField>(field('Weight', '2')).focusNode!.hasFocus,
        isTrue,
      );
      expect(tester.takeException(), isNull);

      // Screen readers get the set and each of its fields on their own.
      final semantics = tester.ensureSemantics();
      await tester.pump();
      for (final label in [
        'Set 2',
        'Weight in kg, Set 2',
        'Min reps, Set 2',
        'Max reps, Set 2',
      ]) {
        // A field’s hint is part of its label.
        expect(
          find.bySemanticsLabel(RegExp('^$label' r'(,|$)')),
          findsOneWidget,
          reason: label,
        );
      }
      semantics.dispose();
    });

    testWidgets('a bodyweight exercise has no weight', (tester) async {
      narrow(tester, scale: 1.6, height: 640);
      final items = (await tester.runAsync(() async {
        settings = await SettingsRepository(db).get();
        return [
          TemplateItem.uniform(
            exercise: await exercise(
              db,
              'Pull-up',
              type: TrackingType.bodyweight,
            ),
            targetSets: 3,
          ),
        ];
      }))!;
      await tester.pumpWidget(app(TemplateEditorScreen(initialItems: items)));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pull-up'));
      await tester.pumpAndSettle();
      expect(find.text('REPS'), findsOneWidget);
      expect(find.text('+KG'), findsNothing);
      expect(find.byType(TextField), findsNWidgets(1 + 3));
      await tester.tap(find.byTooltip('Exercise options'));
      await tester.pumpAndSettle();
      expect(find.text('Rest after each set'), findsOneWidget);
      // The last exercise has nothing to link with.
      expect(
        tester.widget<SwitchListTile>(find.byType(SwitchListTile)).onChanged,
        isNull,
      );
      expect(tester.takeException(), isNull);
    });

    for (final scale in [1.0, 1.6]) {
      testWidgets('gym templates with folders, text ×$scale', (tester) async {
        narrow(tester, scale: scale, height: 1600);
        final (folders, details) = (await tester.runAsync(() async {
          repo = TemplateRepository(db);
          settings = await SettingsRepository(db).get();
          final a = await exercise(db, 'Bench press');
          final b = await exercise(db, 'Row');
          final f1 = await repo.createFolder('Upper/lower with a long name');
          final f2 = await repo.createFolder('Home gym');
          final item = TemplateItem.uniform(exercise: a, targetSets: 3);
          final pair = [
            TemplateItem.uniform(exercise: a, targetSets: 3, supersetGroup: 1),
            TemplateItem.uniform(exercise: b, targetSets: 3, supersetGroup: 1),
          ];
          await repo.save(name: 'Free', items: [item]);
          await repo.save(name: 'Push', items: pair, folderId: f1);
          await repo.save(name: 'Pull', items: [item], folderId: f1);
          await repo.save(name: 'Hidden', items: [item], folderId: f2);
          await repo.setFolderCollapsed(f2, true);
          return (await repo.watchFolders().first, await repo.watchAll().first);
        }))!;
        await tester.pumpWidget(
          app(
            const GymScreen(tab: GymTab.templates),
            folders: folders,
            templates: details,
          ),
        );
        await settle(tester);
        expect(tester.takeException(), isNull);
        expect(find.byType(FolderHeader), findsNWidgets(2));
        expect(find.text('Free'), findsOneWidget);
        expect(find.text('Push'), findsOneWidget);
        expect(find.text('Bench press + Row'), findsOneWidget);
        // A closed folder names its templates instead of showing them.
        expect(find.byType(TemplateCard), findsNWidgets(3));
        expect(find.text('Hidden'), findsOneWidget);
        expect(find.text('2 templates'), findsOneWidget);

        // Tapping a header stores the new state for Home and Gym alike.
        await tester.tap(find.text('Home gym'));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        final now = (await tester.runAsync(() => repo.watchFolders().first))!;
        expect([for (final f in now) f.isCollapsed], [false, false]);

        await tester.tap(find.byTooltip('Folder options').first);
        await tester.pumpAndSettle();
        expect(find.text('Rename'), findsOneWidget);
        expect(find.text('Move up'), findsNothing);
        expect(find.text('Move down'), findsOneWidget);
        await tester.tapAt(Offset.zero);
        await tester.pumpAndSettle();

        await tester.tap(find.byTooltip('Template options').first);
        await tester.pumpAndSettle();
        expect(find.text('Duplicate'), findsOneWidget);
        expect(find.text('Move to folder'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    for (final (type, mode, heads, values) in [
      (TrackingType.duration, LoadMode.added, ['KG', 'TIME'], {'Added weight': '15', 'Time': '15'}),
      (TrackingType.distance, LoadMode.none, ['KM'], {'Distance': '15'}),
      (
        TrackingType.bodyweight,
        LoadMode.assisted,
        ['${kMinus}KG', 'REPS'],
        {'Assistance': '15', 'Min reps': '15', 'Max reps': '20'},
      ),
    ]) {
      testWidgets('${type.name} sets have their own fields', (tester) async {
        narrow(tester, scale: 2, height: 1600);
        final items = (await tester.runAsync(() async {
          repo = TemplateRepository(db);
          settings = await SettingsRepository(db).get();
          return [
            TemplateItem.uniform(
              exercise: await exercise(db, 'X', type: type, mode: mode),
              targetSets: 2,
            ),
          ];
        }))!;
        await tester.pumpWidget(app(TemplateEditorScreen(initialItems: items)));
        await tester.pumpAndSettle();
        await tester.tap(find.text('X'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        for (final h in heads) {
          expect(find.text(h), findsOneWidget);
        }
        await tester.enterText(find.byType(TextField).first, 'T');
        for (final MapEntry(:key, :value) in values.entries) {
          await tester.enterText(field(key, '1'), value);
          await tester.pump();
        }
        await tester.tap(find.text('Save'));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        final saved = (await tester.runAsync(() => repo.watchAll().first))!;
        final plan = switch (type) {
          TrackingType.duration => const SetPlan(loadKg: 15, seconds: 15),
          TrackingType.distance => const SetPlan(metres: 15000),
          _ => const SetPlan(loadKg: -15, repsMin: 15, repsMax: 20),
        };
        expect(saved.single.items.single.sets, [plan, plan]);
        expect(tester.takeException(), isNull);
      });
    }

    for (final scale in [1.0, 2.0]) {
      testWidgets('a time plan offers only its types, text ×$scale', (
        tester,
      ) async {
        narrow(tester, scale: scale, height: 1600);
        final items = (await tester.runAsync(() async {
          settings = await SettingsRepository(db).get();
          return [
            TemplateItem(
              exercise: await exercise(
                db,
                'Plank',
                type: TrackingType.duration,
              ),
              // AMRAP from before time sets lost it.
              sets: const [
                SetPlan(seconds: 60),
                SetPlan(type: SetType.amrap, seconds: 30),
              ],
            ),
          ];
        }))!;
        await tester.pumpWidget(app(TemplateEditorScreen(initialItems: items)));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Plank'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('Add set'), findsOneWidget);
        expect(find.text('Add warm-up'), findsNothing);

        await tester.tap(find.widgetWithText(SetTypeButton, '1'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        for (final t in ['Normal', 'Failure', 'Hold for as long as possible']) {
          expect(find.text(t), findsOneWidget, reason: t);
        }
        for (final t in ['Warm-up', 'Drop set', 'AMRAP']) {
          expect(find.text(t), findsNothing, reason: t);
        }
        expect(find.textContaining('reps'), findsNothing);

        // The type that is set is marked for the eye and for screen readers.
        final normal = find.widgetWithText(ListTile, 'Normal');
        final check = find.descendant(
          of: normal,
          matching: find.byType(AppIcon),
        );
        expect(
          tester.widgetList<AppIcon>(check).map((i) => i.icon),
          contains(AppIcons.checkSolid),
        );
        final semantics = tester.ensureSemantics();
        expect(
          tester.getSemantics(normal),
          isSemantics(
            label: 'Normal\nA regular working set',
            isSelected: true,
            isInMutuallyExclusiveGroup: true,
          ),
        );
        expect(
          tester.getSemantics(find.widgetWithText(ListTile, 'Failure')),
          isSemantics(
            isSelected: false,
            isInMutuallyExclusiveGroup: true,
          ),
        );
        semantics.dispose();
        // Titles line up with the delete below at any text size.
        expect(
          tester.getTopLeft(find.text('Normal')).dx,
          tester.getTopLeft(find.text('Delete set')).dx,
        );
        await tester.tap(find.text('Failure'));
        await tester.pumpAndSettle();
        expect(find.widgetWithText(SetTypeButton, 'F'), findsOneWidget);

        // Adding a set copies the target, but not an unsupported type.
        await tester.tap(find.text('Add set'));
        await tester.pumpAndSettle();
        expect(find.widgetWithText(SetTypeButton, '3'), findsOneWidget);
        expect(find.widgetWithText(SetTypeButton, 'A'), findsOneWidget);

        // The old AMRAP set shows what it is, and goes back to normal.
        await tester.tap(find.widgetWithText(SetTypeButton, 'A'));
        await tester.pumpAndSettle();
        expect(find.text('Only for sets with reps'), findsOneWidget);
        await tester.tap(find.text('Normal'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(SetTypeButton, '2'));
        await tester.pumpAndSettle();
        expect(find.text('AMRAP'), findsNothing);
        expect(tester.takeException(), isNull);
      });
    }

    for (final scale in [1.0, 1.6]) {
      testWidgets('set labels reach into the gap, text ×$scale', (
        tester,
      ) async {
        narrow(tester, scale: scale, height: 1200);
        final items = (await tester.runAsync(() async {
          settings = await SettingsRepository(db).get();
          return [
            TemplateItem.uniform(
              exercise: await exercise(db, 'Squat'),
              targetSets: 2,
            ),
          ];
        }))!;
        await tester.pumpWidget(app(TemplateEditorScreen(initialItems: items)));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Squat'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final button = find.widgetWithText(SetTypeButton, '1');
        final rect = tester.getRect(button);
        final w = SetTypeButton.widthFor(scale);
        expect(rect.width, w + 2 * SetTypeButton.slop);
        if (scale == 1) expect(rect.width, kMinTap);
        // The label stays under its heading and the fields where they were:
        // a gap after the column, which the target fills.
        final label = tester.getCenter(find.text('1')).dx;
        expect(label, closeTo(tester.getCenter(find.text('SET')).dx, 0.5));
        final weight = tester.getRect(field('Weight', '1')).left;
        expect(weight - label, closeTo(w / 2 + Space.sm, 0.5));
        expect(rect.right, closeTo(weight, 0.5));
        expectRoundInk(tester);

        // Its edge opens the menu too.
        await tester.tapAt(Offset(rect.right - 2, rect.center.dy));
        await tester.pumpAndSettle();
        expect(find.text('Normal'), findsOneWidget);
        expect(find.text('Add warm-up'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('gym templates without folders are a flat list', (
      tester,
    ) async {
      narrow(tester, scale: 1.6, height: 800);
      final details = (await tester.runAsync(() async {
        repo = TemplateRepository(db);
        settings = await SettingsRepository(db).get();
        final a = await exercise(db, 'Bench press');
        await repo.save(
          name: 'Push',
          items: [TemplateItem.uniform(exercise: a, targetSets: 3)],
        );
        await repo.save(name: 'Pull', items: const []);
        return repo.watchAll().first;
      }))!;
      await tester.pumpWidget(
        app(const GymScreen(tab: GymTab.templates), templates: details),
      );
      await settle(tester);
      expect(find.byType(FolderHeader), findsNothing);
      expect(find.text('Push'), findsOneWidget);
      expect(find.text('Pull'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
