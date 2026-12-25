import '../../data/database.dart';
import '../../domain/records.dart';
import '../../domain/stats.dart';
import '../../domain/units.dart';

/// The bests of [exercise] as value and label, by what it records, then the
/// number of [sessions].
List<(String, String)> exerciseStats(
  Exercise exercise,
  ExerciseBests bests, {
  required int sessions,
  required WeightUnit unit,
}) {
  final type = exercise.trackingType;
  final mode = exercise.loadMode;
  final distance = DistanceUnit.of(unit, mode);
  final heaviest = switch (bests.heaviest) {
    final kg? => ('${fmtWeight(kg, unit)} ${unit.label}', 'Heaviest'),
    _ => null,
  };
  return [
    if (!type.hasReps) ...[
      if (bests.longestTime case final s?) (fmtHms(s), 'Longest time'),
      if (bests.longestDistance case final m?)
        ('${fmtDistance(m, distance)} ${distance.label}', 'Longest distance'),
      if (bests.bestPace case final v?) (fmtPace(v, distance), 'Best pace'),
      ?heaviest,
    ] else if (type == TrackingType.weights)
      ?heaviest
    else ...[
      if (bests.bestLoad case final kg? when mode != LoadMode.none)
        (fmtLoad(type: type, mode: mode, loadKg: kg, unit: unit), 'Best load'),
      if (bests.mostReps case final reps?) ('$reps', 'Most reps'),
    ],
    if (bests.e1rm case final kg?)
      (fmtMetric(TrendMetric.e1rm, kg, unit), 'Best e1RM'),
    ('$sessions', plural(sessions, 'Session')),
  ];
}
