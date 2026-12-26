import 'package:drift/drift.dart' show Value;
import 'package:flutter/foundation.dart';

import '../data/database.dart';
import 'equipment.dart';
import 'units.dart';

/// Most sets one exercise of a template can have.
const int kMaxPlannedSets = 20;

/// What one set is meant to be: its type, and the targets its exercise records.
@immutable
class SetPlan {
  const SetPlan({
    this.type = SetType.normal,
    this.loadKg,
    this.repsMin,
    this.repsMax,
    this.seconds,
    this.metres,
  });

  SetPlan.fromRow(TemplateSet row)
    : type = row.setType,
      loadKg = row.loadKg,
      repsMin = row.repsMin,
      repsMax = row.repsMax,
      seconds = row.durationSeconds,
      metres = row.distanceM;

  final SetType type;

  /// Canonical kg, signed like a logged load.
  final double? loadKg;
  final int? repsMin;

  /// Null when [repsMin] is meant exactly, or as the least for an AMRAP set.
  final int? repsMax;
  final int? seconds;
  final double? metres;

  bool get hasTarget =>
      loadKg != null || repsMin != null || seconds != null || metres != null;

  bool sameReps(SetPlan o) => repsMin == o.repsMin && repsMax == o.repsMax;

  /// Whether the targets are the same, whatever the type.
  bool sameTarget(SetPlan o) =>
      loadKg == o.loadKg &&
      sameReps(o) &&
      seconds == o.seconds &&
      metres == o.metres;

  /// Whether [reps] are what this plan asks for.
  bool covers(int reps) {
    final min = repsMin;
    if (min == null) return true;
    return reps >= min && (type == SetType.amrap || reps <= (repsMax ?? min));
  }

  SetPlan copyWith({
    SetType? type,
    double? Function()? loadKg,
    int? Function()? repsMin,
    int? Function()? repsMax,
    int? Function()? seconds,
    double? Function()? metres,
  }) => SetPlan(
    type: type ?? this.type,
    loadKg: loadKg != null ? loadKg() : this.loadKg,
    repsMin: repsMin != null ? repsMin() : this.repsMin,
    repsMax: repsMax != null ? repsMax() : this.repsMax,
    seconds: seconds != null ? seconds() : this.seconds,
    metres: metres != null ? metres() : this.metres,
  );

  /// This plan without what [e] doesn't record, or a type or load it can't
  /// have.
  SetPlan fitting(Exercise e) {
    final t = e.trackingType;
    return SetPlan(
      type: setTypeFits(e, type) ? type : SetType.normal,
      loadKg: fitsLoad(e, loadKg) ? loadKg : null,
      repsMin: t.hasReps ? repsMin : null,
      repsMax: t.hasReps && type != SetType.amrap ? repsMax : null,
      seconds: t == TrackingType.duration ? seconds : null,
      metres: t == TrackingType.distance ? metres : null,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is SetPlan && other.type == type && sameTarget(other);

  @override
  int get hashCode =>
      Object.hash(type, loadKg, repsMin, repsMax, seconds, metres);
}

/// Whether [e] has a load to enter.
bool takesLoad(Exercise e) =>
    e.trackingType == TrackingType.weights || e.loadMode != LoadMode.none;

/// Whether a set of [e] can be given [type]. Warm-ups and AMRAP are about reps,
/// so a time or distance exercise has neither, and a drop set needs a load.
bool setTypeFits(Exercise e, SetType type) =>
    e.trackingType.hasReps ||
    switch (type) {
      SetType.normal || SetType.failure => true,
      SetType.drop => takesLoad(e),
      SetType.warmup || SetType.amrap => false,
    };

/// The types to offer for a set of [e]. A [current] type that doesn't fit is
/// kept, so an old set still shows it and can be changed back.
List<SetType> setTypeChoices(Exercise e, [SetType? current]) => [
  for (final t in SetType.values)
    if (t == current || setTypeFits(e, t)) t,
];

/// Whether [load] is one that [e] can have.
bool fitsLoad(Exercise e, double? load) {
  if (load == null) return false;
  if (e.trackingType == TrackingType.weights) return load >= 0;
  return switch (e.loadMode) {
    LoadMode.none => false,
    LoadMode.added => load >= 0,
    LoadMode.assisted => load <= 0,
  };
}

/// The plan a set of a workout was started with.
extension PlannedSet on WorkoutSet {
  SetPlan get plan => SetPlan(
    type: targetType ?? setType,
    loadKg: targetLoadKg,
    repsMin: targetRepsMin,
    repsMax: targetRepsMax,
    seconds: targetSeconds,
    metres: targetDistanceM,
  );

  /// This open set without the type and the targets that [e] can't have.
  WorkoutSet fitting(Exercise e) {
    final p = plan.fitting(e);
    return copyWith(
      setType: setTypeFits(e, setType) ? setType : SetType.normal,
      targetType: Value(targetType == null ? null : p.type),
      targetLoadKg: Value(p.loadKg),
      targetRepsMin: Value(p.repsMin),
      targetRepsMax: Value(p.repsMax),
      targetSeconds: Value(p.seconds),
      targetDistanceM: Value(p.metres),
    );
  }
}

/// Reps from a min and a max field, whatever is in them: a lone max is the
/// min, a pair in the wrong order is swapped, and everything is kept in 1–100.
({int? min, int? max}) repsFromFields(String min, String max) {
  int? read(String s) => int.tryParse(s.trim())?.clamp(1, 100);
  final a = read(min);
  final b = read(max);
  if (a == null || b == null || a == b) return (min: a ?? b, max: null);
  return a < b ? (min: a, max: b) : (min: b, max: a);
}

/// The sets below [index] that an edit there carries down to: those of the
/// same type with the same [value], up to the first that differs.
List<int> linkedBelow(
  List<SetPlan> plans,
  int index,
  Object? Function(SetPlan) value,
) {
  final out = <int>[];
  for (var i = index + 1; i < plans.length; i++) {
    if (plans[i].type != plans[index].type) continue;
    if (value(plans[i]) != value(plans[index])) break;
    out.add(i);
  }
  return out;
}

/// Runs of equal plans next to each other, as `[start, end)`.
List<({int start, int end})> planRuns(List<SetPlan> plans) {
  final runs = <({int start, int end})>[];
  for (var i = 0; i < plans.length;) {
    var end = i + 1;
    while (end < plans.length && plans[end] == plans[i]) {
      end++;
    }
    runs.add((start: i, end: end));
    i = end;
  }
  return runs;
}

/// The targets of [p], e.g. "80 kg × 8–12", "5+ reps" or "1:30". Empty when it
/// has none.
String fmtPlan(SetPlan p, Exercise e, WeightUnit unit) {
  final kg = fitsLoad(e, p.loadKg) ? p.loadKg : null;
  final sign = e.trackingType != TrackingType.bodyweight || kg == null
      ? ''
      : kg < 0
      ? kMinus
      : '+';
  final load = kg == null
      ? null
      : '$sign${fmtWeight(kg.abs(), unit)} ${unit.label}';
  final du = e.distanceIn(unit);
  final value = switch (e.trackingType) {
    TrackingType.duration => p.seconds == null ? '' : fmtHms(p.seconds!),
    TrackingType.distance =>
      p.metres == null ? '' : '${fmtDistance(p.metres!, du)} ${du.label}',
    _ =>
      fmtRepsRange(p.repsMin, p.repsMax) +
          (p.type == SetType.amrap && p.repsMin != null ? '+' : ''),
  };
  if (value.isEmpty) return load ?? '';
  if (load != null) return '$load $kTimes $value';
  if (!e.trackingType.hasReps) return value;
  return value == '1' ? '1 rep' : '$value reps';
}

/// The plan of an exercise from before sets had targets of their own. Types
/// follow the last session ([lastTypes], null if there was none), as they did
/// then. Failure is an outcome, so it isn't taken. A target weight was only
/// shown until there was a session, so one that has served is dropped.
List<SetPlan> plansFromLegacy({
  required int sets,
  required int? repsMin,
  required int? repsMax,
  required double? loadKg,
  required List<SetType>? lastTypes,
}) => [
  for (var i = 0; i < sets; i++)
    switch (lastTypes?.elementAtOrNull(i)) {
      SetType.warmup => const SetPlan(type: SetType.warmup),
      final t => SetPlan(
        type: t == null || t == SetType.failure ? SetType.normal : t,
        loadKg: lastTypes == null ? loadKg : null,
        repsMin: repsMin,
        repsMax: t == SetType.amrap ? null : repsMax,
      ),
    },
];
