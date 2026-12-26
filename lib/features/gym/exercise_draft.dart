import 'package:flutter/foundation.dart';

import '../../data/database.dart';

/// Everything the exercise editor asks for besides the name and the notes.
@immutable
class ExerciseDraft {
  const ExerciseDraft({
    this.group,
    this.secondary = const {},
    this.type = TrackingType.weights,
    this.mode = LoadMode.none,
    this.equipment = Equipment.none,
    this.customId,
    this.perSide = false,
    this.perDumbbell = false,
    this.takesPlates = false,
    this.entry = PlateEntry.total,
  });

  ExerciseDraft.of(Exercise e)
    : group = e.muscleGroup,
      secondary = {...e.secondaryMuscles},
      type = e.trackingType,
      mode = e.loadMode,
      equipment = e.equipment,
      customId = e.customEquipmentId,
      perSide = e.perSide,
      perDumbbell = e.perDumbbell,
      takesPlates = e.takesPlates,
      entry = e.plateEntry;

  final MuscleGroup? group;
  final Set<MuscleGroup> secondary;
  final TrackingType type;
  final LoadMode mode;
  final Equipment equipment;
  final int? customId;
  final bool perSide;
  final bool perDumbbell;
  final bool takesPlates;
  final PlateEntry entry;

  /// [secondary] in the order the muscles are listed everywhere.
  List<MuscleGroup> get secondarySorted => [
    for (final g in MuscleGroup.values)
      if (secondary.contains(g)) g,
  ];

  /// Whether the exercise is loaded with plates. [own] is its custom equipment.
  bool loadsPlates(CustomEquipment? own) =>
      type == TrackingType.weights &&
      switch (equipment) {
        Equipment.barbell || Equipment.szBar => true,
        Equipment.machine => takesPlates,
        Equipment.other => own?.barWeightKg != null,
        _ => false,
      };

  /// Drops what the type and the equipment don't offer.
  ExerciseDraft fitted(CustomEquipment? own) => ExerciseDraft(
    group: group,
    secondary: secondary,
    type: type,
    mode: mode,
    equipment: equipment,
    // The equipment may have been deleted while the editor was open.
    customId: own?.id,
    perSide: perSide && type != TrackingType.distance,
    perDumbbell: perDumbbell && type.hasReps,
    takesPlates: takesPlates,
    entry: loadsPlates(own) ? entry : PlateEntry.total,
  );

  ExerciseDraft copyWith({
    MuscleGroup? group,
    Set<MuscleGroup>? secondary,
    TrackingType? type,
    LoadMode? mode,
    bool? perSide,
    bool? perDumbbell,
    bool? takesPlates,
    PlateEntry? entry,
  }) => ExerciseDraft(
    group: group ?? this.group,
    // The main muscle doesn't help itself.
    secondary: (secondary ?? this.secondary).difference({group ?? this.group}),
    type: type ?? this.type,
    mode: mode ?? this.mode,
    equipment: equipment,
    customId: customId,
    perSide: perSide ?? this.perSide,
    perDumbbell: perDumbbell ?? this.perDumbbell,
    takesPlates: takesPlates ?? this.takesPlates,
    entry: entry ?? this.entry,
  );

  ExerciseDraft withEquipment(Equipment equipment, {int? customId}) =>
      ExerciseDraft(
        group: group,
        secondary: secondary,
        type: type,
        mode: mode,
        equipment: equipment,
        customId: customId,
        perSide: perSide,
        perDumbbell: perDumbbell && equipment == Equipment.dumbbell,
        takesPlates: takesPlates,
        entry: entry,
      );

  @override
  bool operator ==(Object other) =>
      other is ExerciseDraft &&
      other.group == group &&
      setEquals(other.secondary, secondary) &&
      other.type == type &&
      other.mode == mode &&
      other.equipment == equipment &&
      other.customId == customId &&
      other.perSide == perSide &&
      other.perDumbbell == perDumbbell &&
      other.takesPlates == takesPlates &&
      other.entry == entry;

  @override
  int get hashCode => Object.hash(
    group,
    Object.hashAllUnordered(secondary),
    type,
    mode,
    equipment,
    customId,
    perSide,
    perDumbbell,
    takesPlates,
    entry,
  );
}
