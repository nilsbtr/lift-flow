import '../data/enums.dart';

// Checked in order, so "wrist curl" and "leg curl" win over "curl" and
// "glute ham raise" over "glute".
const _arms = [
  (MuscleGroup.forearms, ['forearm', 'wrist']),
  (
    MuscleGroup.triceps,
    ['tricep', 'pushdown', 'push down', 'pressdown', 'skull crusher', 'kickback'],
  ),
  (MuscleGroup.biceps, ['bicep', 'curl']),
];

const _legs = [
  (MuscleGroup.calves, ['calf', 'calves']),
  (
    MuscleGroup.hamstrings,
    [
      'hamstring',
      'leg curl',
      'glute ham',
      'romanian',
      'rdl',
      'stiff leg',
      'nordic',
    ],
  ),
  (MuscleGroup.glutes, ['glute', 'hip thrust']),
  (
    MuscleGroup.quads,
    ['quad', 'squat', 'leg press', 'leg extension', 'lunge'],
  ),
];

/// Moves an exercise filed under a legacy group ([MuscleGroup.arms],
/// [MuscleGroup.legs]) to a single muscle when its name makes that clear.
/// Anything else keeps [group].
MuscleGroup refineMuscleGroup(String name, MuscleGroup group) {
  final table = switch (group) {
    MuscleGroup.arms => _arms,
    MuscleGroup.legs => _legs,
    _ => null,
  };
  if (table == null) return group;
  final n = ' ${name.toLowerCase().replaceAll(RegExp('[^a-z]+'), ' ')} ';
  for (final (to, keywords) in table) {
    // Keywords match from a word start: "rdl", not "hurdle".
    if (keywords.any((k) => n.contains(' $k'))) return to;
  }
  return group;
}

/// Every group by body region, in the order a picker shows them.
const muscleRegions = [
  (
    'Torso',
    [
      MuscleGroup.chest,
      MuscleGroup.back,
      MuscleGroup.shoulders,
      MuscleGroup.core,
    ],
  ),
  (
    'Arms',
    [
      MuscleGroup.biceps,
      MuscleGroup.triceps,
      MuscleGroup.forearms,
      MuscleGroup.arms,
    ],
  ),
  (
    'Legs',
    [
      MuscleGroup.quads,
      MuscleGroup.hamstrings,
      MuscleGroup.glutes,
      MuscleGroup.calves,
      MuscleGroup.legs,
    ],
  ),
  ('General', [MuscleGroup.fullBody, MuscleGroup.other]),
];

/// What a group covers, in plain words.
String muscleHint(MuscleGroup g) => switch (g) {
  MuscleGroup.chest => 'Pecs',
  MuscleGroup.back => 'Lats, traps, rhomboids, lower back',
  MuscleGroup.shoulders => 'Front, side and rear delts',
  MuscleGroup.core => 'Abs and obliques',
  MuscleGroup.biceps => 'Front of the upper arm',
  MuscleGroup.triceps => 'Back of the upper arm',
  MuscleGroup.forearms => 'Wrists and grip',
  MuscleGroup.quads => 'Front of the thigh',
  MuscleGroup.hamstrings => 'Back of the thigh',
  MuscleGroup.glutes => 'Hips and buttocks',
  MuscleGroup.calves => 'Lower leg',
  MuscleGroup.arms || MuscleGroup.legs => 'Older group for several muscles',
  MuscleGroup.fullBody => 'E.g. cleans, burpees, thrusters',
  MuscleGroup.other => 'E.g. cardio, mobility, neck, inner thigh',
};
