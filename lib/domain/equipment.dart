import '../data/database.dart';
import 'loading.dart';

/// The equipment the user added, by id.
typedef CustomEquipmentById = Map<int, CustomEquipment>;

String equipmentLabel(Exercise e, CustomEquipmentById custom) =>
    custom[e.customEquipmentId]?.name ?? e.equipment.label;

extension ExerciseLoad on Exercise {
  /// Whether volume counts the entered load twice: it is that of one of two
  /// dumbbells, or of one side of the bar.
  bool get doubleLoad => perDumbbell || plateEntry == PlateEntry.oneSide;
}

/// The bar weight of [equipment] in the settings. Null when it has no bar.
double? settingsBarKg(Equipment equipment, UserSettings s) =>
    switch (equipment) {
      Equipment.barbell => barWeightKg(s.barWeightKg, s.weightUnit),
      Equipment.szBar => s.szBarWeightKg ?? defaultSzBarKg(s.weightUnit),
      _ => null,
    };

/// How [e] is loaded: the weight of its bar without plates (null when it takes
/// none) and the smallest step its entered load can go up by, in kg.
({double? barKg, double stepKg}) loadingOf(
  Exercise e,
  UserSettings s,
  CustomEquipmentById custom,
) {
  final unit = s.weightUnit;
  final plates = parsePlates(s.plates, unit);
  final own = custom[e.customEquipmentId];
  if (own?.barWeightKg case final bar?) {
    return (
      barKg: bar,
      stepKg: loadStep(Equipment.barbell, unit, plates, e.plateEntry),
    );
  }
  if (e.equipment == Equipment.machine && e.takesPlates) {
    return (
      barKg: 0,
      stepKg: loadStep(Equipment.barbell, unit, plates, e.plateEntry),
    );
  }
  return (
    barKg: settingsBarKg(e.equipment, s),
    stepKg: own?.stepKg ?? loadStep(e.equipment, unit, plates, e.plateEntry),
  );
}

/// Muscle, equipment and type of an exercise in a picker, e.g.
/// "Chest · Barbell".
String exerciseDetail(Exercise e, [CustomEquipmentById custom = const {}]) =>
    '${e.muscleGroup.label} · ${exerciseSubtitle(e, custom)}';

/// Equipment and type for a list subtitle, e.g. "Barbell", "Bodyweight" or
/// "Kettlebell · Distance + weight".
String exerciseSubtitle(Exercise e, [CustomEquipmentById custom = const {}]) =>
    [
      if (e.equipment != Equipment.none) equipmentLabel(e, custom),
      if (e.equipment == Equipment.none ||
          e.trackingType != TrackingType.weights)
        exerciseTypeLabel(e),
    ].join(' · ');

String exerciseTypeLabel(Exercise e) => switch ((e.trackingType, e.loadMode)) {
  (TrackingType.weights, _) => 'Weights',
  (TrackingType.duration, LoadMode.none) => 'Time',
  (TrackingType.duration, _) => 'Time + weight',
  (TrackingType.distance, LoadMode.none) => 'Distance',
  (TrackingType.distance, _) => 'Distance + weight',
  (_, LoadMode.none) => 'Bodyweight',
  (_, LoadMode.added) => 'Bodyweight + weight',
  (_, LoadMode.assisted) => 'Assisted bodyweight',
};
