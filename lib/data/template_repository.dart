import 'package:drift/drift.dart';

import '../domain/set_plan.dart';
import '../domain/units.dart';
import '../domain/supersets.dart';
import 'database.dart';

/// One exercise of a template with its planned sets.
class TemplateItem {
  const TemplateItem({
    required this.exercise,
    required this.sets,
    this.restSeconds,
    this.supersetGroup,
  });

  /// [targetSets] sets with the same targets.
  TemplateItem.uniform({
    required this.exercise,
    int targetSets = 3,
    int? repsMin,
    int? repsMax,
    double? targetWeightKg,
    this.restSeconds,
    this.supersetGroup,
  }) : sets = List.filled(
         targetSets,
         SetPlan(loadKg: targetWeightKg, repsMin: repsMin, repsMax: repsMax),
       );

  final Exercise exercise;

  /// Never empty once saved.
  final List<SetPlan> sets;

  /// Null uses the default rest from settings.
  final int? restSeconds;

  /// Items of one template sharing a value form a superset.
  final int? supersetGroup;

  TemplateItem copyWith({
    List<SetPlan>? sets,
    int? Function()? restSeconds,
    int? Function()? supersetGroup,
  }) => TemplateItem(
    exercise: exercise,
    sets: sets ?? this.sets,
    restSeconds: restSeconds != null ? restSeconds() : this.restSeconds,
    supersetGroup: supersetGroup != null ? supersetGroup() : this.supersetGroup,
  );
}

/// An exercise as done in a workout. Each of its sets has the plan it was
/// started with at the same index of [planned].
typedef LoggedItem = ({TemplateItem item, List<SetPlan> planned});

class TemplateDetail {
  const TemplateDetail(this.template, this.items);
  final WorkoutTemplate template;
  final List<TemplateItem> items;
}

/// [items] with superset groups cleaned up: a group left with one member is
/// dropped, groups are made of neighbors and numbered 1, 2, …
List<TemplateItem> normalizedSupersets(List<TemplateItem> items) {
  final groups = normalizeGroups([for (final i in items) i.supersetGroup]);
  return [
    for (var i = 0; i < items.length; i++)
      if (items[i].supersetGroup == groups[i])
        items[i]
      else
        items[i].copyWith(supersetGroup: () => groups[i]),
  ];
}

/// Name for a copy of [name]: "Push copy", then "Push copy 2" and so on,
/// cut so it fits [maxLength] and is not in [taken] (ignoring case).
String duplicateName(
  String name,
  Iterable<String> taken, {
  int maxLength = 60,
}) {
  final used = {for (final n in taken) n.toLowerCase()};
  final stripped = name.replaceFirst(RegExp(r' copy( \d+)?$'), '');
  final base = stripped.isEmpty ? name : stripped;
  String fit(String suffix) {
    final room = maxLength - suffix.length;
    final b = base.length > room ? base.substring(0, room).trimRight() : base;
    return '$b$suffix';
  }

  var candidate = fit(' copy');
  for (var n = 2; used.contains(candidate.toLowerCase()); n++) {
    candidate = fit(' copy $n');
  }
  return candidate;
}

class TemplateRepository {
  TemplateRepository(this._db);
  final AppDatabase _db;

  $TemplateFoldersTable get _f => _db.templateFolders;

  /// All templates with their items, ordered by position.
  Stream<List<TemplateDetail>> watchAll() => _query().watch().map(_details);

  Future<TemplateDetail?> get(int id) async =>
      _details(await _query(id).get()).singleOrNull;

  JoinedSelectStatement<HasResultSet, dynamic> _query([int? id]) {
    final t = _db.workoutTemplates;
    final te = _db.templateExercises;
    final ts = _db.templateSets;
    final e = _db.exercises;
    final q = _db.select(t).join([
      leftOuterJoin(te, te.templateId.equalsExp(t.id)),
      leftOuterJoin(e, e.id.equalsExp(te.exerciseId)),
      leftOuterJoin(ts, ts.templateExerciseId.equalsExp(te.id)),
    ]);
    if (id != null) q.where(t.id.equals(id));
    return q..orderBy([
      OrderingTerm.asc(t.position),
      OrderingTerm.asc(t.id),
      OrderingTerm.asc(te.position),
      OrderingTerm.asc(te.id),
      OrderingTerm.asc(ts.position),
    ]);
  }

  /// One row per set, in order.
  List<TemplateDetail> _details(List<TypedResult> rows) {
    final templates = <int, TemplateDetail>{};
    final sets = <int, List<SetPlan>>{};
    for (final r in rows) {
      final tpl = r.readTable(_db.workoutTemplates);
      final detail = templates[tpl.id] ??= TemplateDetail(tpl, []);
      final row = r.readTableOrNull(_db.templateExercises);
      final ex = r.readTableOrNull(_db.exercises);
      if (row == null || ex == null) continue;
      final plans = sets[row.id] ??= () {
        final list = <SetPlan>[];
        detail.items.add(
          TemplateItem(
            exercise: ex,
            sets: list,
            restSeconds: row.restSeconds,
            supersetGroup: row.supersetGroup,
          ),
        );
        return list;
      }();
      final set = r.readTableOrNull(_db.templateSets);
      // The exercise may have changed what it records since.
      if (set != null) plans.add(SetPlan.fromRow(set).fitting(ex));
    }
    return templates.values.toList();
  }

  /// Creates or replaces a template. Returns its id. An existing one only goes
  /// to [folderId] with [move].
  Future<int> save({
    int? id,
    required String name,
    required List<TemplateItem> items,
    int? folderId,
    bool move = false,
  }) => _db.transaction(() async {
    final n = name.trim();
    var tid = id;
    if (tid == null) {
      final maxPos = _db.workoutTemplates.position.max();
      final row = await (_db.selectOnly(
        _db.workoutTemplates,
      )..addColumns([maxPos])).getSingle();
      tid = await _db
          .into(_db.workoutTemplates)
          .insert(
            WorkoutTemplatesCompanion.insert(
              name: n,
              position: Value((row.read(maxPos) ?? -1) + 1),
              folderId: Value(folderId),
            ),
          );
    } else {
      await (_db.update(
        _db.workoutTemplates,
      )..where((t) => t.id.equals(tid!))).write(
        WorkoutTemplatesCompanion(
          name: Value(n),
          folderId: move ? Value(folderId) : const Value.absent(),
        ),
      );
      await (_db.delete(
        _db.templateExercises,
      )..where((t) => t.templateId.equals(tid!))).go();
    }
    for (final (i, it) in items.indexed) {
      final itemId = await _db
          .into(_db.templateExercises)
          .insert(
            TemplateExercisesCompanion.insert(
              templateId: tid,
              exerciseId: it.exercise.id,
              position: i,
              restSeconds: Value(it.restSeconds),
              supersetGroup: Value(it.supersetGroup),
            ),
          );
      final sets = it.sets.isEmpty ? const [SetPlan()] : it.sets;
      await _db.batch((b) {
        for (final (p, s) in sets.take(kMaxPlannedSets).indexed) {
          final plan = s.fitting(it.exercise);
          b.insert(
            _db.templateSets,
            TemplateSetsCompanion.insert(
              templateExerciseId: itemId,
              position: p,
              setType: Value(plan.type),
              loadKg: Value(plan.loadKg),
              repsMin: Value(plan.repsMin),
              repsMax: Value(plan.repsMax),
              durationSeconds: Value(plan.seconds),
              distanceM: Value(plan.metres),
            ),
          );
        }
      });
    }
    return tid;
  });

  /// Copies a template with everything on it, into the same folder and right
  /// after the original. Returns the copy's id, or null if [id] is gone.
  Future<int?> duplicate(int id) => _db.transaction(() async {
    final d = await get(id);
    if (d == null) return null;
    final all =
        await (_db.select(_db.workoutTemplates)..orderBy([
              (t) => OrderingTerm.asc(t.position),
              (t) => OrderingTerm.asc(t.id),
            ]))
            .get();
    final copy = await save(
      name: duplicateName(d.template.name, [for (final t in all) t.name]),
      items: d.items,
      folderId: d.template.folderId,
    );
    final order = [for (final t in all) t.id]
      ..insert(all.indexWhere((t) => t.id == id) + 1, copy);
    await reorder(order);
    return copy;
  });

  Future<void> delete(int id) =>
      (_db.delete(_db.workoutTemplates)..where((t) => t.id.equals(id))).go();

  Future<void> reorder(List<int> orderedIds) => _db.batch((b) {
    for (var i = 0; i < orderedIds.length; i++) {
      b.update(
        _db.workoutTemplates,
        WorkoutTemplatesCompanion(position: Value(i)),
        where: (t) => t.id.equals(orderedIds[i]),
      );
    }
  });

  /// Moves a template into a folder, or out of any folder with null.
  Future<void> moveToFolder(int templateId, int? folderId) =>
      (_db.update(_db.workoutTemplates)..where((t) => t.id.equals(templateId)))
          .write(WorkoutTemplatesCompanion(folderId: Value(folderId)));

  // ---------------------------------------------------------------- folders

  Stream<List<TemplateFolder>> watchFolders() =>
      (_db.select(_f)..orderBy([
            (f) => OrderingTerm.asc(f.position),
            (f) => OrderingTerm.asc(f.id),
          ]))
          .watch();

  /// Adds a folder after the existing ones. Returns its id.
  Future<int> createFolder(String name) => _db.transaction(() async {
    final maxPos = _f.position.max();
    final row = await (_db.selectOnly(_f)..addColumns([maxPos])).getSingle();
    return _db
        .into(_f)
        .insert(
          TemplateFoldersCompanion.insert(
            name: name.trim(),
            position: Value((row.read(maxPos) ?? -1) + 1),
          ),
        );
  });

  Future<void> renameFolder(int id, String name) =>
      (_db.update(_f)..where((f) => f.id.equals(id))).write(
        TemplateFoldersCompanion(name: Value(name.trim())),
      );

  /// Deletes a folder. Its templates are kept and leave the folder.
  Future<void> deleteFolder(int id) =>
      (_db.delete(_f)..where((f) => f.id.equals(id))).go();

  Future<void> reorderFolders(List<int> orderedIds) => _db.batch((b) {
    for (var i = 0; i < orderedIds.length; i++) {
      b.update(
        _f,
        TemplateFoldersCompanion(position: Value(i)),
        where: (f) => f.id.equals(orderedIds[i]),
      );
    }
  });

  Future<void> setFolderCollapsed(int id, bool collapsed) =>
      (_db.update(_f)..where((f) => f.id.equals(id))).write(
        TemplateFoldersCompanion(isCollapsed: Value(collapsed)),
      );

  /// Builds template items from a workout: its exercises, and for each set its
  /// type and target. A target that was beaten is raised to what was logged.
  /// Exercises without any target get the range of their logged reps.
  Future<List<TemplateItem>> itemsFromWorkout(int workoutId) async => [
    for (final l in await loggedItems(workoutId)) l.item,
  ];

  /// [itemsFromWorkout] together with the plan each set was started with.
  Future<List<LoggedItem>> loggedItems(int workoutId) async {
    final we = _db.workoutExercises;
    final e = _db.exercises;
    final rows =
        await (_db.select(we).join([
                innerJoin(e, e.id.equalsExp(we.exerciseId)),
              ])
              ..where(we.workoutId.equals(workoutId))
              ..orderBy([OrderingTerm.asc(we.position)]))
            .get();
    final items = <LoggedItem>[];
    for (final r in rows) {
      final w = r.readTable(we);
      final ex = r.readTable(e);
      final sets =
          await (_db.select(_db.workoutSets)
                ..where((s) => s.workoutExerciseId.equals(w.id))
                ..orderBy([
                  (s) => OrderingTerm.asc(s.position),
                  (s) => OrderingTerm.asc(s.id),
                ]))
              .get();
      ({int? min, int? max}) range = (min: null, max: null);
      if (!sets.any((s) => s.plan.hasTarget)) {
        final reps = [
          for (final s in sets)
            if (!s.setType.isWarmup) ?s.reps,
        ]..sort();
        // More can be logged than planned.
        if (reps.isNotEmpty && reps.last <= kMaxPlannedReps) {
          range = (
            min: reps.first,
            max: reps.last == reps.first ? null : reps.last,
          );
        }
      }
      T? raised<T extends num>(T? target, T? logged) =>
          target == null || logged == null || logged < target ? target : logged;
      items.add((
        planned: [for (final s in sets.take(kMaxPlannedSets)) s.plan],
        item: TemplateItem(
          exercise: ex,
          sets: sets.isEmpty
              ? List.filled(3, const SetPlan())
              : [
                  for (final s in sets.take(kMaxPlannedSets))
                    SetPlan(
                      // Failure is an outcome, unless it was the plan.
                      type:
                          s.setType == SetType.failure &&
                              s.targetType != SetType.failure
                          ? SetType.normal
                          : s.setType,
                      loadKg: raised(s.targetLoadKg, s.loadKg),
                      repsMin:
                          s.targetRepsMin ??
                          (s.setType.isWarmup ? null : range.min),
                      repsMax:
                          s.targetRepsMax ??
                          (s.setType.isWarmup ? null : range.max),
                      seconds: raised(s.targetSeconds, s.durationSeconds),
                      metres: raised(s.targetDistanceM, s.distanceM),
                    ).fitting(ex),
                ],
          restSeconds: w.restSeconds,
          supersetGroup: w.supersetGroup,
        ),
      ));
    }
    return items;
  }
}
