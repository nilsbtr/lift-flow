import 'dart:async';
import 'dart:math' as math;

import 'package:collection/collection.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show KeepAliveLink;

import '../../data/database.dart';
import '../../data/template_repository.dart';
import '../../data/workout_repository.dart';
import '../../domain/equipment.dart';
import '../../domain/loading.dart';
import '../../domain/records.dart';
import '../../domain/set_plan.dart';
import '../../domain/supersets.dart';
import '../../domain/workout_name.dart';
import '../../providers.dart';

@immutable
class DraftExercise {
  const DraftExercise({
    required this.id,
    required this.exercise,
    required this.sets,
    required this.previous,
    this.bests,
    this.restSeconds,
    this.note,
    this.supersetGroup,
    this.stepKg,
    this.barKg,
    this.roundsBefore = 0,
  });

  /// WorkoutExercise id.
  final int id;
  final Exercise exercise;
  final List<WorkoutSet> sets;

  /// Completed sets of the last session of this exercise.
  final List<WorkoutSet> previous;

  /// Bests from before this workout. Null without earlier history.
  final ExerciseBests? bests;

  /// Rest after a set. Null uses the default from settings.
  final int? restSeconds;

  /// Note for this exercise in this workout.
  final String? note;

  /// Neighbours sharing a value form a superset.
  final int? supersetGroup;

  /// Smallest step the load can go up by. Null turns off suggested increases
  /// and warm-up sets.
  final double? stepKg;

  /// What its bar weighs without plates. Null when it takes none.
  final double? barKg;

  /// Rounds of its superset that were done before it replaced another
  /// exercise. Only kept in memory.
  final int roundsBefore;

  DraftExercise copyWith({
    int? id,
    List<WorkoutSet>? sets,
    Exercise? exercise,
    List<WorkoutSet>? previous,
    ExerciseBests? Function()? bests,
    int? Function()? restSeconds,
    String? Function()? note,
    int? Function()? supersetGroup,
    double? Function()? stepKg,
    double? Function()? barKg,
    int? roundsBefore,
  }) => DraftExercise(
    id: id ?? this.id,
    exercise: exercise ?? this.exercise,
    sets: sets ?? this.sets,
    previous: previous ?? this.previous,
    bests: bests != null ? bests() : this.bests,
    restSeconds: restSeconds != null ? restSeconds() : this.restSeconds,
    note: note != null ? note() : this.note,
    supersetGroup: supersetGroup != null ? supersetGroup() : this.supersetGroup,
    stepKg: stepKg != null ? stepKg() : this.stepKg,
    barKg: barKg != null ? barKg() : this.barKg,
    // Out of its superset, it has no rounds to keep up with.
    roundsBefore:
        roundsBefore ??
        (supersetGroup != null && supersetGroup() == null
            ? 0
            : this.roundsBefore),
  );

  TrackingType get type => exercise.trackingType;
  LoadMode get mode => exercise.loadMode;

  /// Whether this exercise has an editable load column.
  bool get hasLoad => takesLoad(exercise);

  bool _fits(double? load) => fitsLoad(exercise, load);

  /// The target all working sets share, or an empty one.
  SetPlan get sharedTarget {
    final working = [
      for (final s in sets)
        if (!s.setType.isWarmup) s.plan,
    ];
    bool alike(SetPlan a, SetPlan b) =>
        a.sameTarget(b) &&
        (a.type == SetType.amrap) == (b.type == SetType.amrap);
    return working.isNotEmpty && working.every((p) => alike(p, working.first))
        ? working.first
        : const SetPlan();
  }

  /// The set of the last session that the set at [index] repeats: warm-ups
  /// line up with warm-ups and working sets with working sets, in order.
  WorkoutSet? previousFor(int index) {
    final warmup = sets[index].setType.isWarmup;
    var n = sets.take(index).where((s) => s.setType.isWarmup == warmup).length;
    for (final p in previous) {
      if (p.setType.isWarmup == warmup && n-- == 0) return p;
    }
    return null;
  }

  /// Whether [logged], a value of the last session, has made up for [target]
  /// so hints go on from there. It has to reach it, and to have been logged
  /// for the same target: a target that was changed since shows again.
  bool _reached(num? logged, num? target, num? loggedFor) {
    bool same(num? a, num b) => a != null && (a - b).abs() < 0.005;
    if (logged == null || target == null) return false;
    return same(logged, target) || (logged > target && same(loggedFor, target));
  }

  /// Whether the set at [index] still shows its target load.
  bool _showsTargetLoad(int index) {
    final target = sets[index].targetLoadKg;
    if (!_fits(target)) return false;
    final prev = previousFor(index);
    return !_fits(prev?.loadKg) ||
        !_reached(prev?.loadKg, target, prev?.targetLoadKg);
  }

  /// The step to go up by: set when every working set of the last session
  /// reached the top of the rep range its set has now. Null when a set has no
  /// range or still shows its target load. Drop, failure and AMRAP sets
  /// may go without a range.
  double? get increaseKg {
    final step = stepKg;
    if (step == null) return null;
    switch (type) {
      case TrackingType.weights:
        final now = [
          for (final (i, s) in sets.indexed)
            if (!s.setType.isWarmup) i,
        ];
        final working = [
          for (final s in previous)
            if (!s.setType.isWarmup) s,
        ];
        if (now.isEmpty || now.any(_showsTargetLoad)) return null;
        var topped = false;
        for (final (n, p) in working.indexed) {
          final s = sets[now[math.min(n, now.length - 1)]];
          final min = s.targetRepsMin;
          final max = s.targetRepsMax;
          if (min == null || max == null || max <= min) {
            if (s.setType == SetType.normal) return null;
            continue;
          }
          if (!_fits(p.loadKg) || (p.reps ?? 0) < max) return null;
          topped = true;
        }
        return topped ? step : null;
      case TrackingType.bodyweight:
      case TrackingType.reps:
      case TrackingType.duration:
      case TrackingType.distance:
        return null;
    }
  }

  /// The nearest set above [index] of the same kind: a working set doesn't
  /// copy a warm-up. -1 if there is none.
  int _above(int index) {
    final warmup = sets[index].setType.isWarmup;
    return sets
        .take(index)
        .toList()
        .lastIndexWhere((s) => s.setType.isWarmup == warmup);
  }

  /// Placeholder values for a set. The load is its target until that is
  /// [_reached], then that of the previous session → set above. Equal loads
  /// follow what was entered above, so a change carries down. The reps are
  /// those of the previous session if they suit the target or fell short of it
  /// at that load → set above → bottom of the target. With [increaseKg],
  /// working sets get the last load plus that step and the bottom of the rep
  /// range instead, flagged as `increase`.
  ({double? load, int? reps, bool increase}) hintFor(int index) {
    final plan = sets[index].plan;
    final prev = previousFor(index);
    final up = _above(index);
    final above = up < 0 ? null : sets[up];
    final aboveHint = up < 0 ? null : hintFor(up);
    final sameReps =
        above != null && (plan.repsMin == null || plan.sameReps(above.plan));
    double? load;
    int? reps;
    var increase = false;
    if (_showsTargetLoad(index)) {
      // An equal target follows what was entered above.
      final typed = above?.targetLoadKg == plan.loadKg ? above?.loadKg : null;
      load = _fits(typed) ? typed : plan.loadKg;
      reps = (sameReps ? above.reps : null) ?? plan.repsMin ?? prev?.reps;
    } else if (prev != null) {
      // So does a load that was the same as the one above last time.
      final typed = up >= 0 && previousFor(up)?.loadKg == prev.loadKg
          ? above!.loadKg ?? aboveHint!.load
          : null;
      final step = sets[index].setType.isWarmup ? null : increaseKg;
      if (_fits(typed)) {
        load = typed;
      } else if (_fits(prev.loadKg)) {
        load = prev.loadKg! + (step ?? 0);
      }
      final last = prev.reps;
      // Fewer than the target asks for were all there was at that load, so more
      // would be a set nobody has done.
      final short =
          last != null && last < (plan.repsMin ?? 0) && load == prev.loadKg;
      if (last != null &&
          (short || plan.covers(last) || plan.sameReps(prev.plan))) {
        reps = last;
      }
      if (step != null && load != null && load > prev.loadKg!) {
        reps = plan.repsMin ?? reps;
        increase = true;
      }
    }
    if (above != null && aboveHint != null) {
      if (hasLoad && load == null) {
        final l = above.loadKg ?? aboveHint.load;
        if (_fits(l)) {
          load = l;
          increase = above.loadKg == null && aboveHint.increase;
        }
      }
      if (sameReps) reps ??= above.reps ?? aboveHint.reps;
    }
    reps = type.hasReps ? reps ?? plan.repsMin : null;
    return hasLoad
        ? (load: load, reps: reps, increase: increase)
        : (load: null, reps: reps, increase: false);
  }

  /// Placeholder time or distance for a set: its target until that is
  /// [_reached] → previous session → set above. Only what the type needs has
  /// one. The time of a distance set is optional, so it never takes a hint.
  ({int? seconds, double? metres}) timedHintFor(int index) {
    if (type.hasReps) return (seconds: null, metres: null);
    final distance = type == TrackingType.distance;
    num? logged(WorkoutSet s) => distance ? s.distanceM : s.durationSeconds;
    num? target(WorkoutSet s) => distance ? s.targetDistanceM : s.targetSeconds;
    final set = sets[index];
    final prev = previousFor(index);
    final up = _above(index);
    final above = up < 0 ? null : sets[up];
    num? value;
    if (target(set) case final t?
        when prev == null || !_reached(logged(prev), t, target(prev))) {
      value = above != null && target(above) == t ? logged(above) ?? t : t;
    } else {
      value = prev == null ? null : logged(prev);
    }
    if (above != null && value == null) {
      final hint = timedHintFor(up);
      value = logged(above) ?? (distance ? hint.metres : hint.seconds);
    }
    return distance
        ? (seconds: null, metres: value?.toDouble())
        : (seconds: value?.toInt(), metres: null);
  }

  /// Whether [s] has the numbers its ✓ stands for.
  bool isFilled(WorkoutSet s) => switch (type) {
    TrackingType.weights => s.loadKg != null && (s.reps ?? 0) > 0,
    TrackingType.bodyweight || TrackingType.reps => (s.reps ?? 0) > 0,
    TrackingType.duration => (s.durationSeconds ?? 0) > 0,
    TrackingType.distance => (s.distanceM ?? 0) > 0,
  };

  /// The load of the set at [index], entered or hinted.
  double? loadAt(int index) => sets[index].loadKg ?? hintFor(index).load;

  /// Index of the set that is up next. Null once all are done.
  int? get nextOpen {
    final i = sets.indexWhere((s) => !s.isCompleted);
    return i < 0 ? null : i;
  }

  /// Index of the first working set.
  int? get firstWorking {
    final i = sets.indexWhere((s) => !s.setType.isWarmup);
    return i < 0 ? null : i;
  }

  /// Warm-up sets to put before the first working set, ramping up to its
  /// weight (entered or hinted), starting with the empty bar if it has one.
  /// Empty when the exercise has warm-ups, has started its working sets, or
  /// has no known working weight.
  List<({double loadKg, int reps})> warmups() {
    final at = firstWorking;
    final step = stepKg;
    if (at == null ||
        step == null ||
        sets[at].isCompleted ||
        sets.any((s) => s.setType.isWarmup)) {
      return const [];
    }
    switch (type) {
      case TrackingType.weights:
        final work = sets[at].loadKg ?? hintFor(at).load;
        if (work == null) return const [];
        // Ramped by the weight of the loaded bar, whatever part is entered.
        final entry = exercise.plateEntry;
        final bar = barKg ?? 0;
        return [
          for (final w in warmupSets(
            entry.toTotal(work, bar),
            step: step * entry.sides,
            barKg: barKg,
          ))
            (loadKg: entry.fromTotal(w.loadKg, bar), reps: w.reps),
        ];
      case TrackingType.bodyweight:
      case TrackingType.reps:
      case TrackingType.duration:
      case TrackingType.distance:
        return const [];
    }
  }

  Iterable<WorkoutSet> get _working => sets.where((s) => !s.setType.isWarmup);

  /// The round of its superset that the set at [index] is for, from 0: its
  /// place among the working sets. Null for a warm-up.
  int? roundOf(int index) => sets[index].setType.isWarmup
      ? null
      : roundsBefore +
            sets.take(index).where((s) => !s.setType.isWarmup).length;

  /// The working set of [round], if there is one.
  WorkoutSet? setOfRound(int round) => round < roundsBefore
      ? null
      : _working.elementAtOrNull(round - roundsBefore);

  /// The number of rounds up to its last working set.
  int get rounds => roundsBefore + _working.length;

  /// Records by set id: completed working sets that beat [bests] and the sets
  /// above them. [bodyweightKg] is the body weight of this workout.
  Map<int, Set<PrKind>> records(double? bodyweightKg) {
    final before = bests;
    if (before == null) return const {};
    final kinds = liveRecords(before, [
      for (final s in sets)
        s.isCompleted && !s.setType.isWarmup
            ? SetFact(
                workoutId: 0,
                startedAt: DateTime(0),
                exerciseId: exercise.id,
                type: type,
                mode: mode,
                loadKg: s.loadKg,
                reps: s.reps,
                bodyweightKg: bodyweightKg,
                durationSeconds: s.durationSeconds,
                distanceM: s.distanceM,
                perSide: exercise.perSide,
                doubleLoad: exercise.doubleLoad,
              )
            : null,
    ]);
    return {
      for (final (i, k) in kinds.indexed)
        if (k.isNotEmpty) sets[i].id: k,
    };
  }

  /// What ✓ stores for the set at [index]: `set` is the set with its empty
  /// fields filled from their hints, not yet marked done. Any result but
  /// [CompleteResult.ok] names the first field with nothing to fill in, and
  /// `set` is unchanged. This is the one rule for [WorkoutEditor.toggleDone] and
  /// [WorkoutEditor.markAllDone].
  ///
  /// Reps exercises need reps, and weights a weight too. A time exercise
  /// needs a time and a distance exercise a distance. An extra load that is
  /// left empty counts as none.
  ({CompleteResult result, WorkoutSet set}) completion(int index) {
    final s = sets[index];
    final hint = hintFor(index);
    final timed = timedHintFor(index);
    final reps = s.reps ?? hint.reps;
    final seconds = s.durationSeconds ?? timed.seconds;
    final metres = s.distanceM ?? timed.metres;
    // A load from before the exercise stopped having one stays.
    double? load = s.loadKg ?? (hasLoad ? hint.load : null);
    final missing = switch (type) {
      TrackingType.weights when load == null => CompleteResult.needsWeight,
      TrackingType.weights ||
      TrackingType.bodyweight ||
      TrackingType.reps => (reps ?? 0) > 0 ? null : CompleteResult.needsReps,
      TrackingType.duration =>
        (seconds ?? 0) > 0 ? null : CompleteResult.needsTime,
      TrackingType.distance =>
        (metres ?? 0) > 0 ? null : CompleteResult.needsDistance,
    };
    if (missing != null) return (result: missing, set: s);
    if (type != TrackingType.weights && mode != LoadMode.none) load ??= 0;
    return (
      result: CompleteResult.ok,
      set: s.copyWith(
        loadKg: Value(load),
        reps: Value(reps),
        durationSeconds: Value(seconds),
        distanceM: Value(metres),
      ),
    );
  }
}

enum SetField { load, reps, time, distance }

/// Where typing continues once the set at [index] is completed: the next open
/// set, in its load field if that has neither a value nor a hint and in reps
/// otherwise. Null after the last set.
({int setId, SetField field})? nextField(DraftExercise ex, int index) {
  if (index >= ex.sets.length || !ex.sets[index].isCompleted) return null;
  for (final s in ex.sets.skip(index + 1)) {
    if (s.isCompleted) continue;
    return (setId: s.id, field: _openField(ex, s));
  }
  return null;
}

SetField _openField(DraftExercise ex, WorkoutSet s) =>
    ex.hasLoad && ex.loadAt(ex.sets.indexOf(s)) == null
    ? SetField.load
    : switch (ex.type) {
        TrackingType.duration => SetField.time,
        TrackingType.distance => SetField.distance,
        _ => SetField.reps,
      };

/// [nextField] across a superset: completing a working set moves on to the
/// same round of the other exercises, the ones below first, and then to the
/// next round from the top. Outside a superset, and for warm-ups, this is
/// [nextField].
({int setId, SetField field})? nextFocus(
  WorkoutDraft draft,
  int exerciseId,
  int index,
) {
  final ex = draft.byId(exerciseId);
  if (ex == null || index >= ex.sets.length) return null;
  final members = draft.supersetOf(exerciseId);
  final round = ex.roundOf(index);
  if (members.length < 2 || round == null) return nextField(ex, index);
  if (!ex.sets[index].isCompleted) return null;
  final at = members.indexOf(ex);
  final rounds = members.fold(0, (n, m) => math.max(n, m.rounds));
  for (var r = round; r < rounds; r++) {
    final order = r == round
        ? [...members.skip(at + 1), ...members.take(at)]
        : members;
    for (final m in order) {
      final s = m.setOfRound(r);
      if (s != null && !s.isCompleted) {
        return (setId: s.id, field: _openField(m, s));
      }
    }
  }
  return null;
}

/// Whether the round of the set at [index] still has an open set in another
/// exercise of its superset. Rest starts once this is false.
bool roundOpen(WorkoutDraft draft, int exerciseId, int index) {
  final ex = draft.byId(exerciseId);
  final round = ex == null || index >= ex.sets.length
      ? null
      : ex.roundOf(index);
  if (round == null) return false;
  return draft
      .supersetOf(exerciseId)
      .any(
        (m) => m.id != exerciseId && m.setOfRound(round)?.isCompleted == false,
      );
}

@immutable
class WorkoutDraft {
  const WorkoutDraft({
    required this.workout,
    required this.exercises,
    this.bodyweightKg,
  });

  final Workout workout;
  final List<DraftExercise> exercises;

  /// Body weight used for past-workout edits.
  final double? bodyweightKg;

  bool get isLive => workout.endedAt == null;

  int get completedSets => exercises.fold(
    0,
    (n, e) => n + e.sets.where((s) => s.isCompleted).length,
  );

  int get totalSets => exercises.fold(0, (n, e) => n + e.sets.length);

  int get uncheckedSets => totalSets - completedSets;

  /// Whether the set at [index] of [e] has numbers of its own but no ✓. It was
  /// done, so finishing keeps it. Warm-ups come filled in, and a set that lost
  /// its ✓ or a number (an open one with a `completedAt`) is meant to stay
  /// without until a number is typed again.
  bool isEntered(DraftExercise e, int index) {
    final s = e.sets[index];
    final own = switch (e.type) {
      TrackingType.duration => s.durationSeconds,
      TrackingType.distance => s.distanceM,
      _ => s.reps,
    };
    return !s.isCompleted &&
        !s.setType.isWarmup &&
        s.completedAt == null &&
        own != null &&
        e.completion(index).result == CompleteResult.ok;
  }

  int get enteredSets => exercises.fold(
    0,
    (n, e) =>
        n +
        [for (var i = 0; i < e.sets.length; i++) i]
            .where((i) => isEntered(e, i))
            .length,
  );

  /// Sets that finishing keeps.
  int get loggedSets => completedSets + enteredSets;

  /// Sets that finishing drops.
  int get openSets => uncheckedSets - enteredSets;

  /// Unchecked sets that mark all done can complete.
  int get markableSets {
    var n = 0;
    for (final e in exercises) {
      for (var i = 0; i < e.sets.length; i++) {
        if (!e.sets[i].isCompleted &&
            e.completion(i).result == CompleteResult.ok) {
          n++;
        }
      }
    }
    return n;
  }

  /// The exercise with the most recently completed set, and when that was.
  ({DraftExercise exercise, DateTime at})? get _lastCompleted {
    ({DraftExercise exercise, DateTime at})? last;
    for (final e in exercises) {
      for (final s in e.sets) {
        if (s.completedAt case final at?
            when s.isCompleted && (last == null || at.isAfter(last.at))) {
          last = (exercise: e, at: at);
        }
      }
    }
    return last;
  }

  /// When the last set was completed. Null if none has a time.
  DateTime? get lastSetAt => _lastCompleted?.at;

  /// Rest to start by hand: that of the exercise completed last, else
  /// [fallback].
  int restAfterLast(int fallback) =>
      _lastCompleted?.exercise.restSeconds ?? fallback;

  /// A name from the muscles trained, while the workout still has the default.
  String? get suggestedName {
    if (workout.name != kDefaultWorkoutName) return null;
    final sets = <MuscleGroup, int>{};
    for (final e in exercises) {
      final n = e.sets
          .where((s) => s.isCompleted && !s.setType.isWarmup)
          .length;
      sets.update(e.exercise.muscleGroup, (v) => v + n, ifAbsent: () => n);
    }
    return suggestWorkoutName(sets);
  }

  DraftExercise? byId(int id) {
    for (final e in exercises) {
      if (e.id == id) return e;
    }
    return null;
  }

  /// The exercises linked with [id] in order, itself included. Just itself
  /// when it is not in a superset.
  List<DraftExercise> supersetOf(int id) {
    final i = exercises.indexWhere((e) => e.id == id);
    if (i < 0) return const [];
    final run = supersetRun([for (final e in exercises) e.supersetGroup], i);
    return run == null ? [exercises[i]] : exercises.sublist(run.start, run.end);
  }

  WorkoutDraft copyWith({
    Workout? workout,
    List<DraftExercise>? exercises,
    double? Function()? bodyweightKg,
  }) => WorkoutDraft(
    workout: workout ?? this.workout,
    exercises: exercises ?? this.exercises,
    bodyweightKg: bodyweightKg != null ? bodyweightKg() : this.bodyweightKg,
  );
}

enum CompleteResult { ok, needsReps, needsWeight, needsTime, needsDistance }

/// The time set being timed in the app, if any. It is kept in memory only
/// and has nothing to do with the rest timer.
class SetStopwatch extends Notifier<({int setId, DateTime startedAt})?> {
  @override
  ({int setId, DateTime startedAt})? build() => null;

  /// Starts timing [setId] from [at] (now), dropping a time still running.
  void start(int setId, {DateTime? at}) =>
      state = (setId: setId, startedAt: at ?? DateTime.now());

  /// Stops timing [setId] and returns its whole seconds, at least 1. Null if
  /// it wasn't being timed.
  int? stop(int setId) {
    final s = state;
    if (s == null || s.setId != setId) return null;
    state = null;
    return math.max(1, DateTime.now().difference(s.startedAt).inSeconds);
  }

  /// Drops the running time if it is of one of [setIds].
  void cancel(Iterable<int> setIds) {
    if (setIds.contains(state?.setId)) state = null;
  }
}

final setStopwatchProvider =
    NotifierProvider<SetStopwatch, ({int setId, DateTime startedAt})?>(
      SetStopwatch.new,
    );

class WorkoutEditor extends AsyncNotifier<WorkoutDraft> {
  WorkoutEditor(this.workoutId);
  final int workoutId;

  late WorkoutRepository _repo;
  KeepAliveLink? _keepAlive;
  AppLifecycleListener? _lifecycle;
  Timer? _debounce;
  final Map<int, WorkoutSet> _dirty = {};

  /// Done sets that lost a number while typing, by id.
  final _erased = <int>{};

  /// The set or exercise removed last, which [undoDelete] can still bring back.
  ({
    int? setId,
    int? exerciseId,
    void Function() undo,
    Future<void> Function() write,
    Completer<void> settled,
  })?
  _pending;

  static const _debounceDelay = Duration(milliseconds: 400);

  @override
  Future<WorkoutDraft> build() async {
    _repo = ref.read(workoutRepoProvider);
    _lifecycle = AppLifecycleListener(onPause: _settle, onHide: _settle);
    ref.onDispose(() {
      _lifecycle?.dispose();
      _debounce?.cancel();
      unawaited(commitDelete());
      unawaited(_writeDirty());
    });

    final draft = await _load();
    if (draft.isLive) _keepAlive = ref.keepAlive();
    ref.listen(
      settingsProvider.select(
        (s) => (s.weightUnit, s.plates, s.barWeightKg, s.szBarWeightKg),
      ),
      (_, _) => _refreshLoading(),
    );
    ref.listen(customEquipmentProvider, (_, _) => _refreshLoading());
    return draft;
  }

  Future<WorkoutDraft> _load() async {
    final loaded = await _repo.load(workoutId);
    if (loaded == null) throw StateError('Workout $workoutId not found');
    final w = loaded.workout;
    final bests = bestsBefore(
      await _repo.setFacts(loaded.exercises.map((e) => e.exercise.id)),
      w.id,
      w.startedAt,
    );
    final exercises = await Future.wait([
      for (final e in loaded.exercises) _toDraft(e, w, bests[e.exercise.id]),
    ]);
    return WorkoutDraft(
      workout: w,
      exercises: exercises,
      bodyweightKg: w.bodyweightKg,
    );
  }

  Future<DraftExercise> _toDraft(
    LoadedExercise e,
    Workout w,
    ExerciseBests? bests,
  ) async {
    final previous = await _repo.previousSets(
      e.exercise.id,
      excludeWorkoutId: w.id,
      before: w.startedAt,
    );
    final loading = _loadingOf(e.exercise);
    return DraftExercise(
      id: e.row.id,
      exercise: e.exercise,
      sets: e.sets,
      previous: previous,
      bests: bests,
      restSeconds: e.row.restSeconds,
      note: e.row.note,
      supersetGroup: e.row.supersetGroup,
      stepKg: loading.stepKg,
      barKg: loading.barKg,
    );
  }

  ({double? barKg, double stepKg}) _loadingOf(Exercise e) => loadingOf(
    e,
    ref.read(settingsProvider),
    ref.read(customEquipmentProvider),
  );

  /// [ex] with the bar and step of its exercise.
  DraftExercise _withLoading(DraftExercise ex) {
    final l = _loadingOf(ex.exercise);
    return ex.copyWith(barKg: () => l.barKg, stepKg: () => l.stepKg);
  }

  void _refreshLoading() {
    final d = state.value;
    if (d == null) return;
    state = AsyncData(
      d.copyWith(exercises: [for (final e in d.exercises) _withLoading(e)]),
    );
  }

  WorkoutDraft get _draft => state.requireValue;

  void _replaceExercise(DraftExercise ex) {
    final d = _draft;
    state = AsyncData(
      d.copyWith(
        exercises: [for (final e in d.exercises) e.id == ex.id ? ex : e],
      ),
    );
  }

  void _replaceSet(int exerciseId, WorkoutSet set) {
    final ex = _draft.byId(exerciseId);
    if (ex == null) return;
    _replaceExercise(
      ex.copyWith(sets: [for (final s in ex.sets) s.id == set.id ? set : s]),
    );
  }

  WorkoutSet? _set(int exerciseId, int setId) {
    final ex = _draft.byId(exerciseId);
    if (ex == null) return null;
    for (final s in ex.sets) {
      if (s.id == setId) return s;
    }
    return null;
  }

  // ------------------------------------------------------------ set edits

  void setLoad(int exerciseId, int setId, double? kg) {
    final s = _set(exerciseId, setId);
    if (s == null || s.loadKg == kg) return;
    _type(exerciseId, s.copyWith(loadKg: Value(kg)), kg);
  }

  void setReps(int exerciseId, int setId, int? reps) {
    final s = _set(exerciseId, setId);
    if (s == null || s.reps == reps) return;
    _type(exerciseId, s.copyWith(reps: Value(reps)), reps);
  }

  void setDuration(int exerciseId, int setId, int? seconds) {
    final s = _set(exerciseId, setId);
    if (s == null || s.durationSeconds == seconds) return;
    _type(exerciseId, s.copyWith(durationSeconds: Value(seconds)), seconds);
  }

  void setDistance(int exerciseId, int setId, double? metres) {
    final s = _set(exerciseId, setId);
    if (s == null || s.distanceM == metres) return;
    _type(exerciseId, s.copyWith(distanceM: Value(metres)), metres);
  }

  /// With a new number, a set that lost its ✓ counts as typed again. Erasing
  /// one takes that back, whatever was left on the way (60, 6, nothing). A done
  /// set may be empty while its new number is typed ([reopenErased]).
  void _type(int exerciseId, WorkoutSet s, num? number) {
    if (s.isCompleted && !_draft.byId(exerciseId)!.isFilled(s)) {
      _erased.add(s.id);
    } else {
      _erased.remove(s.id);
    }
    _edit(
      exerciseId,
      s.isCompleted
          ? s
          : number == null
          ? _reopened(s)
          : s.copyWith(completedAt: const Value(null)),
    );
  }

  /// Takes the ✓ off done sets whose number was erased and not typed again. For
  /// when typing ends.
  void reopenErased() {
    if (_erased.isEmpty) return;
    for (final e in _draft.exercises) {
      for (final s in e.sets) {
        if (!_erased.contains(s.id) || !s.isCompleted || e.isFilled(s)) {
          continue;
        }
        final u = _reopened(s);
        _replaceSet(e.id, u);
        _dirty[u.id] = u;
      }
    }
    _erased.clear();
  }

  void _edit(int exerciseId, WorkoutSet updated) {
    _replaceSet(exerciseId, updated);
    _dirty[updated.id] = updated;
    _debounce?.cancel();
    _debounce = Timer(_debounceDelay, flush);
  }

  /// [rpe] is RPE 1–10 in 0.5 steps, also when it is entered as RIR.
  void setRpe(int exerciseId, int setId, double? rpe) {
    final s = _set(exerciseId, setId);
    if (s == null || s.rpe == rpe) return;
    _edit(exerciseId, s.copyWith(rpe: Value(rpe)));
  }

  void setType(int exerciseId, int setId, SetType type) {
    final s = _set(exerciseId, setId);
    if (s == null || s.setType == type) return;
    _edit(exerciseId, s.copyWith(setType: type));
    flush();
  }

  void setNote(int exerciseId, int setId, String? note) {
    final s = _set(exerciseId, setId);
    final n = note?.trim();
    if (s == null) return;
    _edit(
      exerciseId,
      s.copyWith(note: Value(n == null || n.isEmpty ? null : n)),
    );
    flush();
  }

  /// [s] open and not counted as typed. The time says so, also after a restart
  /// ([WorkoutDraft.isEntered]).
  static WorkoutSet _reopened(WorkoutSet s) => s.copyWith(
    isCompleted: false,
    completedAt: Value(s.completedAt ?? DateTime.now()),
  );

  /// Toggles completion. When completing, empty fields take their hints as
  /// [DraftExercise.completion] says.
  CompleteResult toggleDone(int exerciseId, int setId) {
    final ex = _draft.byId(exerciseId);
    final s = _set(exerciseId, setId);
    if (ex == null || s == null) return CompleteResult.ok;

    if (s.isCompleted) {
      final u = _reopened(s);
      _replaceSet(exerciseId, u);
      _dirty[u.id] = u;
      flush();
      return CompleteResult.ok;
    }

    final index = ex.sets.indexOf(s);
    final c = ex.completion(index);
    if (c.result != CompleteResult.ok) return c.result;
    final u = c.set.copyWith(
      isCompleted: true,
      completedAt: Value(DateTime.now()),
    );
    _replaceSet(exerciseId, u);
    _dirty[u.id] = u;
    flush();

    // In a superset, rest waits for the last exercise of the round.
    final settings = ref.read(settingsProvider);
    if (_draft.isLive &&
        settings.autoStartRest &&
        !roundOpen(_draft, exerciseId, index)) {
      ref
          .read(restTimerProvider.notifier)
          .start(ex.restSeconds ?? settings.defaultRestSeconds);
    }
    return CompleteResult.ok;
  }

  /// Adds a working set with the rep, time or distance target of the last one.
  Future<void> addSet(int exerciseId) async {
    final ex = _draft.byId(exerciseId);
    if (ex == null) return;
    final like =
        ex.sets.lastWhereOrNull((s) => s.setType == SetType.normal) ??
        ex.sets.lastWhereOrNull((s) => !s.setType.isWarmup);
    final created = await _repo.addSet(
      exerciseId,
      position: ex.sets.length,
      plan: like?.plan.copyWith(loadKg: () => null) ?? const SetPlan(),
    );
    if (!ref.mounted) return;
    final latest = _draft.byId(exerciseId);
    if (latest == null) return;
    _replaceExercise(latest.copyWith(sets: [...latest.sets, created]));
  }

  /// Puts the warm-up ramp of [DraftExercise.warmups] before the first working
  /// set, filled in but not completed.
  Future<void> addWarmups(int exerciseId) async {
    final ex = _draft.byId(exerciseId);
    final at = ex?.firstWorking;
    if (ex == null || at == null) return;
    final plan = ex.warmups();
    final created = [
      for (final (i, p) in plan.indexed)
        await _repo.addSet(
          exerciseId,
          position: at + i,
          loadKg: p.loadKg,
          reps: p.reps,
          setType: SetType.warmup,
        ),
    ];
    if (created.isEmpty || !ref.mounted) return;
    final latest = _draft.byId(exerciseId);
    if (latest == null) return;
    final sets = [...latest.sets]
      ..insertAll(latest.firstWorking ?? latest.sets.length, created);
    _replaceExercise(latest.copyWith(sets: _renumber(sets)));
    flush();
  }

  /// Hides a set right away but keeps it for [undoDelete] until
  /// [commitDelete] writes the delete. Only one delete is pending at a time.
  /// The future completes once it is committed or undone.
  Future<void> removeSet(int exerciseId, int setId) {
    final ex = _draft.byId(exerciseId);
    final index = ex?.sets.indexWhere((s) => s.id == setId) ?? -1;
    if (ex == null || index < 0) return Future.value();
    unawaited(commitDelete());
    ref.read(setStopwatchProvider.notifier).cancel([setId]);
    final set = ex.sets[index];
    final settled = Completer<void>();
    _pending = (
      setId: setId,
      exerciseId: null,
      undo: () {
        final ex = _draft.byId(exerciseId);
        if (ex == null) return;
        final sets = [...ex.sets]..insert(index.clamp(0, ex.sets.length), set);
        _replaceExercise(ex.copyWith(sets: _renumber(sets)));
      },
      write: () {
        _dirty.remove(setId);
        return _repo.deleteSet(setId);
      },
      settled: settled,
    );
    _replaceExercise(
      ex.copyWith(sets: _renumber([...ex.sets]..removeAt(index))),
    );
    flush();
    return settled.future;
  }

  /// Puts what is pending back where it was. Returns false if nothing is.
  bool undoDelete() {
    final p = _pending;
    if (p == null) return false;
    _pending = null;
    p.settled.complete();
    p.undo();
    flush();
    return true;
  }

  /// Writes the pending delete. With [setId] or [exerciseId], only if it is of
  /// that one.
  Future<void> commitDelete({int? setId, int? exerciseId}) async {
    final p = _pending;
    if (p == null ||
        (setId ?? p.setId) != p.setId ||
        (exerciseId ?? p.exerciseId) != p.exerciseId) {
      return;
    }
    _pending = null;
    await p.write();
    p.settled.complete();
  }

  /// Makes positions match the list order and marks moved sets for writing.
  List<WorkoutSet> _renumber(List<WorkoutSet> sets) => [
    for (final (i, s) in sets.indexed)
      s.position == i ? s : _dirty[s.id] = s.copyWith(position: i),
  ];

  // ------------------------------------------------------------ exercises

  Future<void> addExercises(List<Exercise> list) async {
    for (final e in list) {
      final w = _draft.workout;
      final previous = await _repo.previousSets(
        e.id,
        excludeWorkoutId: w.id,
        before: w.startedAt,
      );
      final bests = bestsBefore(
        await _repo.setFacts([e.id]),
        w.id,
        w.startedAt,
      );
      final working = previous.where((s) => !s.setType.isWarmup).length;
      final count = working == 0 ? 3 : math.min(working, 10);
      final (row, sets) = await _repo.addExercise(
        w.id,
        e.id,
        position: _draft.exercises.length,
        sets: count,
      );
      if (!ref.mounted) return;
      state = AsyncData(
        _draft.copyWith(
          exercises: [
            ..._draft.exercises,
            _withLoading(
              DraftExercise(
                id: row.id,
                exercise: e,
                sets: sets,
                previous: previous,
                bests: bests[e.id],
              ),
            ),
          ],
        ),
      );
    }
  }

  /// Makes this workout one from [template]. For one without exercises.
  Future<void> useTemplate(TemplateDetail template) async {
    await commitDelete();
    await _repo.fill(workoutId, template);
    if (!ref.mounted) return;
    final filled = await _load();
    if (ref.mounted) state = AsyncData(filled);
  }

  /// Swaps the exercise of a card and keeps its place, superset, note, rest
  /// and sets. Hints, previous sets and bests come from [e]. What is left in
  /// open sets was meant for the old exercise, so it is cleared. Sets that were
  /// lifted (completed, or [WorkoutDraft.isEntered]) keep their loads when both
  /// exercises track and enter load the same way. Otherwise they lose them
  /// along with what [e] doesn't record (reps, time or distance), and one that
  /// now lacks what [e] needs is open again until someone fills it in.
  ///
  /// With [openOnly], lifted sets stay with the old exercise, and the open ones
  /// move to a new card below it. That one takes its place in a superset, and
  /// the old one goes above it.
  ///
  /// Returns whether loads of lifted sets were cleared, and what undoes it.
  /// Null if there was nothing to do.
  Future<({bool cleared, Future<void> Function() undo})?> replaceExercise(
    int exerciseId,
    Exercise e, {
    bool openOnly = false,
  }) async {
    await commitDelete();
    final w = _draft.workout;
    if (_draft.byId(exerciseId)?.exercise.id == e.id) return null;
    final previous = await _repo.previousSets(
      e.id,
      excludeWorkoutId: w.id,
      before: w.startedAt,
    );
    final bests = bestsBefore(await _repo.setFacts([e.id]), w.id, w.startedAt);
    if (!ref.mounted) return null;
    final old = _draft.byId(exerciseId);
    if (old == null) return null;
    _stopTiming(old, e);
    final same =
        old.type == e.trackingType &&
        old.mode == e.loadMode &&
        old.exercise.plateEntry == e.plateEntry &&
        old.exercise.perDumbbell == e.perDumbbell;
    // A typed set takes its suggested numbers along: they depend on its place
    // and on the exercise.
    final lifted = {
      for (final (i, s) in old.sets.indexed)
        if (s.isCompleted)
          s.id: s
        else if (_draft.isEntered(old, i))
          s.id: old.completion(i).set,
    };
    var changed = false;
    WorkoutSet cleared(WorkoutSet s) {
      final type = e.trackingType;
      final reps = type.hasReps ? s.reps : null;
      final seconds = type.hasReps ? null : s.durationSeconds;
      final metres = type == TrackingType.distance ? s.distanceM : null;
      final enough = switch (type) {
        TrackingType.weights => false,
        TrackingType.bodyweight || TrackingType.reps => (reps ?? 0) > 0,
        TrackingType.duration => (seconds ?? 0) > 0,
        TrackingType.distance => (metres ?? 0) > 0,
      };
      final load = enough && e.loadMode != LoadMode.none ? 0.0 : null;
      changed = changed || s.loadKg != load;
      final u = s.copyWith(
        loadKg: Value(load),
        reps: Value(reps),
        durationSeconds: Value(seconds),
        distanceM: Value(metres),
      );
      return enough ? u : _reopened(u);
    }

    WorkoutSet emptied(WorkoutSet s) => s.copyWith(
      loadKg: const Value(null),
      reps: const Value(null),
      durationSeconds: const Value(null),
      distanceM: const Value(null),
      completedAt: const Value(null),
    );

    // The target weight was meant for the old exercise.
    WorkoutSet swapped(WorkoutSet s) {
      final plan = s.plan.copyWith(loadKg: () => null).fitting(e);
      final done = lifted[s.id];
      final kept = done == null
          ? emptied(s)
          : same
          ? done
          : cleared(done);
      final u = kept.copyWith(
        setType: setTypeFits(e, s.setType) ? s.setType : SetType.normal,
        targetType: Value(s.targetType == null ? null : plan.type),
        targetLoadKg: const Value(null),
        targetRepsMin: Value(plan.repsMin),
        targetRepsMax: Value(plan.repsMax),
        targetSeconds: Value(plan.seconds),
        targetDistanceM: Value(plan.metres),
      );
      return u == s ? s : _dirty[s.id] = u;
    }

    DraftExercise replaced(int id, List<WorkoutSet> sets) => _withLoading(
      old.copyWith(
        id: id,
        exercise: e,
        sets: _renumber([for (final s in sets) swapped(s)]),
        previous: previous,
        bests: () => bests[e.id],
      ),
    );

    final done = [...lifted.values];
    int? split;
    if (openOnly && done.isNotEmpty) {
      for (final s in done) {
        _dirty[s.id] = s;
      }
      final open = [
        for (final s in old.sets)
          if (!lifted.containsKey(s.id)) s,
      ];
      final row = await _repo.splitExercise(exerciseId, e.id, [
        for (final s in open) s.id,
      ]);
      if (!ref.mounted) return null;
      // The note stays with what was lifted.
      final added = replaced(row.id, open).copyWith(
        note: () => null,
        roundsBefore: old.supersetGroup == null
            ? 0
            : old.roundsBefore + done.where((s) => !s.setType.isWarmup).length,
      );
      split = row.id;
      final list = [..._draft.exercises];
      final at = list.indexWhere((x) => x.id == exerciseId);
      final run = supersetRun([for (final x in list) x.supersetGroup], at);
      final kept = list[at].copyWith(
        sets: _renumber(done),
        supersetGroup: () => null,
      );
      list[at] = added;
      await _arrange(list..insert(run?.start ?? at, kept));
    } else {
      await _repo.updateExercise(
        exerciseId,
        WorkoutExercisesCompanion(exerciseId: Value(e.id)),
      );
      if (!ref.mounted) return null;
      _replaceExercise(replaced(exerciseId, old.sets));
    }
    flush();
    return (cleared: changed, undo: () => _undoReplace(old, split));
  }

  /// Brings back [old] after [replaceExercise], which may have moved its open
  /// sets to the card [split].
  Future<void> _undoReplace(DraftExercise old, int? split) async {
    if (!ref.mounted) return;
    await commitDelete();
    final now = [
      ...?_draft.byId(old.id)?.sets,
      if (split != null) ...?_draft.byId(split)?.sets,
    ];
    if (_draft.byId(old.id) == null) return;
    if (split == null) {
      await _repo.updateExercise(
        old.id,
        WorkoutExercisesCompanion(exerciseId: Value(old.exercise.id)),
      );
    } else {
      if (_draft.byId(split) == null) return;
      await _repo.joinExercise(split, old.id);
      if (!ref.mounted) return;
      await _arrange([
        for (final x in _draft.exercises)
          if (x.id == split) old else if (x.id != old.id) x,
      ]);
    }
    if (!ref.mounted) return;
    for (final s in old.sets) {
      _dirty[s.id] = s;
    }
    final known = {for (final s in old.sets) s.id};
    _replaceExercise(
      _withLoading(
        old.copyWith(
          sets: _renumber([
            ...old.sets,
            for (final s in now)
              if (!known.contains(s.id)) s,
          ]),
        ),
      ),
    );
    flush();
  }

  /// Hides an exercise with its sets the way [removeSet] hides a set.
  Future<void> removeExercise(int exerciseId) {
    final index = _draft.exercises.indexWhere((e) => e.id == exerciseId);
    if (index < 0) return Future.value();
    unawaited(commitDelete());
    final ex = _draft.exercises[index];
    final ids = [for (final s in ex.sets) s.id];
    ref.read(setStopwatchProvider.notifier).cancel(ids);
    flush();
    final settled = Completer<void>();
    _pending = (
      setId: null,
      exerciseId: exerciseId,
      undo: () {
        final list = [..._draft.exercises];
        unawaited(_arrange(list..insert(index.clamp(0, list.length), ex)));
      },
      write: () async {
        ids.forEach(_dirty.remove);
        await _repo.removeExercise(exerciseId);
        // Its superset partner may be on its own now.
        if (ref.mounted) await _arrange(_draft.exercises);
      },
      settled: settled,
    );
    state = AsyncData(
      _draft.copyWith(exercises: [..._draft.exercises]..removeAt(index)),
    );
    return settled.future;
  }

  /// Supersets stay together, see [moveGrouped].
  Future<void> reorder(int oldIndex, int newIndex) => _arrange(
    moveGrouped(_draft.exercises, oldIndex, newIndex, (e) => e.supersetGroup),
  );

  /// Links an exercise with the one below it into a superset, or adds it to
  /// the superset that one is in.
  Future<void> linkWithNext(int exerciseId) {
    final list = _draft.exercises;
    final groups = linkGroups([
      for (final e in list) e.supersetGroup,
    ], list.indexWhere((e) => e.id == exerciseId));
    return _arrange([
      for (final (i, e) in list.indexed)
        e.copyWith(supersetGroup: () => groups[i]),
    ]);
  }

  /// Takes an exercise out of its superset. From the middle it moves below
  /// the superset, so the others stay linked.
  Future<void> unlink(int exerciseId) {
    final list = [..._draft.exercises];
    final i = list.indexWhere((e) => e.id == exerciseId);
    if (i < 0) return Future.value();
    final run = supersetRun([for (final e in list) e.supersetGroup], i);
    final item = list.removeAt(i).copyWith(supersetGroup: () => null);
    list.insert(run == null || i == run.start ? i : run.end - 1, item);
    return _arrange(list);
  }

  /// Shows [list] and writes its order and superset groups, without the
  /// groups that link nothing.
  Future<void> _arrange(List<DraftExercise> list) async {
    final before = {for (final e in _draft.exercises) e.id: e.supersetGroup};
    final groups = dropLoneGroups([for (final e in list) e.supersetGroup]);
    final next = [
      for (final (i, e) in list.indexed)
        e.supersetGroup == groups[i]
            ? e
            : e.copyWith(supersetGroup: () => groups[i]),
    ];
    state = AsyncData(_draft.copyWith(exercises: next));
    for (final e in next) {
      if (before[e.id] == e.supersetGroup) continue;
      await _repo.updateExercise(
        e.id,
        WorkoutExercisesCompanion(supersetGroup: Value(e.supersetGroup)),
      );
    }
    await _repo.reorderExercises([for (final e in next) e.id]);
  }

  void setExerciseNote(int exerciseId, String? note) {
    final ex = _draft.byId(exerciseId);
    final n = note?.trim();
    final value = n == null || n.isEmpty ? null : n;
    if (ex == null || ex.note == value) return;
    _replaceExercise(ex.copyWith(note: () => value));
    unawaited(
      _repo.updateExercise(
        exerciseId,
        WorkoutExercisesCompanion(note: Value(value)),
      ),
    );
  }

  /// Rest after a set of this exercise in this workout. Null goes back to the
  /// default from settings.
  void setRest(int exerciseId, int? seconds) {
    final ex = _draft.byId(exerciseId);
    if (ex == null || ex.restSeconds == seconds) return;
    _replaceExercise(ex.copyWith(restSeconds: () => seconds));
    unawaited(
      _repo.updateExercise(
        exerciseId,
        WorkoutExercisesCompanion(restSeconds: Value(seconds)),
      ),
    );
  }

  /// Drops a running stopwatch of [old] when [now] records no time.
  void _stopTiming(DraftExercise old, Exercise now) {
    if (now.trackingType == TrackingType.duration) return;
    ref.read(setStopwatchProvider.notifier).cancel(old.sets.map((s) => s.id));
  }

  /// Takes over the settings of [e] after editing it, and its sets as they are
  /// stored now: their numbers may have been converted. Open sets lose the
  /// targets and the set type that it no longer has, and the bests are counted
  /// its way.
  Future<void> refreshExercise(Exercise e) async {
    if (!ref.mounted) return;
    final same = [
      for (final x in _draft.exercises)
        if (x.exercise.id == e.id) x.id,
    ];
    if (same.isEmpty) return;
    final w = _draft.workout;
    final loaded = await _repo.load(workoutId);
    final previous = await _repo.previousSets(
      e.id,
      excludeWorkoutId: w.id,
      before: w.startedAt,
    );
    final bests = bestsBefore(await _repo.setFacts([e.id]), w.id, w.startedAt);
    if (!ref.mounted) return;
    final stored = {
      for (final x in loaded?.exercises ?? const <LoadedExercise>[])
        for (final s in x.sets) s.id: s,
    };
    final reps = e.trackingType == TrackingType.reps;
    WorkoutSet fitted(WorkoutSet s) {
      final kg = reps ? null : s.loadKg;
      // Stored that way already, see [ExerciseRepository.update].
      if (s.isCompleted) return s.copyWith(loadKg: Value(kg));
      final plan = s.plan.fitting(e);
      final u = s.copyWith(
        loadKg: Value(kg),
        setType: setTypeFits(e, s.setType) ? s.setType : SetType.normal,
        targetType: Value(s.targetType == null ? null : plan.type),
        targetLoadKg: Value(plan.loadKg),
        targetRepsMin: Value(plan.repsMin),
        targetRepsMax: Value(plan.repsMax),
        targetSeconds: Value(plan.seconds),
        targetDistanceM: Value(plan.metres),
      );
      return u == s ? s : _dirty[s.id] = u;
    }

    for (final id in same) {
      final x = _draft.byId(id);
      if (x == null || x.exercise.id != e.id) continue;
      _stopTiming(x, e);
      _replaceExercise(
        _withLoading(
          x.copyWith(
            exercise: e,
            sets: [
              for (final s in x.sets)
                fitted(_dirty[s.id] ?? stored[s.id] ?? s),
            ],
            previous: previous,
            bests: () => bests[e.id],
          ),
        ),
      );
    }
    flush();
  }

  Future<void> rename(String name) async {
    final n = name.trim();
    if (n.isEmpty) return;
    state = AsyncData(
      _draft.copyWith(workout: _draft.workout.copyWith(name: n)),
    );
    await _repo.rename(workoutId, n);
  }

  Future<void> setWorkoutNote(String? note) async {
    final n = note?.trim();
    final value = n == null || n.isEmpty ? null : n;
    state = AsyncData(
      _draft.copyWith(workout: _draft.workout.copyWith(note: Value(value))),
    );
    await _repo.setNote(workoutId, value);
  }

  /// Moves a past workout in time. Callers check the pair first.
  Future<void> setTimes(DateTime start, DateTime end) async {
    state = AsyncData(
      _draft.copyWith(
        workout: _draft.workout.copyWith(startedAt: start, endedAt: Value(end)),
      ),
    );
    await _repo.setTimes(workoutId, start, end);
  }

  void setBodyweight(double? kg) {
    state = AsyncData(_draft.copyWith(bodyweightKg: () => kg));
  }

  // ------------------------------------------------------------ persistence

  void flush() {
    _debounce?.cancel();
    unawaited(_writeDirty());
  }

  /// Stores everything, also a delete that could still be undone.
  Future<void> writeOut() async {
    reopenErased();
    await commitDelete();
    _debounce?.cancel();
    await _writeDirty();
  }

  /// Leaving the app: a delete can't wait for its snackbar any longer.
  void _settle() {
    if (state.hasValue) reopenErased();
    unawaited(commitDelete());
    flush();
  }

  Future<void> _writeDirty() async {
    if (_dirty.isEmpty) return;
    final batch = _dirty.values.toList();
    _dirty.clear();
    await _repo.writeSets(batch);
  }

  /// Starts or restarts rest by hand with the time of the exercise completed
  /// last, else the default.
  void startRest() {
    if (!_draft.isLive) return;
    final fallback = ref.read(settingsProvider).defaultRestSeconds;
    ref.read(restTimerProvider.notifier).start(_draft.restAfterLast(fallback));
  }

  /// Completes every unchecked set the way ✓ does, filling empty fields from
  /// hints. Sets with nothing to use for a field they need stay unchecked and
  /// are counted in `skipped`. Marked sets get no time, and no rest starts.
  ({int marked, int skipped}) markAllDone() {
    final result = _markDone();
    flush();
    return result;
  }

  ({int marked, int skipped}) _markDone({bool enteredOnly = false}) {
    var marked = 0;
    var skipped = 0;
    for (final id in [for (final e in _draft.exercises) e.id]) {
      for (var i = 0; i < _draft.byId(id)!.sets.length; i++) {
        final ex = _draft.byId(id)!;
        final s = ex.sets[i];
        if (s.isCompleted || (enteredOnly && !_draft.isEntered(ex, i))) {
          continue;
        }
        final c = ex.completion(i);
        if (c.result != CompleteResult.ok) {
          skipped++;
          continue;
        }
        final u = c.set.copyWith(
          isCompleted: true,
          completedAt: const Value(null),
        );
        _replaceSet(id, u);
        _dirty[u.id] = u;
        marked++;
      }
    }
    return (marked: marked, skipped: skipped);
  }

  /// Finishes a live workout or saves edits of a past one. A live one ends at
  /// [endedAt] instead of now. A default name becomes
  /// [WorkoutDraft.suggestedName]. Sets with numbers of their own are kept
  /// ([WorkoutDraft.isEntered]), other sets without a ✓ are dropped.
  /// Returns false if nothing was logged (the workout is removed).
  Future<bool> finish({DateTime? endedAt}) async {
    _debounce?.cancel();
    _cancelStopwatch();
    reopenErased();
    await commitDelete();
    _markDone(enteredOnly: true);
    await _writeDirty();
    final d = _draft;
    final bodyweight = d.isLive
        ? ref.read(settingsProvider).bodyweightKg
        : d.bodyweightKg;
    final saved = await _repo.finish(
      workoutId,
      bodyweightKg: bodyweight,
      keepEndedAt: !d.isLive,
      endedAt: d.isLive ? endedAt : null,
      name: d.suggestedName,
    );
    if (d.isLive) ref.read(restTimerProvider.notifier).skip();
    _release();
    return saved;
  }

  /// Whether there is nothing to lose. Not so for a workout that had
  /// exercises, or while a removed one can still come back.
  bool get isBlank =>
      _pending == null &&
      _draft.exercises.isEmpty &&
      _draft.workout.exerciseCount == 0 &&
      _draft.workout.note == null;

  Future<void> discard() async {
    _debounce?.cancel();
    _cancelStopwatch();
    await commitDelete();
    _dirty.clear();
    final live = state.value?.isLive ?? true;
    await _repo.discard(workoutId);
    // Dropping a past workout must not stop the live workout’s rest timer.
    if (live) ref.read(restTimerProvider.notifier).skip();
    _release();
  }

  /// A set still being timed in this workout is not stored.
  void _cancelStopwatch() => ref.read(setStopwatchProvider.notifier).cancel([
    for (final e in state.value?.exercises ?? const <DraftExercise>[])
      for (final s in e.sets) s.id,
  ]);

  void _release() {
    _keepAlive?.close();
    _keepAlive = null;
  }
}

final workoutEditorProvider = AsyncNotifierProvider.autoDispose
    .family<WorkoutEditor, WorkoutDraft, int>(WorkoutEditor.new);
