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
  szBar('EZ bar'),
  dumbbell('Dumbbell'),
  machine('Machine'),
  cable('Cable'),
  kettlebell('Kettlebell'),
  band('Band'),

  /// Equipment the user added (`Exercises.customEquipmentId`), or nothing in
  /// particular once that is deleted.
  other('Other');

  const Equipment(this.label);
  final String label;

  /// Loaded with plates on a bar whose weight is in the settings.
  bool get isBar => this == barbell || this == szBar;

  /// Often used two at a time, with the weight of one entered
  /// (`Exercises.perDumbbell`).
  bool get comesInPairs =>
      this == dumbbell || this == kettlebell || this == cable;
}

/// What the entered load of a plate-loaded exercise counts.
enum PlateEntry {
  /// The bar and the plates of both sides.
  total('Total'),

  /// The plates on one side, without the bar. Volume counts them twice.
  oneSide('Per side'),

  /// Loaded at one end only: the plates there, without the bar.
  oneEnd('One end');

  const PlateEntry(this.label);
  final String label;
}

enum TrackingType {
  weights('Weights'),
  bodyweight('Bodyweight'),

  /// Sets record reps and nothing else: bands, mobility, crunches. Unlike
  /// [bodyweight] they have no load, so no volume and no rep maxes either.
  reps('Reps only'),

  /// Sets record a time: planks, holds, carries for time.
  duration('Time'),

  /// Sets record a distance and, if wanted, a time: runs, rows, carries.
  distance('Distance');

  const TrackingType(this.label);
  final String label;

  /// Whether sets count reps. The others record a time or a distance instead.
  bool get hasReps => this == weights || this == bodyweight || this == reps;

  /// Whether a load can come on top, see [LoadMode].
  bool get hasLoadMode => this != weights && this != reps;
}

/// Distances are stored in metres and shown in one of these.
enum DistanceUnit {
  km('km', 'Kilometers', 1000, 1000, '/km'),
  m('m', 'Meters', 1, 100, '/100 m'),
  mi('mi', 'Miles', 1609.344, 1609.344, '/mi'),
  yd('yd', 'Yards', 0.9144, 91.44, '/100 yd');

  const DistanceUnit(
    this.label,
    this.title,
    this.metres,
    this.paceMetres,
    this.paceLabel,
  );
  final String label;
  final String title;

  /// Metres in one unit.
  final double metres;

  /// The distance a pace is given over, in metres.
  final double paceMetres;
  final String paceLabel;

  bool get isImperial => this == yd || this == mi;

  /// "km/h" or "mph".
  String get speedLabel => isImperial ? 'mph' : 'km/h';

  /// kg means metric and lb imperial. [short] distances are in m or yd.
  static DistanceUnit of(WeightUnit unit, {bool short = false}) =>
      switch ((unit, short)) {
        (WeightUnit.kg, false) => km,
        (WeightUnit.kg, true) => m,
        (WeightUnit.lb, false) => mi,
        (WeightUnit.lb, true) => yd,
      };
}

/// How the load column works for the types that can have a load on top
/// ([TrackingType.hasLoadMode]). Time and distance exercises use `none` and
/// `added` only.
///
/// Loads are stored signed: `added` >= 0, `assisted` <= 0, `none` is null.
enum LoadMode {
  none('Unweighted'),
  added('Weighted'),
  assisted('Assisted');

  const LoadMode(this.label);
  final String label;

  /// This mode as [type] can have it.
  LoadMode forType(TrackingType type) => switch (type) {
    TrackingType.weights || TrackingType.reps => none,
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

/// How set effort is entered and shown. It is stored as RPE either way;
/// RIR is 10 − RPE.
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
