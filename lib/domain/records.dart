import 'dart:math' as math;

import 'package:collection/collection.dart';

import '../data/enums.dart';

const double _eps = 1e-6;

/// Load actually moved in kg. For bodyweight exercises this requires a known
/// body weight: body weight + signed load. Reps only have none.
double? effectiveLoad({
  required TrackingType type,
  required double? loadKg,
  required double? bodyweightKg,
}) {
  if (type == TrackingType.weights) return loadKg;
  if (type == TrackingType.reps || bodyweightKg == null) return null;
  return bodyweightKg + (loadKg ?? 0);
}

/// Volume of one set in kg. [doubleLoad] counts the entered load twice and
/// [perSide] the reps. Records and e1RM use the entered values instead.
/// Time and distance sets have no volume.
double setVolume({
  required TrackingType type,
  required double? loadKg,
  required int? reps,
  required double? bodyweightKg,
  bool perSide = false,
  bool doubleLoad = false,
}) {
  if (!type.hasReps || reps == null || reps <= 0) return 0;
  final eff = effectiveLoad(
    type: type,
    loadKg: _bothLoads(loadKg, doubleLoad: doubleLoad),
    bodyweightKg: bodyweightKg,
  );
  if (eff == null || eff <= 0) return 0;
  return eff * (perSide ? reps * 2 : reps);
}

/// The weight of both where [loadKg] is that of one. Assistance is never split.
double? _bothLoads(double? loadKg, {required bool doubleLoad}) =>
    doubleLoad && loadKg != null && loadKg > 0 ? loadKg * 2 : loadKg;

/// Epley estimated 1RM; only meaningful for 1–12 reps.
double? estimateOneRm(double load, int reps) {
  if (reps < 1 || reps > 12 || load <= 0) return null;
  if (reps == 1) return load;
  return load * (1 + reps / 30);
}

enum PrKind {
  heaviest('Heaviest'),
  e1rm('Best e1RM'),
  bestLoad('Best load'),
  mostReps('Most reps'),
  longestTime('Longest time'),
  longestDistance('Longest distance'),

  /// Faster than every earlier set over that distance or more.
  bestPace('Best pace');

  const PrKind(this.label);
  final String label;
}

/// A completed set joined with the context needed for records.
class SetFact {
  const SetFact({
    required this.workoutId,
    required this.startedAt,
    required this.exerciseId,
    required this.type,
    required this.mode,
    required this.loadKg,
    required this.reps,
    required this.bodyweightKg,
    this.durationSeconds,
    this.distanceM,
    this.muscleGroup = MuscleGroup.other,
    this.secondaryMuscles = const [],
    this.perSide = false,
    this.doubleLoad = false,
  });

  final int workoutId;
  final DateTime startedAt;
  final int exerciseId;
  final TrackingType type;
  final LoadMode mode;
  final double? loadKg;
  final int? reps;
  final double? bodyweightKg;
  final int? durationSeconds;
  final double? distanceM;
  final MuscleGroup muscleGroup;
  final List<MuscleGroup> secondaryMuscles;
  final bool perSide;
  final bool doubleLoad;

  /// Whether the set holds what its type records: reps, a time or a distance.
  bool get isLogged => switch (type) {
    TrackingType.duration => (durationSeconds ?? 0) > 0,
    TrackingType.distance => (distanceM ?? 0) > 0,
    _ => (reps ?? 0) > 0,
  };

  /// Average speed in m/s of a distance set with a time.
  double? get speed {
    final d = distanceM ?? 0;
    final t = durationSeconds ?? 0;
    return type == TrackingType.distance && d > 0 && t > 0 ? d / t : null;
  }

  /// What an estimated max goes by: the entered weight, or the body weight with
  /// all that was added to it.
  double? get strengthLoad => effectiveLoad(
    type: type,
    loadKg: type == TrackingType.bodyweight
        ? _bothLoads(loadKg, doubleLoad: doubleLoad)
        : loadKg,
    bodyweightKg: bodyweightKg,
  );

  double get volume => setVolume(
    type: type,
    loadKg: loadKg,
    reps: reps,
    bodyweightKg: bodyweightKg,
    perSide: perSide,
    doubleLoad: doubleLoad,
  );
}

/// Best values of one exercise over a set of facts.
class ExerciseBests {
  double? heaviest;
  double? e1rm;
  double? bestLoad;
  int? mostReps;

  /// Seconds.
  int? longestTime;

  /// Metres.
  double? longestDistance;

  /// Speeds in m/s by distance, without the sets a longer one was as fast as.
  final List<({double distanceM, double speed})> _paces = [];

  /// A set this much shorter still counts as covering a distance.
  static const _paceSlack = 0.02;

  /// The fastest speed in m/s over [distanceM] or more.
  double? paceOver(double distanceM) => _paces
      .where((p) => p.distanceM >= distanceM * (1 - _paceSlack))
      .map((p) => p.speed)
      .maxOrNull;

  /// The fastest speed in m/s over any distance.
  double? get bestPace => paceOver(0);

  /// The speed a set over [distanceM] has to beat: the fastest over that
  /// distance or more, or that of the longest set when none went as far.
  double? _paceToBeat(double distanceM) =>
      paceOver(distanceM) ?? maxBy(_paces, (p) => p.distanceM)?.speed;

  void _addTimed(SetFact f) {
    if (!f.isLogged) return;
    final load = f.loadKg ?? 0;
    if (f.mode != LoadMode.none && load > 0) heaviest = _max(heaviest, load);
    if (f.type == TrackingType.duration) {
      longestTime = math.max(longestTime ?? 0, f.durationSeconds!);
      return;
    }
    final d = f.distanceM!;
    longestDistance = _max(longestDistance, d);
    final speed = f.speed;
    if (speed == null ||
        _paces.any((p) => p.distanceM >= d && p.speed >= speed)) {
      return;
    }
    _paces
      ..removeWhere((p) => p.distanceM <= d && p.speed <= speed)
      ..add((distanceM: d, speed: speed));
  }

  void add(SetFact f) {
    if (!f.type.hasReps) {
      _addTimed(f);
      return;
    }
    final reps = f.reps;
    if (reps == null || reps <= 0) return;
    if (f.type == TrackingType.weights) {
      final load = f.loadKg;
      if (load == null) return;
      heaviest = _max(heaviest, load);
      final e = estimateOneRm(load, reps);
      if (e != null) e1rm = _max(e1rm, e);
      return;
    }
    final load = f.loadKg ?? 0;
    if (f.mode != LoadMode.none) bestLoad = _max(bestLoad, load);
    if (load >= -_eps) {
      mostReps = mostReps == null || reps > mostReps! ? reps : mostReps;
    }
    final eff = f.strengthLoad;
    if (eff != null) {
      final e = estimateOneRm(eff, reps);
      if (e != null) e1rm = _max(e1rm, e);
    }
  }

  double? valueOf(PrKind k) => switch (k) {
    PrKind.heaviest => heaviest,
    PrKind.e1rm => e1rm,
    PrKind.bestLoad => bestLoad,
    PrKind.mostReps => mostReps?.toDouble(),
    PrKind.longestTime => longestTime?.toDouble(),
    PrKind.longestDistance => longestDistance,
    PrKind.bestPace => bestPace,
  };

  /// Kinds in which [f] beats these bests. A kind with no best can't be beaten.
  Set<PrKind> beatenBy(SetFact f) =>
      (ExerciseBests()..add(f)).beats(this).keys.toSet();

  /// Kinds in which these bests beat [prev], with the new best. A pace is
  /// measured against [prev] over the same distance or more, and against its
  /// longest set when going further than ever.
  Map<PrKind, double> beats(ExerciseBests prev) {
    final out = <PrKind, double>{};
    for (final k in PrKind.values) {
      if (k == PrKind.bestPace) {
        final fastest = _paces
            .where((p) {
              final b = prev._paceToBeat(p.distanceM);
              return b != null && p.speed > b + _eps;
            })
            .map((p) => p.speed)
            .maxOrNull;
        if (fastest != null) out[k] = fastest;
        continue;
      }
      final a = valueOf(k);
      final b = prev.valueOf(k);
      if (a != null && b != null && a > b + _eps) out[k] = a;
    }
    return out;
  }

  ExerciseBests copy() => ExerciseBests()
    ..heaviest = heaviest
    ..e1rm = e1rm
    ..bestLoad = bestLoad
    ..mostReps = mostReps
    ..longestTime = longestTime
    ..longestDistance = longestDistance
    .._paces.addAll(_paces);

  static double _max(double? a, double b) => a == null || b > a ? b : a;
}

/// Best load at one rep count.
class RepMax {
  const RepMax(this.reps, this.loadKg, this.workoutId, this.date);
  final int reps;
  final double loadKg;
  final int workoutId;
  final DateTime date;
}

/// Whether a table of best loads per rep count says anything for [mode].
/// Bodyweight-only sets all carry the same load.
bool hasRepMaxes(TrackingType type, LoadMode mode) =>
    type == TrackingType.weights || (type.hasReps && mode != LoadMode.none);

/// Best load at each exact rep count from 1 to [maxReps], by reps. [facts] are
/// working sets (warm-ups are left out when building them). Loads are the
/// entered ones: for bodyweight exercises the signed extra or assisted load,
/// where the higher value (closer to zero when assisted) is better. An equal
/// load keeps the date it was first set. Counts without a set are left out.
List<RepMax> repMaxes(Iterable<SetFact> facts, {int maxReps = 12}) {
  final sorted = [...facts]
    ..sort((a, b) {
      final c = a.startedAt.compareTo(b.startedAt);
      return c != 0 ? c : a.workoutId.compareTo(b.workoutId);
    });
  final best = <int, RepMax>{};
  for (final f in sorted) {
    final reps = f.reps;
    if (reps == null || reps < 1 || reps > maxReps) continue;
    if (!hasRepMaxes(f.type, f.mode)) continue;
    final weights = f.type == TrackingType.weights;
    final load = f.loadKg ?? (weights ? null : 0);
    if (load == null || (weights && load <= 0)) continue;
    final prev = best[reps];
    if (prev == null || load > prev.loadKg + _eps) {
      best[reps] = RepMax(reps, load, f.workoutId, f.startedAt);
    }
  }
  return [for (final r in best.keys.toList()..sort()) best[r]!];
}

/// Bests per exercise from the workouts before [workoutId], which started at
/// [start]. Exercises without earlier sets are missing.
Map<int, ExerciseBests> bestsBefore(
  List<SetFact> facts,
  int workoutId,
  DateTime start,
) {
  final before = <int, ExerciseBests>{};
  for (final f in facts) {
    if (f.workoutId != workoutId &&
        (f.startedAt.isBefore(start) ||
            (f.startedAt == start && f.workoutId < workoutId))) {
      before.putIfAbsent(f.exerciseId, ExerciseBests.new).add(f);
    }
  }
  return before;
}

/// Records set while logging: the kinds each fact beats, measured against
/// [before] and the facts above it. Null entries (warm-ups, open sets) never
/// count.
List<Set<PrKind>> liveRecords(ExerciseBests before, List<SetFact?> facts) {
  final best = before.copy();
  final result = <Set<PrKind>>[];
  for (final f in facts) {
    result.add(f == null ? const {} : best.beatenBy(f));
    if (f != null) best.add(f);
  }
  return result;
}

/// The sets of one session that hold its new records, by set id. [sets] are the
/// session's working sets in order, measured against the bests [before] it; a
/// kind goes to the first set with the session's best value. Together they
/// hold the kinds of [computePrs].
Map<int, Set<PrKind>> setRecords(
  ExerciseBests before,
  Iterable<(int, SetFact)> sets,
) {
  final best = <PrKind, (int, double)>{};
  for (final (id, f) in sets) {
    (ExerciseBests()..add(f)).beats(before).forEach((k, v) {
      final b = best[k];
      if (b == null || v > b.$2 + _eps) best[k] = (id, v);
    });
  }
  final result = <int, Set<PrKind>>{};
  best.forEach((k, v) => (result[v.$1] ??= {}).add(k));
  return result;
}

/// Computes PRs set in [workoutId]. [facts] must contain all completed sets of
/// finished workouts for the relevant exercises, including [workoutId].
/// A PR requires an earlier best to beat. Returns exerciseId → kinds.
Map<int, Set<PrKind>> computePrs(List<SetFact> facts, int workoutId) {
  DateTime? start;
  for (final f in facts) {
    if (f.workoutId == workoutId) {
      start = f.startedAt;
      break;
    }
  }
  if (start == null) return const {};

  final before = <int, ExerciseBests>{};
  final current = <int, ExerciseBests>{};
  for (final f in facts) {
    if (f.workoutId == workoutId) {
      current.putIfAbsent(f.exerciseId, ExerciseBests.new).add(f);
    } else if (f.startedAt.isBefore(start) ||
        (f.startedAt == start && f.workoutId < workoutId)) {
      before.putIfAbsent(f.exerciseId, ExerciseBests.new).add(f);
    }
  }

  final result = <int, Set<PrKind>>{};
  current.forEach((exerciseId, now) {
    final prev = before[exerciseId];
    if (prev == null) return;
    final beaten = now.beats(prev);
    if (beaten.isNotEmpty) result[exerciseId] = beaten.keys.toSet();
  });
  return result;
}

/// An exercise that set at least one PR in a workout.
class PrEvent {
  const PrEvent({
    required this.workoutId,
    required this.exerciseId,
    required this.date,
    required this.values,
  });

  final int workoutId;
  final int exerciseId;
  final DateTime date;

  /// The new best per kind beaten.
  final Map<PrKind, double> values;
}

/// Every PR in [facts] (working sets of finished workouts), newest first. The
/// rules match [computePrs]: a PR needs an earlier best to beat.
List<PrEvent> prHistory(Iterable<SetFact> facts) {
  final events = <PrEvent>[];
  for (final sets in groupBy(facts, (f) => f.exerciseId).values) {
    final ordered = sets.sorted((a, b) {
      final c = a.startedAt.compareTo(b.startedAt);
      return c != 0 ? c : a.workoutId.compareTo(b.workoutId);
    });
    ExerciseBests? before;
    for (final session in groupBy(ordered, (f) => f.workoutId).values) {
      final now = ExerciseBests();
      session.forEach(now.add);
      final prev = before;
      if (prev != null) {
        final beaten = now.beats(prev);
        if (beaten.isNotEmpty) {
          events.add(
            PrEvent(
              workoutId: session.first.workoutId,
              exerciseId: session.first.exerciseId,
              date: session.first.startedAt,
              values: beaten,
            ),
          );
        }
      }
      final bests = before ??= ExerciseBests();
      session.forEach(bests.add);
    }
  }
  return events.sorted((a, b) {
    final c = b.date.compareTo(a.date);
    return c != 0 ? c : b.workoutId.compareTo(a.workoutId);
  });
}
