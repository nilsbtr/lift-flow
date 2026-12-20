enum MuscleGroup {
  chest('Chest'),
  back('Back'),
  shoulders('Shoulders'),
  biceps('Biceps'),
  triceps('Triceps'),
  forearms('Forearms'),
  arms('Arms'),
  core('Core'),
  quads('Quads'),
  hamstrings('Hamstrings'),
  glutes('Glutes'),
  calves('Calves'),
  legs('Legs'),
  fullBody('Full body'),
  other('Other');

  const MuscleGroup(this.label);
  final String label;

  /// Generic groups from before the split into single muscles. Kept so old
  /// data and backups stay valid, but not offered for new exercises.
  bool get isLegacy => this == arms || this == legs;

  /// Groups a picker offers.
  static const selectable = [
    chest,
    back,
    shoulders,
    biceps,
    triceps,
    forearms,
    core,
    quads,
    hamstrings,
    glutes,
    calves,
    fullBody,
    other,
  ];

  /// [selectable] plus the legacy groups in [current], in display order.
  static List<MuscleGroup> selectableWith(Iterable<MuscleGroup> current) => [
    for (final g in values)
      if (!g.isLegacy || current.contains(g)) g,
  ];
}

enum Equipment {
  none('None'),
  barbell('Barbell'),
  szBar('SZ bar'),
  dumbbell('Dumbbell'),
  machine('Machine'),
  cable('Cable'),
  kettlebell('Kettlebell'),

  /// Equipment the user added (`Exercises.customEquipmentId`), or nothing in
  /// particular once that is deleted.
  other('Other');

  const Equipment(this.label);
  final String label;

  /// Loaded with plates on a bar whose weight is in the settings.
  bool get isBar => this == barbell || this == szBar;
}

/// What the entered load of a plate-loaded exercise counts.
enum PlateEntry {
  /// The bar and the plates of both sides.
  total,

  /// The plates on one side, without the bar. Volume counts them twice.
  oneSide,

  /// Loaded at one end only: the plates there, without the bar.
  oneEnd,
}

enum TrackingType {
  weights('Weights'),
  bodyweight('Bodyweight'),

  /// Sets record a time: planks, holds, carries for time.
  duration('Time'),

  /// Sets record a distance and, if wanted, a time: runs, rows, carries.
  distance('Distance');

  const TrackingType(this.label);
  final String label;

  /// Whether sets count reps. The others record a time or a distance instead.
  bool get hasReps => this == weights || this == bodyweight;
}

/// How the load column works for every type but weights, which ignore it.
/// Time and distance exercises use `none` and `added` only.
///
/// Loads are stored signed: `added` >= 0, `assisted` <= 0, `none` is null.
enum LoadMode {
  none('Bodyweight only'),
  added('Extra weight'),
  assisted('Assisted');

  const LoadMode(this.label);
  final String label;

  /// This mode as [type] can have it.
  LoadMode forType(TrackingType type) => switch (type) {
    TrackingType.weights => none,
    TrackingType.bodyweight => this,
    TrackingType.duration ||
    TrackingType.distance => this == assisted ? none : this,
  };
}

enum SetType {
  normal('Normal', ''),
  warmup('Warm-up', 'W'),
  drop('Drop set', 'D'),
  failure('Failure', 'F'),
  amrap('AMRAP', 'A');

  const SetType(this.label, this.letter);
  final String label;

  /// Short marker for the set. Empty for [normal].
  final String letter;

  /// Warm-ups are the only sets left out of totals, facts and records.
  bool get isWarmup => this == warmup;
}

/// How set effort is entered and shown. It is stored as RPE either way;
/// RIR is 10 − RPE.
/// How the exercise list in Gym is split into sections.
enum ExerciseGrouping {
  muscle('Muscle group'),
  equipment('Equipment'),
  type('Type'),
  none('None');

  const ExerciseGrouping(this.label);
  final String label;
}

/// The order within a section of the exercise list in Gym.
enum ExerciseSort {
  name('Name'),
  recent('Last logged'),
  frequent('Most logged');

  const ExerciseSort(this.label);
  final String label;
}

enum EffortMode {
  off('Off'),
  rpe('RPE'),
  rir('RIR');

  const EffortMode(this.label);
  final String label;
}

enum WeightUnit {
  kg('kg'),
  lb('lb');

  const WeightUnit(this.label);
  final String label;
}

enum ThemePref {
  system('System'),
  light('Light'),
  dark('Dark');

  const ThemePref(this.label);
  final String label;
}
