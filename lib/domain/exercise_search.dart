import 'dart:math' as math;

import '../data/database.dart';
import 'equipment.dart';

/// How often and how recently an exercise was logged in finished workouts.
class ExerciseUsage {
  const ExerciseUsage(this.count, this.lastUsed);
  final int count;
  final DateTime lastUsed;

  /// Sessions weighted by age; halves every 30 days.
  double score(DateTime now) =>
      count *
      math.pow(0.5, now.difference(lastUsed).inHours / 24 / 30).toDouble();
}

/// Exercises shown ahead of the A–Z list when there is no search.
const kRecentExercises = 8;

typedef RankedExercises = ({List<Exercise> exercises, int recent});

// Query words that stand for other words. Every group must match.
const _abbreviations = <String, List<List<String>>>{
  'db': [
    ['dumbbell'],
  ],
  'bb': [
    ['barbell'],
  ],
  'kb': [
    ['kettlebell'],
  ],
  'bw': [
    ['bodyweight', 'bw'],
  ],
  'ohp': [
    ['overhead', 'military', 'shoulder'],
    ['press'],
  ],
  'rdl': [
    ['romanian', 'rdl'],
    ['deadlift', 'rdl'],
  ],
  'sldl': [
    ['stiff', 'sldl'],
    ['deadlift', 'sldl'],
  ],
  'dl': [
    ['deadlift', 'dl'],
  ],
  'bp': [
    ['bench'],
    ['press'],
  ],
  'cgbp': [
    ['close'],
    ['bench'],
    ['press'],
  ],
};

final _separators = RegExp(r'[^\p{L}\p{N}]+', unicode: true);

/// The words of a name in a common form: lower case and singular.
List<String> exerciseWords(String s) => [
  for (final t in s.toLowerCase().split(_separators))
    // The EZ bar is an SZ bar in German.
    if (t.isNotEmpty) t == 'sz' ? 'ez' : _singular(t),
];

/// [name] without what people write differently: “Push-ups” and “Pushup” are
/// the same exercise.
String exerciseKey(String name) => exerciseWords(name).join();

String _singular(String t) =>
    t.length > 2 && t.endsWith('s') && !t.endsWith('ss')
    ? t.substring(0, t.length - 1)
    : t;

/// Match quality of [query] against [e], or null when it doesn't match. The
/// query is split into words that may come in any order and match the start of
/// a word in the name, equipment or muscle group. Common abbreviations such as
/// "db" or "ohp" are expanded. Name matches score higher than the rest.
double? matchScore(
  Exercise e,
  String query, {
  CustomEquipmentById custom = const {},
}) {
  final words = exerciseWords(query);
  if (words.isEmpty) return 0;
  final name = exerciseWords(e.name);
  final other = [
    ...exerciseWords(equipmentLabel(e, custom)),
    if (e.trackingType == TrackingType.bodyweight) 'bodyweight',
    if (e.trackingType == TrackingType.reps) 'reps',
    if (e.trackingType == TrackingType.duration) 'time',
    if (e.trackingType == TrackingType.distance) 'distance',
    ...exerciseWords(e.muscleGroup.label),
    for (final g in e.secondaryMuscles) ...exerciseWords(g.label),
  ];
  var score = 0.0;
  for (final w in words) {
    for (final group
        in _abbreviations[w] ??
            [
              [w],
            ]) {
      var best = 0.0;
      for (final alt in group) {
        for (var i = 0; i < name.length; i++) {
          if (name[i] == alt) {
            best = math.max(best, 3);
            // Joined, so “pushup” finds “Push-up”.
          } else if (name.skip(i).join().startsWith(alt)) {
            best = math.max(best, 2);
          }
        }
        for (final o in other) {
          if (o.startsWith(alt)) best = math.max(best, 1);
        }
      }
      if (best == 0) return null;
      score += best;
    }
  }
  if (exerciseWords(e.name).join(' ').startsWith(words.join(' '))) score += 1;
  return score;
}

typedef ExerciseSection = ({String? title, List<Exercise> exercises});

/// Splits [all] into titled sections, each in the order of [sort]. Without a
/// grouping there is one section without a title. Exercises that were never
/// logged come last, A–Z, when sorting by use.
List<ExerciseSection> exerciseSections(
  List<Exercise> all, {
  ExerciseGrouping grouping = ExerciseGrouping.muscle,
  ExerciseSort sort = ExerciseSort.name,
  Map<int, ExerciseUsage> usage = const {},
  CustomEquipmentById custom = const {},
}) {
  int used(Exercise e) => switch ((sort, usage[e.id])) {
    (ExerciseSort.name, _) || (_, null) => 0,
    (ExerciseSort.recent, final u?) => u.lastUsed.millisecondsSinceEpoch,
    (ExerciseSort.frequent, final u?) => u.count,
  };
  final sorted = [...all]
    ..sort((a, b) {
      final u = used(b).compareTo(used(a));
      return u != 0 ? u : _byName(a, b);
    });
  if (grouping == ExerciseGrouping.none) {
    return [if (sorted.isNotEmpty) (title: null, exercises: sorted)];
  }

  // Own equipment goes between the built-in kinds and what has none.
  (int, String) key(Exercise e) => switch (grouping) {
    ExerciseGrouping.muscle => (e.muscleGroup.index, e.muscleGroup.label),
    ExerciseGrouping.type => (e.trackingType.index, e.trackingType.label),
    _ when e.equipment == Equipment.none => (1002, 'No equipment'),
    _ when custom.containsKey(e.customEquipmentId) => (
      1000,
      equipmentLabel(e, custom),
    ),
    _ when e.equipment == Equipment.other => (1001, e.equipment.label),
    _ => (e.equipment.index, e.equipment.label),
  };
  final groups = <(int, String), List<Exercise>>{};
  for (final e in sorted) {
    (groups[key(e)] ??= []).add(e);
  }
  final keys = groups.keys.toList()
    ..sort((a, b) {
      final c = a.$1.compareTo(b.$1);
      return c != 0 ? c : a.$2.toLowerCase().compareTo(b.$2.toLowerCase());
    });
  return [for (final k in keys) (title: k.$2, exercises: groups[k]!)];
}

int _byName(Exercise a, Exercise b) =>
    a.name.toLowerCase().compareTo(b.name.toLowerCase());

/// Orders [all] for the picker. [group] limits the list to one primary muscle
/// group. With a [query], matches come best first, then by [usage]. Without
/// one, the most used and most recent exercises lead, followed by A–Z.
/// `recent` counts the leading exercises of that first block.
RankedExercises rankExercises(
  List<Exercise> all, {
  String query = '',
  MuscleGroup? group,
  Map<int, ExerciseUsage> usage = const {},
  CustomEquipmentById custom = const {},
  DateTime? now,
}) {
  final t = now ?? DateTime.now();
  double used(Exercise e) => usage[e.id]?.score(t) ?? 0;
  final pool = [
    for (final e in all)
      if (group == null || e.muscleGroup == group) e,
  ];

  if (exerciseWords(query).isNotEmpty) {
    final scored = <(Exercise, double)>[
      for (final e in pool)
        if (matchScore(e, query, custom: custom) case final s?) (e, s),
    ];
    scored.sort((a, b) {
      final c = b.$2.compareTo(a.$2);
      if (c != 0) return c;
      final u = used(b.$1).compareTo(used(a.$1));
      return u != 0 ? u : _byName(a.$1, b.$1);
    });
    return (exercises: [for (final s in scored) s.$1], recent: 0);
  }

  final top =
      [
        for (final e in pool)
          if (usage.containsKey(e.id)) e,
      ]..sort((a, b) {
        final u = used(b).compareTo(used(a));
        return u != 0 ? u : _byName(a, b);
      });
  final lead = top.take(kRecentExercises).toList();
  final rest = [
    for (final e in pool)
      if (!lead.contains(e)) e,
  ]..sort(_byName);
  return (exercises: [...lead, ...rest], recent: lead.length);
}

/// The rows of a ranked list: its exercises, with a heading above the recent
/// ones and above the rest when there are both.
List<Object> rankedRows(RankedExercises ranked) => [
  for (final (i, e) in ranked.exercises.indexed) ...[
    if (ranked.recent > 0 && i == 0) 'Recent',
    if (ranked.recent > 0 && i == ranked.recent) 'All exercises',
    e,
  ],
];
