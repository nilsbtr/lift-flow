import 'package:flutter/foundation.dart';

import '../data/database.dart';
import 'exercise_catalog.dart';
import 'exercise_search.dart';

/// What the name of an exercise gives away. The setup skips what it says and
/// marks what is only likely.
@immutable
class ExerciseGuess {
  const ExerciseGuess({
    this.like,
    this.exact = false,
    this.equipment,
    this.mode,
    this.oneArm = false,
    this.oneLeg = false,
    this.oneEnd = false,
    this.plateLoaded = false,
  });

  /// The exercise of the catalogue it sounds like.
  final Exercise? like;

  /// Whether that is its very name.
  final bool exact;

  /// Named in the name, as in “Cable curl”.
  final Equipment? equipment;

  /// From “weighted” or “assisted”.
  final LoadMode? mode;

  /// One arm or leg at a time, from “single-arm” or “alternating”.
  final bool oneArm;
  final bool oneLeg;

  /// A bar loaded on one end, from “landmine”.
  final bool oneEnd;

  /// A machine for plates, from “plate-loaded”.
  final bool plateLoaded;

  bool get oneSide => oneArm || oneLeg;

  bool get isEmpty =>
      like == null &&
      equipment == null &&
      mode == null &&
      !oneSide &&
      !oneEnd &&
      !plateLoaded;
}

const _equipment = {
  'dumbbell': Equipment.dumbbell,
  'db': Equipment.dumbbell,
  'barbell': Equipment.barbell,
  'bb': Equipment.barbell,
  'landmine': Equipment.barbell,
  'ez': Equipment.szBar,
  'kettlebell': Equipment.kettlebell,
  'kb': Equipment.kettlebell,
  'cable': Equipment.cable,
  'machine': Equipment.machine,
  'smith': Equipment.machine,
  'band': Equipment.band,
  'banded': Equipment.band,
  'bodyweight': Equipment.none,
  'bw': Equipment.none,
};

/// What people call the exercises of the catalogue, and what counts the same
/// way and works the same muscles.
const _aliases = {
  'bench': 'Bench press',
  'floor press': 'Bench press',
  'butterfly': 'Pec deck',
  'military press': 'Overhead press',
  'push press': 'Overhead press',
  'arnold press': 'Dumbbell shoulder press',
  'ohp': 'Overhead press',
  'front raise': 'Lateral raise',
  'side raise': 'Lateral raise',
  'upright row': 'Lateral raise',
  'rear delt': 'Reverse fly',
  'pulldown': 'Lat pulldown',
  'pullover': 'Straight-arm pulldown',
  'hyperextension': 'Back extension',
  'pushdown': 'Triceps pushdown',
  'pressdown': 'Triceps pushdown',
  'tricep': 'Triceps pushdown',
  'tricep extension': 'Overhead triceps extension',
  'french press': 'Skull crusher',
  'bicep': 'Dumbbell curl',
  'squat': 'Back squat',
  'split squat': 'Bulgarian split squat',
  'step up': 'Dumbbell lunge',
  'leg curl': 'Lying leg curl',
  'hamstring curl': 'Lying leg curl',
  'nordic curl': 'Lying leg curl',
  'rdl': 'Romanian deadlift',
  'stiff leg': 'Romanian deadlift',
  'good morning': 'Romanian deadlift',
  'glute bridge': 'Hip thrust',
  'abduction': 'Hip abduction',
  'abductor': 'Hip abduction',
  'calf raise': 'Standing calf raise',
  'swing': 'Kettlebell swing',
  'carry': 'Farmer’s carry',
  'farmer': 'Farmer’s carry',
  'suitcase': 'Farmer’s carry',
  'hang': 'Dead hang',
  'hollow hold': 'Plank',
  'curl up': 'Crunch',
  'russian twist': 'Crunch',
  'leg raise': 'Hanging leg raise',
  'knee raise': 'Hanging leg raise',
  'clean': 'Power clean',
  'snatch': 'Power clean',
  'thruster': 'Power clean',
  'run': 'Running',
  'jog': 'Running',
  'jogging': 'Running',
  'treadmill': 'Running',
  'sprint': 'Running',
  'bike': 'Cycling',
  'biking': 'Cycling',
  'rower': 'Rowing machine',
  'stair': 'Stair climber',
  'stepper': 'Stair climber',
  'elliptical': 'Stair climber',
  'cross trainer': 'Stair climber',
  'battle rope': 'Stair climber',
  'jump rope': 'Stair climber',
  'sled': 'Sled push',
  'prowler': 'Sled push',
};

/// German names and parts of names, which are often one word: “Kurzhantel-
/// bankdrücken”. Longer ones first where one is part of the other.
const _german = {
  'kurzhantel': 'dumbbell',
  'langhantel': 'barbell',
  'kabelzug': 'cable',
  'kabel': 'cable',
  'maschine': 'machine',
  'einarmig': 'single arm',
  'einbeinig': 'single leg',
  'schrägbankdrücken': 'incline bench press',
  'schrägbank': 'incline bench press',
  'bankdrücken': 'bench press',
  'schulterdrücken': 'shoulder press',
  'seitheben': 'lateral raise',
  'frontheben': 'front raise',
  'schulterheben': 'shrug',
  'liegestütz': 'push up',
  'klimmzug': 'pull up',
  'klimmzüge': 'pull up',
  'kreuzheben': 'deadlift',
  'latziehen': 'lat pulldown',
  'latzug': 'lat pulldown',
  'rudergerät': 'rower',
  'rudern': 'row',
  'bizeps': 'bicep',
  'trizeps': 'tricep',
  'kniebeuge': 'squat',
  'beinpresse': 'leg press',
  'beinstrecker': 'leg extension',
  'beinbeuger': 'leg curl',
  'ausfallschritt': 'lunge',
  'wadenheben': 'calf raise',
  'hüftheben': 'hip thrust',
  'unterarmstütz': 'plank',
  'seitstütz': 'side plank',
  'bauchpresse': 'crunch',
  'laufband': 'treadmill',
  'laufen': 'running',
  'radfahren': 'cycling',
};

const _one = {'single', 'one', '1'};
const _arms = {'arm', 'armed', 'hand', 'handed'};
const _legs = {'leg', 'legged'};

typedef _Pattern = ({List<String> words, Exercise exercise});

/// The words that tell each exercise of the catalogue apart, without its
/// equipment, and those of [_aliases].
final List<_Pattern> _patterns = () {
  final byName = {for (final e in exerciseCatalog) e.name: e};
  return [
    for (final e in exerciseCatalog)
      if ([
            for (final w in exerciseWords(e.name))
              if (w == 'landmine' ||
                  !_equipment.containsKey(w) &&
                      !(w == 'bar' && e.equipment.isBar))
                w,
          ]
          case final words when words.isNotEmpty)
        (words: words, exercise: e),
    for (final MapEntry(:key, :value) in _aliases.entries)
      (words: exerciseWords(key), exercise: byName[value]!),
  ];
}();

ExerciseGuess guessExercise(String name) {
  var text = name.toLowerCase();
  for (final MapEntry(:key, :value) in _german.entries) {
    text = text.replaceAll(key, ' $value ');
  }
  final words = exerciseWords(text);
  if (words.isEmpty) return const ExerciseGuess();
  final equipment = [for (final w in words) ?_equipment[w]].firstOrNull;

  // Where a pattern ends in the name, also written in one word (“pushup”) or
  // in two (“pull down”).
  int? end(List<String> pattern) {
    final joined = pattern.join();
    var last = -1;
    for (final (i, w) in words.indexed) {
      if (w == joined || i > 0 && words[i - 1] + w == joined) return i;
    }
    for (final p in pattern) {
      final i = words.indexOf(p);
      if (i < 0) return null;
      if (i > last) last = i;
    }
    return last;
  }

  // The most words win, then the right equipment. What comes last is the
  // exercise: “Leg press calf raise”.
  Exercise? like;
  var best = (0, 0, 0);
  for (final p in _patterns) {
    final at = end(p.words);
    if (at == null) continue;
    final fits = p.exercise.equipment == equipment ? 1 : 0;
    final score = (p.words.length, at, fits);
    if (score.$1 > best.$1 ||
        score.$1 == best.$1 &&
            (score.$2 > best.$2 || score.$2 == best.$2 && score.$3 > best.$3) ||
        like == null) {
      like = p.exercise;
      best = score;
    }
  }

  bool one(Set<String> limbs) => [
    for (var i = 1; i < words.length; i++)
      _one.contains(words[i - 1]) && limbs.contains(words[i]),
  ].contains(true);

  return ExerciseGuess(
    like: like,
    exact: like != null && words.join() == exerciseKey(like.name),
    equipment: equipment,
    mode: words.contains('weighted')
        ? LoadMode.added
        : words.contains('assisted')
        ? LoadMode.assisted
        : null,
    // Lunges alternate the legs.
    oneArm:
        one(_arms) ||
        words.contains('alternating') && !(like?.perSide ?? false),
    oneLeg: one(_legs),
    oneEnd: words.contains('landmine'),
    plateLoaded: words.contains('plate') && words.contains('loaded'),
  );
}
