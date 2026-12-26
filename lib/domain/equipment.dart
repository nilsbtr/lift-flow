import '../data/database.dart';
import 'loading.dart';
import 'units.dart';

/// The equipment the user added, by id.
typedef CustomEquipmentById = Map<int, CustomEquipment>;

String equipmentLabel(Exercise e, CustomEquipmentById custom) =>
    custom[e.customEquipmentId]?.name ?? e.equipment.label;

extension ExerciseLoad on Exercise {
  /// Whether volume counts the entered load twice: it is that of one of two
  /// dumbbells, or of one side of the bar.
  bool get doubleLoad => perDumbbell || plateEntry == PlateEntry.oneSide;

  /// Which part of the weight is entered, as in "Weight in kg per side".
  String get loadPart => switch (plateEntry) {
    PlateEntry.oneSide => ' per side',
    PlateEntry.oneEnd => ' on one end',
    PlateEntry.total => perDumbbell ? ' each' : '',
  };

  /// The same for the reps or the time.
  String get countPart => perSide ? ' per side' : '';

  /// The unit its distances are logged and shown in: its own, or km (mi) for
  /// runs and m (yd) for what is done with a load, like carries.
  DistanceUnit distanceIn(WeightUnit unit) =>
      distanceUnit ?? DistanceUnit.of(unit, short: loadMode != LoadMode.none);
}

/// The heading of a load column: "KG", "+KG", "KG / SIDE", "KG / END"
/// or "KG EACH".
String loadHeader(Exercise e, WeightUnit unit) {
  final sign = switch (e.loadMode) {
    _ when e.trackingType != TrackingType.bodyweight => '',
    LoadMode.assisted => kMinus,
    _ => '+',
  };
  final part = switch (e.plateEntry) {
    PlateEntry.oneSide => ' / SIDE',
    PlateEntry.oneEnd => ' / END',
    PlateEntry.total => e.perDumbbell ? ' EACH' : '',
  };
  return '$sign${unit.label.toUpperCase()}$part';
}

/// The heading of the reps or time column: "REPS", "TIME / SIDE".
String countHeader(Exercise e) =>
    (e.trackingType.hasReps ? 'REPS' : 'TIME') + (e.perSide ? ' / SIDE' : '');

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
/// "Kettlebell · Distance + weight". "Other" says nothing, so it is left out.
String exerciseSubtitle(Exercise e, [CustomEquipmentById custom = const {}]) {
  final named = switch (e.equipment) {
    Equipment.none => false,
    Equipment.other => custom.containsKey(e.customEquipmentId),
    _ => true,
  };
  return [
    if (named) equipmentLabel(e, custom),
    if (!named || e.trackingType != TrackingType.weights) exerciseTypeLabel(e),
  ].join(' · ');
}

String exerciseTypeLabel(Exercise e) => switch ((e.trackingType, e.loadMode)) {
  (TrackingType.weights, _) => 'Weights',
  (TrackingType.reps, _) => 'Reps only',
  (TrackingType.duration, LoadMode.none) => 'Time',
  (TrackingType.duration, _) => 'Time + weight',
  (TrackingType.distance, LoadMode.none) => 'Distance',
  (TrackingType.distance, _) => 'Distance + weight',
  (_, LoadMode.none) => 'Bodyweight',
  (_, LoadMode.added) => 'Bodyweight + weight',
  (_, LoadMode.assisted) => 'Assisted bodyweight',
};
