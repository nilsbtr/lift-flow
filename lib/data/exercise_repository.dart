import 'package:drift/drift.dart';

import '../domain/equipment.dart';
import '../domain/logged_sets.dart';
import '../domain/records.dart';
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
  /// the finished workouts that contain the exercise.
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
          perDumbbell: Value.absentIfNull(perDumbbell),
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
      final saved = (await getById(id))!;
      if (saved.trackingType != current.trackingType ||
          saved.perSide != current.perSide ||
          saved.doubleLoad != current.doubleLoad) {
        await _recomputeVolumes(id);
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
  /// whether templates plan a weight.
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
    final planned =
        await (_db.selectOnly(ts).join([
                innerJoin(
                  te,
                  te.id.equalsExp(ts.templateExerciseId),
                  useColumns: false,
                ),
              ])
              ..addColumns([ts.id])
              ..where(
                te.exerciseId.equals(exerciseId) &
                    ts.loadKg.isBiggerThanValue(0),
              )
              ..limit(1))
            .getSingleOrNull();
    return LoggedSets(
      any: row.read(any)! > 0,
      added: row.read(added)! > 0,
      assisted: row.read(assisted)! > 0,
      planned: planned != null,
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
