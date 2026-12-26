import 'package:flutter/foundation.dart';

import '../../data/database.dart';
import '../../domain/equipment.dart';
import '../../domain/exercise_guess.dart';
import '../../domain/exercise_search.dart';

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
    this.pair,
    this.takesPlates = false,
    this.entry = PlateEntry.total,
    this.distanceUnit,
  }) : _entryOf = null;

  const ExerciseDraft._({
    required this.group,
    required this.secondary,
    required this.type,
    required this.mode,
    required this.equipment,
    required this.customId,
    required this.perSide,
    required this.pair,
    required this.takesPlates,
    required this.entry,
    required this.distanceUnit,
    required this._entryOf,
  });

  ExerciseDraft.of(Exercise e)
    : group = e.muscleGroup,
      secondary = {...e.secondaryMuscles},
      type = e.trackingType,
      mode = e.loadMode,
      equipment = e.equipment,
      customId = e.customEquipmentId,
      perSide = e.perSide,
      pair = e.equipment.comesInPairs ? e.perDumbbell : null,
      takesPlates = e.takesPlates,
      entry = e.plateEntry,
      distanceUnit = e.distanceUnit,
      _entryOf =
          e.equipment == Equipment.other && e.plateEntry != PlateEntry.total
          ? (customId: e.customEquipmentId)
          : null;

  /// What the [name] of a new exercise gives away: the one of the catalogue it
  /// sounds like, with the equipment, the sides and the weight it mentions.
  factory ExerciseDraft.fromName(String name, CustomEquipmentById custom) {
    final g = guessExercise(name);
    final like = g.like;
    var d = like == null ? const ExerciseDraft() : ExerciseDraft.of(like);
    final helped = g.mode == LoadMode.assisted;

    // The user's own equipment, by its whole name.
    final words = ' ${exerciseWords(name).join(' ')} ';
    final own = custom.values.where((q) {
      final own = exerciseWords(q.name).join(' ');
      return own.isNotEmpty && words.contains(' $own ');
    }).firstOrNull;
    final said = own != null
        ? Equipment.other
        : g.plateLoaded
        ? Equipment.machine
        : g.equipment;
    if (said != null && said != d.equipment) {
      d = d._doneWith(said, own: own, helped: helped);
    }
    if (own == null && g.plateLoaded) d = d.copyWith(takesPlates: true);
    if (g.oneEnd && d.equipment.isBar) d = d.copyWith(entry: PlateEntry.oneEnd);

    if (g.mode case final mode? when said == null || said == Equipment.none) {
      if (d.type == TrackingType.reps && mode == LoadMode.added) {
        d = d.copyWith(type: TrackingType.weights);
      } else if (d.type.hasLoadMode) {
        d = d.copyWith(mode: mode.forType(d.type));
      }
    }
    if (g.oneArm) return d.copyWith(pair: false, perSide: true);
    return g.oneLeg ? d.copyWith(perSide: true) : d;
  }

  final MuscleGroup? group;
  final Set<MuscleGroup> secondary;
  final TrackingType type;
  final LoadMode mode;
  final Equipment equipment;
  final int? customId;
  final bool perSide;

  /// Whether the entered weight is that of each of two. Null as long as nobody
  /// said so: dumbbells mostly are a pair, the rest isn't.
  final bool? pair;
  final bool takesPlates;
  final PlateEntry entry;

  /// Null goes by the weight unit and the load, see [distanceIn].
  final DistanceUnit? distanceUnit;

  /// The custom equipment whose saved weights are those of one side or end. It
  /// may have been deleted or stopped taking plates since.
  final ({int? customId})? _entryOf;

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

  /// Whether to ask which plates the entered weight counts.
  bool asksEntry(CustomEquipment? own) =>
      loadsPlates(own) ||
      type == TrackingType.weights &&
          equipment == Equipment.other &&
          _entryOf == (customId: customId);

  /// Whether to ask if the entered weight is that of each of two.
  bool get asksPair =>
      equipment.comesInPairs &&
      (type == TrackingType.weights || mode.forType(type) == LoadMode.added);

  /// Whether the entered weight is that of each of two.
  bool get perDumbbell => asksPair && (pair ?? equipment == Equipment.dumbbell);

  /// Whether volume counts the entered weight twice.
  bool get doubleLoad => perDumbbell || entry == PlateEntry.oneSide;

  /// The unit distances are in unless the exercise has its own.
  DistanceUnit usualDistance(WeightUnit unit) =>
      DistanceUnit.of(unit, short: mode.forType(type) != LoadMode.none);

  DistanceUnit distanceIn(WeightUnit unit) =>
      distanceUnit ?? usualDistance(unit);

  /// Drops what the type and the equipment don't offer.
  ExerciseDraft fitted(CustomEquipment? own) => ExerciseDraft._(
    group: group,
    secondary: secondary,
    type: type,
    mode: mode.forType(type),
    equipment: equipment,
    // The equipment may have been deleted while the editor was open.
    customId: own?.id,
    perSide: perSide && type != TrackingType.distance,
    pair: perDumbbell,
    takesPlates:
        takesPlates &&
        type == TrackingType.weights &&
        equipment == Equipment.machine,
    entry: asksEntry(own) ? entry : PlateEntry.total,
    distanceUnit: type == TrackingType.distance ? distanceUnit : null,
    entryOf: _entryOf,
  );

  ExerciseDraft copyWith({
    MuscleGroup? group,
    Set<MuscleGroup>? secondary,
    TrackingType? type,
    LoadMode? mode,
    bool? perSide,
    bool? pair,
    bool? takesPlates,
    PlateEntry? entry,
    DistanceUnit? Function()? distanceUnit,
  }) => ExerciseDraft._(
    group: group ?? this.group,
    // The main muscle doesn't help itself.
    secondary: (secondary ?? this.secondary).difference({group ?? this.group}),
    type: type ?? this.type,
    mode: mode ?? this.mode,
    equipment: equipment,
    customId: customId,
    perSide: perSide ?? this.perSide,
    pair: pair ?? this.pair,
    takesPlates: takesPlates ?? this.takesPlates,
    entry: entry ?? this.entry,
    distanceUnit: distanceUnit != null ? distanceUnit() : this.distanceUnit,
    entryOf: _entryOf,
  );

  /// With another equipment. What it doesn't offer is only dropped by
  /// [fitted], so a wrong tap can be taken back. Once there are weights
  /// ([hasWeights]), dumbbells don't make them a pair by themselves.
  ExerciseDraft withEquipment(
    Equipment equipment, {
    int? customId,
    bool hasWeights = false,
  }) => ExerciseDraft._(
    group: group,
    secondary: secondary,
    type: type,
    mode: mode,
    equipment: equipment,
    customId: customId,
    perSide: perSide,
    pair: pair ?? (hasWeights ? perDumbbell : null),
    takesPlates: takesPlates,
    entry: entry,
    distanceUnit: distanceUnit,
    entryOf: _entryOf,
  );

  /// The same movement with another [equipment], logged the way that is usual
  /// for it. Lunges still go one leg at a time, whatever is in the hands, but a
  /// row with both needn’t go one arm at a time. On a cable that isn’t due to
  /// the equipment.
  ExerciseDraft _doneWith(
    Equipment equipment, {
    required CustomEquipment? own,
    required bool helped,
  }) {
    final timed =
        type == TrackingType.duration || type == TrackingType.distance;
    final (newType, newMode) = switch (equipment) {
      Equipment.none =>
        type == TrackingType.weights
            ? (TrackingType.bodyweight, LoadMode.none)
            : (type, mode),
      Equipment.band || Equipment.machine when helped => (
        TrackingType.bodyweight,
        LoadMode.assisted,
      ),
      Equipment.band || Equipment.machine when timed => (type, mode),
      // Only a bar is sure to be a weight.
      Equipment.other when timed && own?.barWeightKg == null => (type, mode),
      // It helps with a pull-up and makes a push-up harder.
      Equipment.band
          when type == TrackingType.bodyweight && mode != LoadMode.none =>
        (type, LoadMode.assisted),
      Equipment.band => (TrackingType.reps, LoadMode.none),
      _ when timed => (type, LoadMode.added),
      _ => (TrackingType.weights, LoadMode.none),
    };
    return ExerciseDraft(
      group: group,
      secondary: secondary,
      type: newType,
      mode: newMode,
      equipment: equipment,
      customId: own?.id,
      perSide: perSide && (pair != false || this.equipment == Equipment.cable),
      distanceUnit: newType == TrackingType.distance ? distanceUnit : null,
    );
  }

  /// With other muscles, or none yet.
  ExerciseDraft withMuscles(MuscleGroup? group, Set<MuscleGroup> secondary) =>
      ExerciseDraft._(
        group: group,
        secondary: secondary,
        type: type,
        mode: mode,
        equipment: equipment,
        customId: customId,
        perSide: perSide,
        pair: pair,
        takesPlates: takesPlates,
        entry: entry,
        distanceUnit: distanceUnit,
        entryOf: _entryOf,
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
      other.pair == pair &&
      other.takesPlates == takesPlates &&
      other.entry == entry &&
      other.distanceUnit == distanceUnit;

  @override
  int get hashCode => Object.hash(
    group,
    Object.hashAllUnordered(secondary),
    type,
    mode,
    equipment,
    customId,
    perSide,
    pair,
    takesPlates,
    entry,
    distanceUnit,
  );
}
