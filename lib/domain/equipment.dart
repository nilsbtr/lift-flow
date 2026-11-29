import '../data/database.dart';
import 'loading.dart';

/// The equipment the user added, by id.
typedef CustomEquipmentById = Map<int, CustomEquipment>;

String equipmentLabel(Exercise e, CustomEquipmentById custom) =>
    custom[e.customEquipmentId]?.name ?? e.equipment.label;

/// The bar weight of [equipment] in the settings. Null when it has no bar.
double? settingsBarKg(Equipment equipment, UserSettings s) =>
    switch (equipment) {
      Equipment.barbell => barWeightKg(s.barWeightKg, s.weightUnit),
      Equipment.szBar => s.szBarWeightKg ?? defaultSzBarKg(s.weightUnit),
      _ => null,
    };

/// How [e] is loaded: the weight of its bar without plates (null when it takes
/// none) and the smallest step its load can go up by, in kg.
({double? barKg, double stepKg}) loadingOf(
  Exercise e,
  UserSettings s,
  CustomEquipmentById custom,
) {
  final unit = s.weightUnit;
  final plates = parsePlates(s.plates, unit);
  final own = custom[e.customEquipmentId];
  if (own?.barWeightKg case final bar?) {
    return (barKg: bar, stepKg: loadStep(Equipment.barbell, unit, plates));
  }
  return (
    barKg: settingsBarKg(e.equipment, s),
    stepKg: own?.stepKg ?? loadStep(e.equipment, unit, plates),
  );
}
