import 'package:drift/drift.dart';

import '../domain/equipment.dart';
import '../domain/logged_sets.dart';
import '../domain/records.dart';
import '../domain/set_plan.dart';
import '../domain/set_rewrite.dart';
import '../domain/units.dart';
import 'database.dart';

class DuplicateNameException implements Exception {
  const DuplicateNameException(this.name);
  final String name;
  @override
  String toString() => 'An exercise named "$name" already exists.';
}

class ExerciseInUseException implements Exception {
  const ExerciseInUseException();
  @override
  String toString() => 'This exercise has logged workouts. Archive it instead.';
}

class ExerciseRepository {
  ExerciseRepository(this._db);
  final AppDatabase _db;

  $ExercisesTable get _t => _db.exercises;

  Stream<List<Exercise>> watchActive() {
    final q = _db.select(_t)
      ..where((e) => e.isArchived.equals(false))
      ..orderBy([
        (e) => OrderingTerm(expression: e.name.collate(Collate.noCase)),
      ]);
    return q.watch();
  }

  Stream<List<Exercise>> watchArchived() {
    final q = _db.select(_t)
      ..where((e) => e.isArchived.equals(true))
      ..orderBy([
        (e) => OrderingTerm(expression: e.name.collate(Collate.noCase)),
      ]);
    return q.watch();
  }

  Stream<Exercise?> watchById(int id) =>
      (_db.select(_t)..where((e) => e.id.equals(id))).watchSingleOrNull();

  Future<Exercise?> getById(int id) =>
      (_db.select(_t)..where((e) => e.id.equals(id))).getSingleOrNull();

  Future<bool> _nameTaken(String name, {int? exceptId}) async {
    final q = _db.select(_t)
      ..where((e) {
        Expression<bool> c = e.name.lower().equals(name.toLowerCase());
        if (exceptId != null) c = c & e.id.equals(exceptId).not();
        return c;
      })
      ..limit(1);
    return (await q.getSingleOrNull()) != null;
  }

  static String normalizeName(String name) =>
      name.trim().replaceAll(RegExp(r'\s+'), ' ');

  Future<Exercise> create({
    required String name,
    required MuscleGroup muscleGroup,
    required TrackingType trackingType,
    LoadMode loadMode = LoadMode.none,
    String? notes,
    Equipment equipment = Equipment.none,
    bool perSide = false,
    bool perDumbbell = false,
    List<MuscleGroup> secondaryMuscles = const [],
    int? customEquipmentId,
    bool takesPlates = false,
    PlateEntry plateEntry = PlateEntry.total,
    DistanceUnit? distanceUnit,
  }) async {
    final n = normalizeName(name);
    if (n.isEmpty || n.length > 60) {
      throw ArgumentError.value(name, 'name');
    }
    if (await _nameTaken(n)) throw DuplicateNameException(n);
    final plates = _plates(trackingType, equipment, takesPlates, plateEntry);
    return _db
        .into(_t)
        .insertReturning(
          ExercisesCompanion.insert(
            name: n,
            muscleGroup: muscleGroup,
            trackingType: trackingType,
            loadMode: Value(loadMode.forType(trackingType)),
            notes: Value(_cleanNotes(notes)),
            createdAt: DateTime.now(),
            equipment: Value(equipment),
            customEquipmentId: Value(
              equipment == Equipment.other ? customEquipmentId : null,
            ),
            perSide: Value(perSide),
            perDumbbell: Value(perDumbbell),
            secondaryMuscles: Value(_secondary(secondaryMuscles, muscleGroup)),
            takesPlates: Value(plates.takesPlates),
            plateEntry: Value(plates.entry),
            distanceUnit: Value(distanceUnit),
          ),
        );
  }

  /// Stores a suggestion of `exerciseCatalog` as an exercise of the user.
  Future<Exercise> adopt(Exercise e) => create(
    name: e.name,
    muscleGroup: e.muscleGroup,
    trackingType: e.trackingType,
    loadMode: e.loadMode,
    equipment: e.equipment,
    perSide: e.perSide,
    perDumbbell: e.perDumbbell,
    secondaryMuscles: e.secondaryMuscles,
    takesPlates: e.takesPlates,
    plateEntry: e.plateEntry,
    distanceUnit: e.distanceUnit,
  );

  /// The plate settings that [type] and [equipment] can have. Custom equipment
  /// keeps the entry even when it was deleted or no longer takes plates, or
  /// logged weights would count differently.
  static ({bool takesPlates, PlateEntry entry}) _plates(
    TrackingType type,
    Equipment equipment,
    bool takesPlates,
    PlateEntry entry,
  ) {
    final weights = type == TrackingType.weights;
    final machine = weights && equipment == Equipment.machine && takesPlates;
    final own = equipment == Equipment.other;
    final any = weights && (equipment.isBar || machine || own);
    return (takesPlates: machine, entry: any ? entry : PlateEntry.total);
  }

  /// Null [equipment] (with [customEquipmentId]), [perSide], [perDumbbell],
  /// [secondaryMuscles], [takesPlates] and [plateEntry] keep the stored
  /// values. A type or load mode that the logged sets rule out does so too
  /// ([LoggedSets]). A change to what volume counts recalculates the volume of
  /// the finished workouts that contain the exercise. [rewrite] gives the
  /// numbers entered so far, logged and planned, their new form.
  Future<void> update(
    int id, {
    required String name,
    required MuscleGroup muscleGroup,
    required TrackingType trackingType,
    required LoadMode loadMode,
    String? notes,
    Equipment? equipment,
    bool? perSide,
    bool? perDumbbell,
    List<MuscleGroup>? secondaryMuscles,
    int? customEquipmentId,
    bool? takesPlates,
    PlateEntry? plateEntry,
    Value<DistanceUnit?> distanceUnit = const Value.absent(),
    SetRewrite? rewrite,
  }) async {
    final n = normalizeName(name);
    if (n.isEmpty || n.length > 60) {
      throw ArgumentError.value(name, 'name');
    }
    return _db.transaction(() async {
      if (await _nameTaken(n, exceptId: id)) throw DuplicateNameException(n);
      final current = await getById(id);
      if (current == null) return;
      final logged = await loggedSets(id);
      final type = logged.allowsType(current.trackingType, trackingType)
          ? trackingType
          : current.trackingType;
      final mode = logged.allowsMode(current.loadMode, loadMode.forType(type))
          ? loadMode.forType(type)
          : current.loadMode;
      final refit = type != current.trackingType || mode != current.loadMode;
      // What it didn’t show so far must not come back with another meaning.
      if (refit) await _refit(current);
      final adds = type == TrackingType.weights || mode == LoadMode.added;
      final plates = _plates(
        type,
        equipment ?? current.equipment,
        takesPlates ?? current.takesPlates,
        plateEntry ?? current.plateEntry,
      );
      await (_db.update(_t)..where((e) => e.id.equals(id))).write(
        ExercisesCompanion(
          name: Value(n),
          muscleGroup: Value(muscleGroup),
          trackingType: Value(type),
          loadMode: Value(mode),
          notes: Value(_cleanNotes(notes)),
          equipment: Value.absentIfNull(equipment),
          customEquipmentId: equipment == null
              ? const Value.absent()
              : Value(equipment == Equipment.other ? customEquipmentId : null),
          perSide: Value.absentIfNull(perSide),
          // Weights from before it had none still count as they were entered.
          perDumbbell: adds || !logged.added
              ? Value.absentIfNull(perDumbbell)
              : const Value.absent(),
          takesPlates: Value(plates.takesPlates),
          plateEntry: Value(plates.entry),
          distanceUnit: distanceUnit,
          secondaryMuscles: Value(
            _secondary(
              secondaryMuscles ?? current.secondaryMuscles,
              muscleGroup,
            ),
          ),
        ),
      );
      // Without a load, “no extra weight” is no weight at all.
      if (type == TrackingType.reps && type != current.trackingType) {
        final rows = _db.selectOnly(_db.workoutExercises)
          ..addColumns([_db.workoutExercises.id])
          ..where(_db.workoutExercises.exerciseId.equals(id));
        await (_db.update(_db.workoutSets)
              ..where((s) => s.workoutExerciseId.isInQuery(rows)))
            .write(const WorkoutSetsCompanion(loadKg: Value(null)));
      }
      if (rewrite != null) await _rewrite(id, rewrite);
      final saved = (await getById(id))!;
      if (refit) await _refit(saved);
      if (rewrite != null ||
          saved.trackingType != current.trackingType ||
          saved.perSide != current.perSide ||
          saved.doubleLoad != current.doubleLoad) {
        await _recomputeVolumes(id);
      }
    });
  }

  /// Drops what [e] doesn’t record from its planned sets and from the plans of
  /// its open ones.
  Future<void> _refit(Exercise e) async {
    final sets = await _setsOf(e.id).get();
    final plans = await _plansOf(e.id).get();
    await _db.batch((b) {
      for (final s in sets) {
        final now = s.isCompleted ? s : s.fitting(e);
        if (now != s) b.replace(_db.workoutSets, now);
      }
      for (final p in plans) {
        final plan = SetPlan.fromRow(p).fitting(e);
        final now = p.copyWith(
          setType: plan.type,
          loadKg: Value(plan.loadKg),
          repsMin: Value(plan.repsMin),
          repsMax: Value(plan.repsMax),
          durationSeconds: Value(plan.seconds),
          distanceM: Value(plan.metres),
        );
        if (now != p) b.replace(_db.templateSets, now);
      }
    });
  }

  Selectable<WorkoutSet> _setsOf(int exerciseId) {
    final we = _db.workoutExercises;
    final s = _db.workoutSets;
    final q =
        _db.select(s).join([
            innerJoin(
              we,
              we.id.equalsExp(s.workoutExerciseId),
              useColumns: false,
            ),
            innerJoin(
              _db.workouts,
              _db.workouts.id.equalsExp(we.workoutId),
              useColumns: false,
            ),
          ])
          ..where(we.exerciseId.equals(exerciseId))
          ..orderBy([
            OrderingTerm(expression: _db.workouts.startedAt),
            OrderingTerm(expression: we.position),
            OrderingTerm(expression: s.position),
          ]);
    return q.map((r) => r.readTable(s));
  }

  Selectable<TemplateSet> _plansOf(int exerciseId) {
    final te = _db.templateExercises;
    final ts = _db.templateSets;
    final q = _db.select(ts).join([
      innerJoin(te, te.id.equalsExp(ts.templateExerciseId), useColumns: false),
    ])..where(te.exerciseId.equals(exerciseId));
    return q.map((r) => r.readTable(ts));
  }

  /// What [rewrite] would do to the numbers of an exercise.
  Future<RewritePreview> previewRewrite(int id, SetRewrite rewrite) async {
    final all = await _setsOf(id).get();
    final plans = await _plansOf(id).get();
    final sets = [
      for (final s in all)
        if (_logsNew(s, _rewrittenSet(s, rewrite))) s,
    ];
    return RewritePreview(
      sets: sets.length,
      // Those of an open workout have targets of their own.
      targets:
          plans.where((p) => _rewrittenPlan(p, rewrite) != p).length +
          all.where((s) {
            final now = _rewrittenSet(s, rewrite);
            return now != s && !_logsNew(s, now);
          }).length,
      tooLight: [
        for (final s in all)
          if (!s.setType.isWarmup && rewrite.rulesOut(s.loadKg) ||
              !s.plan.type.isWarmup && rewrite.rulesOut(s.targetLoadKg))
            s,
        for (final p in plans)
          if (!p.setType.isWarmup && rewrite.rulesOut(p.loadKg)) p,
      ].length,
      tooMuch:
          all.where((s) => _isTooMuch(_rewrittenSet(s, rewrite))).length +
          plans.where((p) => _isPlanTooMuch(_rewrittenPlan(p, rewrite))).length,
      rounded: [
        for (final s in all)
          if ([
            s.reps,
            s.durationSeconds,
            s.targetRepsMin,
            s.targetRepsMax,
            s.targetSeconds,
          ].any(rewrite.rounds))
            s,
        for (final p in plans)
          if ([p.repsMin, p.repsMax, p.durationSeconds].any(rewrite.rounds)) p,
      ].length,
      last:
          sets.where((s) => !s.setType.isWarmup).lastOrNull ?? sets.lastOrNull,
    );
  }

  static bool _isTooMuch(WorkoutSet s) =>
      [s.loadKg, s.targetLoadKg].nonNulls.any((kg) => kg.abs() > kMaxSetKg) ||
      (s.reps ?? 0) > kMaxSetReps ||
      (s.targetRepsMax ?? s.targetRepsMin ?? 0) > kMaxPlannedReps ||
      [
        s.durationSeconds,
        s.targetSeconds,
      ].nonNulls.any((n) => n > kMaxSetSeconds);

  static bool _isPlanTooMuch(TemplateSet p) =>
      (p.loadKg ?? 0).abs() > kMaxSetKg ||
      (p.repsMax ?? p.repsMin ?? 0) > kMaxPlannedReps ||
      (p.durationSeconds ?? 0) > kMaxSetSeconds;

  static WorkoutSet _rewrittenSet(WorkoutSet s, SetRewrite x) {
    final target = x.range(s.targetRepsMin, s.targetRepsMax);
    return s.copyWith(
      loadKg: Value(x.load(s.loadKg)),
      reps: Value(x.count(s.reps)),
      durationSeconds: Value(x.count(s.durationSeconds)),
      targetLoadKg: Value(x.load(s.targetLoadKg)),
      targetRepsMin: Value(target.min),
      targetRepsMax: Value(target.max),
      targetSeconds: Value(x.count(s.targetSeconds)),
    );
  }

  /// Whether [now] says something else about what was lifted than [s].
  static bool _logsNew(WorkoutSet s, WorkoutSet now) =>
      now.loadKg != s.loadKg ||
      now.reps != s.reps ||
      now.durationSeconds != s.durationSeconds;

  static TemplateSet _rewrittenPlan(TemplateSet p, SetRewrite x) {
    final reps = x.range(p.repsMin, p.repsMax);
    return p.copyWith(
      loadKg: Value(x.load(p.loadKg)),
      repsMin: Value(reps.min),
      repsMax: Value(reps.max),
      durationSeconds: Value(x.count(p.durationSeconds)),
    );
  }

  Future<void> _rewrite(int id, SetRewrite rewrite) async {
    final sets = await _setsOf(id).get();
    final plans = await _plansOf(id).get();
    await _db.batch((b) {
      for (final s in sets) {
        final now = _rewrittenSet(s, rewrite);
        if (now != s) b.replace(_db.workoutSets, now);
      }
      for (final p in plans) {
        final now = _rewrittenPlan(p, rewrite);
        if (now != p) b.replace(_db.templateSets, now);
      }
    });
  }

  /// Rewrites [Workouts.totalVolumeKg] of the finished workouts containing
  /// [exerciseId] from their completed working sets.
  Future<void> _recomputeVolumes(int exerciseId) async {
    final w = _db.workouts;
    final we = _db.workoutExercises;
    final s = _db.workoutSets;
    final ids =
        await (_db.selectOnly(we)
              ..addColumns([we.workoutId])
              ..where(we.exerciseId.equals(exerciseId)))
            .map((r) => r.read(we.workoutId)!)
            .get();
    final workouts = await (_db.select(
      w,
    )..where((x) => x.id.isIn(ids) & x.endedAt.isNotNull())).get();
    for (final workout in workouts) {
      final rows =
          await (_db.select(s).join([
                innerJoin(we, we.id.equalsExp(s.workoutExerciseId)),
                innerJoin(_t, _t.id.equalsExp(we.exerciseId)),
              ])..where(
                we.workoutId.equals(workout.id) &
                    s.isCompleted &
                    s.setType.equalsValue(SetType.warmup).not(),
              ))
              .get();
      var volume = 0.0;
      for (final r in rows) {
        final e = r.readTable(_t);
        final set = r.readTable(s);
        volume += setVolume(
          type: e.trackingType,
          loadKg: set.loadKg,
          reps: set.reps,
          bodyweightKg: workout.bodyweightKg,
          perSide: e.perSide,
          doubleLoad: e.doubleLoad,
        );
      }
      await (_db.update(w)..where((x) => x.id.equals(workout.id))).write(
        WorkoutsCompanion(totalVolumeKg: Value(volume)),
      );
    }
  }

  /// What its sets hold, including typed ones of a running workout, and
  /// what templates plan.
  Future<LoggedSets> loggedSets(int exerciseId) async {
    final we = _db.workoutExercises;
    final s = _db.workoutSets;
    final any = s.id.count(
      filter:
          s.isCompleted |
          s.loadKg.isNotNull() |
          s.reps.isNotNull() |
          s.durationSeconds.isNotNull() |
          s.distanceM.isNotNull(),
    );
    final added = s.id.count(filter: s.loadKg.isBiggerThanValue(0));
    final assisted = s.id.count(filter: s.loadKg.isSmallerThanValue(0));
    final row =
        await (_db.selectOnly(s).join([
                innerJoin(
                  we,
                  we.id.equalsExp(s.workoutExerciseId),
                  useColumns: false,
                ),
              ])
              ..addColumns([any, added, assisted])
              ..where(we.exerciseId.equals(exerciseId)))
            .getSingle();
    final ts = _db.templateSets;
    final te = _db.templateExercises;
    final weights = ts.id.count(filter: ts.loadKg.isBiggerThanValue(0));
    final counts = ts.id.count(
      filter: ts.repsMin.isNotNull() | ts.durationSeconds.isNotNull(),
    );
    final plans =
        await (_db.selectOnly(ts).join([
                innerJoin(
                  te,
                  te.id.equalsExp(ts.templateExerciseId),
                  useColumns: false,
                ),
              ])
              ..addColumns([weights, counts])
              ..where(te.exerciseId.equals(exerciseId)))
            .getSingle();
    return LoggedSets(
      any: row.read(any)! > 0,
      added: row.read(added)! > 0,
      assisted: row.read(assisted)! > 0,
      planned: plans.read(weights)! > 0,
      plannedCounts: plans.read(counts)! > 0,
    );
  }

  /// Whether it is part of a workout, even without a set. It can't be deleted
  /// then.
  Future<bool> isUsed(int exerciseId) async {
    final we = _db.workoutExercises;
    final q = _db.selectOnly(we)
      ..addColumns([we.id])
      ..where(we.exerciseId.equals(exerciseId))
      ..limit(1);
    return (await q.getSingleOrNull()) != null;
  }

  Future<void> setArchived(int id, bool archived) =>
      (_db.update(_t)..where((e) => e.id.equals(id))).write(
        ExercisesCompanion(isArchived: Value(archived)),
      );

  /// Deletes an exercise that has never been used in a workout. Also removes
  /// it from any templates.
  Future<void> delete(int id) => _db.transaction(() async {
    if (await isUsed(id)) throw const ExerciseInUseException();
    await (_db.delete(
      _db.templateExercises,
    )..where((t) => t.exerciseId.equals(id))).go();
    await (_db.delete(_t)..where((e) => e.id.equals(id))).go();
  });

  /// Distinct secondary groups without the primary one.
  static List<MuscleGroup> _secondary(
    List<MuscleGroup> groups,
    MuscleGroup primary,
  ) => [
    for (final g in groups.toSet())
      if (g != primary) g,
  ];

  static String? _cleanNotes(String? notes) {
    final t = notes?.trim();
    return t == null || t.isEmpty ? null : t;
  }
}
