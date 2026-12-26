import '../data/database.dart';
import 'exercise_search.dart';

/// Common exercises the app knows by name, so nobody has to describe a bench
/// press. They are offered next to the user's own and only stored once picked,
/// see `ExerciseRepository.adopt`. Until then they have a negative id.
final List<Exercise> exerciseCatalog = [
  for (final (i, e) in _entries.indexed) e.copyWith(id: -1 - i),
];

extension CatalogExercise on Exercise {
  /// Only suggested by the app, not one of the user's exercises.
  bool get isSuggestion => id < 0;
}

/// The suggestions that are not among [own] (archived ones included) already.
List<Exercise> suggestedExercises(Iterable<Exercise> own) {
  final names = {for (final e in own) exerciseKey(e.name)};
  return [
    for (final e in exerciseCatalog)
      if (!names.contains(exerciseKey(e.name))) e,
  ];
}

Exercise _e(
  String name,
  MuscleGroup muscle,
  Equipment equipment, {
  List<MuscleGroup> also = const [],
  TrackingType type = TrackingType.weights,
  LoadMode load = LoadMode.none,
  bool perSide = false,
  bool pair = false,
  bool plates = false,
  PlateEntry entry = PlateEntry.total,
  DistanceUnit? unit,
}) => Exercise(
  id: 0,
  name: name,
  muscleGroup: muscle,
  trackingType: type,
  loadMode: load,
  isArchived: false,
  createdAt: DateTime(2000),
  equipment: equipment,
  perSide: perSide,
  perDumbbell: pair,
  secondaryMuscles: also,
  takesPlates: plates,
  plateEntry: entry,
  distanceUnit: unit,
);

const _chest = MuscleGroup.chest;
const _back = MuscleGroup.back;
const _shoulders = MuscleGroup.shoulders;
const _biceps = MuscleGroup.biceps;
const _triceps = MuscleGroup.triceps;
const _forearms = MuscleGroup.forearms;
const _core = MuscleGroup.core;
const _quads = MuscleGroup.quads;
const _hams = MuscleGroup.hamstrings;
const _glutes = MuscleGroup.glutes;
const _calves = MuscleGroup.calves;

const _fullBody = MuscleGroup.fullBody;
const _other = MuscleGroup.other;

const _none = Equipment.none;
const _barbell = Equipment.barbell;
const _szBar = Equipment.szBar;
const _dumbbell = Equipment.dumbbell;
const _machine = Equipment.machine;
const _cable = Equipment.cable;
const _band = Equipment.band;

const _bodyweight = TrackingType.bodyweight;
const _reps = TrackingType.reps;
const _time = TrackingType.duration;
const _distance = TrackingType.distance;
const _added = LoadMode.added;

final _entries = [
  _e('Bench press', _chest, _barbell, also: [_triceps, _shoulders]),
  _e('Incline bench press', _chest, _barbell, also: [_shoulders, _triceps]),
  _e(
    'Dumbbell bench press',
    _chest,
    _dumbbell,
    also: [_triceps, _shoulders],
    pair: true,
  ),
  _e(
    'Incline dumbbell press',
    _chest,
    _dumbbell,
    also: [_shoulders, _triceps],
    pair: true,
  ),
  _e('Dumbbell fly', _chest, _dumbbell, pair: true),
  _e('Cable fly', _chest, _cable, pair: true),
  _e('Pec deck', _chest, _machine),
  _e('Chest press', _chest, _machine, also: [_triceps, _shoulders]),
  _e('Push-up', _chest, _none, also: [_triceps, _core], type: _bodyweight),
  _e(
    'Dip',
    _chest,
    _none,
    also: [_triceps, _shoulders],
    type: _bodyweight,
    load: _added,
  ),
  _e(
    'Assisted dip',
    _chest,
    _machine,
    also: [_triceps, _shoulders],
    type: _bodyweight,
    load: LoadMode.assisted,
  ),

  _e('Deadlift', _back, _barbell, also: [_glutes, _hams]),
  _e('Pull-up', _back, _none, also: [_biceps], type: _bodyweight, load: _added),
  _e('Chin-up', _back, _none, also: [_biceps], type: _bodyweight, load: _added),
  _e(
    'Assisted pull-up',
    _back,
    _machine,
    also: [_biceps],
    type: _bodyweight,
    load: LoadMode.assisted,
  ),
  _e('Lat pulldown', _back, _cable, also: [_biceps]),
  _e('Straight-arm pulldown', _back, _cable),
  _e('Barbell row', _back, _barbell, also: [_biceps]),
  _e('Dumbbell row', _back, _dumbbell, also: [_biceps], perSide: true),
  _e('Seated cable row', _back, _cable, also: [_biceps]),
  _e('Machine row', _back, _machine, also: [_biceps]),
  _e(
    'T-bar row',
    _back,
    _machine,
    also: [_biceps],
    plates: true,
    entry: PlateEntry.oneEnd,
  ),
  _e(
    'Back extension',
    _back,
    _none,
    also: [_glutes, _hams],
    type: _bodyweight,
    load: _added,
  ),
  _e('Dumbbell shrug', _back, _dumbbell, also: [_forearms], pair: true),

  _e('Overhead press', _shoulders, _barbell, also: [_triceps]),
  _e(
    'Dumbbell shoulder press',
    _shoulders,
    _dumbbell,
    also: [_triceps],
    pair: true,
  ),
  _e(
    'Landmine press',
    _shoulders,
    _barbell,
    also: [_chest, _triceps],
    perSide: true,
    entry: PlateEntry.oneEnd,
  ),
  _e('Machine shoulder press', _shoulders, _machine, also: [_triceps]),
  _e('Lateral raise', _shoulders, _dumbbell, pair: true),
  _e('Cable lateral raise', _shoulders, _cable, perSide: true),
  _e('Reverse fly', _shoulders, _dumbbell, also: [_back], pair: true),
  _e('Reverse pec deck', _shoulders, _machine, also: [_back]),
  _e('Face pull', _shoulders, _cable, also: [_back]),
  _e('Band pull-apart', _shoulders, _band, also: [_back], type: _reps),

  _e('Dumbbell curl', _biceps, _dumbbell, also: [_forearms], pair: true),
  _e('Incline dumbbell curl', _biceps, _dumbbell, pair: true),
  _e('Hammer curl', _biceps, _dumbbell, also: [_forearms], pair: true),
  _e('Barbell curl', _biceps, _barbell, also: [_forearms]),
  _e('EZ bar curl', _biceps, _szBar, also: [_forearms]),
  _e('Preacher curl', _biceps, _szBar),
  _e('Cable curl', _biceps, _cable),

  _e('Triceps pushdown', _triceps, _cable),
  _e('Overhead triceps extension', _triceps, _cable),
  _e('Skull crusher', _triceps, _szBar),
  _e('Close-grip bench press', _triceps, _barbell, also: [_chest, _shoulders]),

  _e('Wrist curl', _forearms, _dumbbell, pair: true),
  _e('Dead hang', _forearms, _none, also: [_back], type: _time),
  _e(
    'Farmer’s carry',
    _forearms,
    _dumbbell,
    also: [_core],
    type: _distance,
    load: _added,
    pair: true,
  ),

  _e('Plank', _core, _none, type: _time),
  _e('Side plank', _core, _none, type: _time, perSide: true),
  _e('Crunch', _core, _none, type: _reps),
  _e('Sit-up', _core, _none, type: _reps),
  _e('Cable crunch', _core, _cable),
  _e('Pallof press', _core, _cable, perSide: true),
  _e('Hanging leg raise', _core, _none, type: _reps),
  _e('Ab wheel rollout', _core, _none, type: _reps),

  _e('Back squat', _quads, _barbell, also: [_glutes, _hams]),
  _e('Front squat', _quads, _barbell, also: [_glutes, _core]),
  _e('Goblet squat', _quads, _dumbbell, also: [_glutes]),
  _e('Hack squat', _quads, _machine, also: [_glutes], plates: true),
  _e('Leg press', _quads, _machine, also: [_glutes, _hams], plates: true),
  _e('Leg extension', _quads, _machine),
  _e(
    'Bulgarian split squat',
    _quads,
    _dumbbell,
    also: [_glutes],
    perSide: true,
    pair: true,
  ),
  _e('Wall sit', _quads, _none, also: [_glutes], type: _time),
  _e(
    'Sled push',
    _quads,
    _none,
    also: [_glutes, _calves],
    type: _distance,
    load: _added,
  ),
  _e(
    'Dumbbell lunge',
    _quads,
    _dumbbell,
    also: [_glutes, _hams],
    perSide: true,
    pair: true,
  ),

  _e('Romanian deadlift', _hams, _barbell, also: [_glutes, _back]),
  _e('Lying leg curl', _hams, _machine),
  _e('Seated leg curl', _hams, _machine),

  _e('Hip thrust', _glutes, _barbell, also: [_hams]),
  _e('Hip abduction', _glutes, _machine),
  _e('Cable kickback', _glutes, _cable, perSide: true),
  _e('Kettlebell swing', _glutes, Equipment.kettlebell, also: [_hams, _back]),

  _e('Standing calf raise', _calves, _machine),
  _e('Seated calf raise', _calves, _machine, plates: true),

  _e('Power clean', _fullBody, _barbell),
  _e('Burpee', _fullBody, _none, type: _reps),
  // Rowers count metres everywhere.
  _e(
    'Rowing machine',
    _fullBody,
    _machine,
    type: _distance,
    unit: DistanceUnit.m,
  ),
  _e('Running', _other, _none, type: _distance),
  _e('Cycling', _other, _none, type: _distance),
  _e('Stair climber', _other, _none, type: _time),
];
