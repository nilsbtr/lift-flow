import 'package:collection/collection.dart';

import '../../data/database.dart';
import '../../domain/equipment.dart';
import '../../domain/exercise_guess.dart';
import '../../domain/exercise_search.dart';
import '../../widgets/drawing.dart';
import 'exercise_draft.dart';

/// What an exercise is done with, as the setup asks for it: an [Equipment]
/// together with what usually comes along.
enum Kit {
  barbell('Barbell', AppDrawing.barbell, Equipment.barbell),
  dumbbell('Dumbbell', AppDrawing.dumbbell, Equipment.dumbbell),
  machine('Machine', AppDrawing.machine, Equipment.machine),
  cable('Cable', AppDrawing.cable, Equipment.cable),
  plates('Plate machine', AppDrawing.plateMachine, Equipment.machine),
  kettlebell('Kettlebell', AppDrawing.kettlebell, Equipment.kettlebell),
  bodyweight('Bodyweight', AppDrawing.body, Equipment.none),
  cardio('Cardio', AppDrawing.run, Equipment.none),
  szBar('EZ bar', AppDrawing.ezBar, Equipment.szBar),
  band('Band', AppDrawing.band, Equipment.band),

  /// A weight of no particular kind, or equipment the user added.
  other('Other weight', AppDrawing.weight, Equipment.other);

  const Kit(this.label, this.drawing, this.equipment);
  final String label;
  final AppDrawing drawing;
  final Equipment equipment;

  /// Whether a new exercise has to say how it goes, because the numbers could
  /// stand for different things.
  bool get asksHow => switch (this) {
    dumbbell || kettlebell || cable || bodyweight || cardio || band => true,
    _ => false,
  };
}

/// An answer with a picture and what the exercise becomes with it.
typedef SetupOption = ({
  AppDrawing drawing,
  String title,
  String? example,
  ExerciseDraft draft,
});

/// The picture of equipment the user added.
AppDrawing drawingOf(CustomEquipment own) =>
    own.barWeightKg != null ? AppDrawing.trapBar : AppDrawing.bag;

const _timed = {TrackingType.duration, TrackingType.distance};

extension ExerciseSetup on ExerciseDraft {
  LoadMode get _mode => mode.forType(type);

  Kit get kit => switch (equipment) {
    Equipment.barbell => Kit.barbell,
    Equipment.szBar => Kit.szBar,
    Equipment.dumbbell => Kit.dumbbell,
    Equipment.kettlebell => Kit.kettlebell,
    Equipment.cable => Kit.cable,
    Equipment.band => Kit.band,
    Equipment.machine => takesPlates ? Kit.plates : Kit.machine,
    Equipment.other => Kit.other,
    Equipment.none => switch (type) {
      TrackingType.weights => Kit.other,
      TrackingType.distance => Kit.cardio,
      // Cardio trains no muscle of the list.
      TrackingType.duration when group == MuscleGroup.other => Kit.cardio,
      _ => Kit.bodyweight,
    },
  };

  /// Whether it is cardio without a main muscle. Muscles can still help.
  bool get isPureCardio => kit == Kit.cardio && group == MuscleGroup.other;

  /// The muscle that stands for the exercise, if any.
  MuscleGroup? get shownMuscle =>
      isPureCardio ? secondarySorted.firstOrNull : group;

  /// With another kit, counting the way that is usual for it, or one that
  /// [allows] lets it. The same as before when there is none. [fresh] forgets
  /// what was said about the last one.
  ExerciseDraft withKit(
    Kit kit, {
    CustomEquipment? own,
    bool fresh = false,
    bool hasWeights = false,
    bool Function(ExerciseDraft)? allows,
  }) {
    final same = kit == this.kit && own?.id == customId;
    if (same) return this;
    final hold = type == TrackingType.duration && this.kit != Kit.cardio;
    final helps = type == TrackingType.bodyweight && mode == LoadMode.assisted;
    final loaded =
        type == TrackingType.weights ||
        _timed.contains(type) && _mode == LoadMode.added;
    final (newType, newMode) = switch (kit) {
      Kit.bodyweight when type != TrackingType.weights && !_isRun => (
        type,
        mode,
      ),
      Kit.bodyweight => (TrackingType.bodyweight, mode),
      Kit.cardio when _timed.contains(type) => (type, mode),
      Kit.cardio => (TrackingType.distance, LoadMode.none),
      Kit.band || Kit.machine when helps => (type, mode),
      Kit.band when hold => (type, mode),
      Kit.band => (TrackingType.reps, mode),
      // Rowers and stairs count without a weight.
      Kit.machine when _timed.contains(type) => (type, mode),
      _ when loaded => (type, mode),
      // Whoever takes a barbell to a hold logs its weight.
      _ when hold => (type, LoadMode.added),
      _ => (TrackingType.weights, mode),
    };
    final base = withEquipment(
      own != null ? Equipment.other : kit.equipment,
      customId: own?.id,
      hasWeights: hasWeights,
    ).copyWith(takesPlates: kit == Kit.plates);
    final next = [
      base.copyWith(type: newType, mode: newMode),
      if (kit != Kit.bodyweight && kit != Kit.cardio && _timed.contains(type))
        base.copyWith(mode: LoadMode.added),
      // Bands can have a weight.
      if (kit == Kit.band && type == TrackingType.weights) base,
    ].firstWhereOrNull((d) => allows == null || allows(d));
    if (next == null) return this;
    // Cardio on time is told from a hold by having no main muscle.
    if (kit == Kit.cardio && next.type == TrackingType.duration) {
      return next.withoutMain();
    }
    return fresh ? next.forgetWeight() : next;
  }

  /// With its main muscle among those that help.
  ExerciseDraft withoutMain() => withMuscles(
    MuscleGroup.other,
    {?group, ...secondary}.difference({MuscleGroup.other}),
  );

  bool get _isRun =>
      type == TrackingType.distance && equipment == Equipment.none;

  /// Whether both change what the numbers of the exercise stand for in the
  /// same way.
  bool sameAs(ExerciseDraft other, CustomEquipment? own) =>
      fitted(own) == other.fitted(own);

  // -------------------------------------------------------------- questions

  /// Whether a time or a distance with equipment can go without its weight.
  bool get _asksWeight =>
      _timed.contains(type) &&
      kit != Kit.bodyweight &&
      kit != Kit.cardio &&
      (kit != Kit.other || customId != null) &&
      !asksPair;

  String howQuestion(CustomEquipment? own) => switch (kit) {
    _ when asksEntry(own) => 'Which weight do you enter?',
    _ when _asksWeight => 'Is there a weight to log?',
    Kit.band => 'What does the band do?',
    Kit.machine => 'What does the weight do?',
    Kit.dumbbell || Kit.kettlebell || Kit.cable => switch (type) {
      TrackingType.duration => 'How do you hold it?',
      TrackingType.distance => 'How do you carry it?',
      TrackingType.weights => 'What does one rep look like?',
      _ => 'What do you log?',
    },
    _ => 'What do you log?',
  };

  /// What can be said about the weight with this kit. Empty when there is only
  /// one way.
  List<SetupOption> howOptions(CustomEquipment? own) => switch (kit) {
    _ when asksEntry(own) => _entryOptions(own),
    _ when _asksWeight => [
      _option(
        type == TrackingType.distance ? AppDrawing.run : AppDrawing.stairs,
        'No weight',
        null,
        mode: LoadMode.none,
      ),
      _option(AppDrawing.weight, 'With a weight', null, mode: LoadMode.added),
    ],
    Kit.band => [
      _option(
        AppDrawing.band,
        'It resists you',
        'Pull-apart, band curl',
        type: TrackingType.reps,
      ),
      _option(
        AppDrawing.bodyAssisted,
        'It helps you',
        'Assisted pull-up',
        type: TrackingType.bodyweight,
        mode: LoadMode.assisted,
      ),
      _option(
        AppDrawing.weight,
        'It has a weight',
        'Bands rated in kg or lb',
        type: TrackingType.weights,
      ),
    ],
    Kit.machine => [
      _option(
        AppDrawing.machine,
        'It resists you',
        'Leg extension, chest press',
        type: TrackingType.weights,
      ),
      _option(
        AppDrawing.bodyAssisted,
        'It helps you',
        'Assisted pull-up, assisted dip',
        type: TrackingType.bodyweight,
        mode: LoadMode.assisted,
      ),
    ],
    Kit.cardio => [
      _option(
        AppDrawing.run,
        'Distance',
        'Run, bike, row',
        type: TrackingType.distance,
        mode: LoadMode.none,
      ),
      _option(
        AppDrawing.stairs,
        'Time',
        'Stairs, elliptical, ropes',
        type: TrackingType.duration,
        mode: LoadMode.none,
      ),
      _option(
        AppDrawing.ruck,
        'Distance and weight',
        'Ruck, sled push',
        type: TrackingType.distance,
        mode: LoadMode.added,
      ),
    ],
    // Older versions let dumbbells add to the body weight.
    _
        when kit == Kit.bodyweight ||
            type == TrackingType.bodyweight ||
            type == TrackingType.reps =>
      [
        _option(
          AppDrawing.body,
          'Bodyweight',
          'Push-up, dip',
          type: TrackingType.bodyweight,
          mode: LoadMode.none,
        ),
        _option(
          AppDrawing.bodyAdded,
          'Weighted',
          'Pull-up with a belt',
          type: TrackingType.bodyweight,
          mode: LoadMode.added,
        ),
        _option(
          AppDrawing.bodyAssisted,
          'Assisted',
          'Pull-up with help',
          type: TrackingType.bodyweight,
          mode: LoadMode.assisted,
        ),
        _option(
          AppDrawing.bodyReps,
          'Reps only',
          'Crunch, without volume',
          type: TrackingType.reps,
        ),
        _option(
          AppDrawing.bodyTime,
          'Time',
          'Plank, hang',
          type: TrackingType.duration,
          mode: LoadMode.none,
        ),
        _option(
          AppDrawing.bodyTimeAdded,
          'Time and weight',
          'Weighted plank',
          type: TrackingType.duration,
          mode: LoadMode.added,
        ),
      ],
    Kit.dumbbell || Kit.kettlebell || Kit.cable => _moveOptions(),
    _ => const [],
  };

  SetupOption _option(
    AppDrawing drawing,
    String title,
    String? example, {
    TrackingType? type,
    LoadMode? mode,
    bool? pair,
    bool? perSide,
    PlateEntry? entry,
  }) => (
    drawing: drawing,
    title: title,
    example: example,
    draft: copyWith(
      type: type,
      mode: mode,
      pair: pair,
      perSide: perSide,
      entry: entry,
    ),
  );

  List<SetupOption> _entryOptions(CustomEquipment? own) {
    final bar = equipment.isBar || (own?.barWeightKg ?? 0) > 0;
    return [
      _option(
        // Blue is what counts, and a machine has no bar.
        bar ? _barTotal : AppDrawing.barbell,
        bar ? 'Bar and plates' : 'All plates',
        null,
        entry: PlateEntry.total,
      ),
      _option(
        AppDrawing.entrySide,
        'Plates on one side',
        bar ? 'Without the bar' : 'Each side has the same',
        entry: PlateEntry.oneSide,
      ),
      _option(
        AppDrawing.entryEnd,
        'Loaded on one end',
        bar ? 'Landmine, without the bar' : 'T-bar row, belt squat',
        entry: PlateEntry.oneEnd,
      ),
    ];
  }

  List<SetupOption> _moveOptions() {
    final distance = type == TrackingType.distance;
    final hold = type == TrackingType.duration;
    final (two, arm, one, leg) = switch (kit) {
      Kit.kettlebell => (
        AppDrawing.kettlebellTwo,
        AppDrawing.kettlebellArm,
        AppDrawing.kettlebellOne,
        AppDrawing.kettlebellLeg,
      ),
      Kit.cable => (
        AppDrawing.cableTwo,
        AppDrawing.cableArm,
        AppDrawing.cableOne,
        AppDrawing.cableLeg,
      ),
      _ => (
        AppDrawing.dumbbellTwo,
        AppDrawing.dumbbellArm,
        AppDrawing.dumbbellOne,
        AppDrawing.dumbbellLeg,
      ),
    };
    if (distance) {
      return [
        _option(two, 'One in each hand', 'Farmer’s carry', pair: true),
        _option(one, 'Only one', 'Suitcase or goblet carry', pair: false),
      ];
    }
    if (kit == Kit.cable) {
      return [
        _option(
          one,
          'One cable',
          hold ? null : 'Pulldown, row, pushdown',
          pair: false,
          perSide: false,
        ),
        _option(
          arm,
          'One side at a time',
          hold ? null : 'Lateral raise, kickback',
          pair: false,
          perSide: true,
        ),
        _option(
          two,
          'Two cables',
          hold ? null : 'Fly, crossover',
          pair: true,
          perSide: false,
        ),
        // Rare, so it only shows where it was chosen before.
        if (perDumbbell && perSide)
          _option(
            leg,
            'Two cables, one side at a time',
            null,
            pair: true,
            perSide: true,
          ),
      ];
    }
    final kettle = kit == Kit.kettlebell;
    return [
      _option(
        two,
        'Both together',
        hold
            ? 'Two at once'
            : kettle
            ? 'Double press, front squat'
            : 'Press, curl',
        pair: true,
        perSide: false,
      ),
      _option(
        arm,
        'One side at a time',
        hold
            ? 'Left, then right'
            : kettle
            ? 'Row, snatch'
            : 'Row, alternating curl',
        pair: false,
        perSide: true,
      ),
      _option(
        one,
        'One in both hands',
        hold
            ? null
            : kettle
            ? 'Swing, goblet squat'
            : 'Goblet squat, pullover',
        pair: false,
        perSide: false,
      ),
      _option(
        leg,
        'Two, one leg at a time',
        hold ? null : 'Split squat, lunge',
        pair: true,
        perSide: true,
      ),
    ];
  }

  /// Reps, time or distance, with or without a weight like now.
  List<SetupOption> get countOptions {
    // Without equipment, a time or distance would be one with the body weight.
    if (kit == Kit.other && equipment == Equipment.none) {
      return withEquipment(Equipment.other).countOptions;
    }
    final bare = switch (kit) {
      Kit.bodyweight || Kit.cardio || Kit.band || Kit.machine => true,
      _ => false,
    };
    final keeps = _timed.contains(type) || type == TrackingType.bodyweight;
    final timedMode = !bare
        ? LoadMode.added
        : keeps && _mode == LoadMode.added
        ? LoadMode.added
        : LoadMode.none;
    final reps = type.hasReps
        ? type
        : switch (kit) {
            Kit.bodyweight || Kit.cardio => TrackingType.bodyweight,
            Kit.band => TrackingType.reps,
            _ => TrackingType.weights,
          };
    return [
      _option(AppDrawing.reps, 'Reps', null, type: reps),
      _option(
        AppDrawing.time,
        'Time',
        null,
        type: TrackingType.duration,
        mode: type == TrackingType.duration ? mode : timedMode,
      ),
      _option(
        AppDrawing.distance,
        'Distance',
        null,
        type: TrackingType.distance,
        mode: type == TrackingType.distance ? mode : timedMode,
      ),
    ];
  }

  List<SetupOption> get sideOptions => [
    _option(
      AppDrawing.sidesBoth,
      'Both together',
      'Squat, pulldown',
      perSide: false,
    ),
    _option(
      AppDrawing.sidesOne,
      'One side at a time',
      type == TrackingType.duration ? 'Side plank' : 'Split squat, kickback',
      perSide: true,
    ),
  ];

  // ---------------------------------------------------------------- summary

  AppDrawing get _barTotal =>
      equipment == Equipment.szBar ? AppDrawing.ezTotal : AppDrawing.entryTotal;

  AppDrawing kitDrawing(CustomEquipment? own) =>
      own == null ? kit.drawing : drawingOf(own);

  AppDrawing loadDrawing(CustomEquipment? own) => switch (type) {
    TrackingType.bodyweight => switch (mode) {
      LoadMode.none => AppDrawing.body,
      LoadMode.added => AppDrawing.bodyAdded,
      LoadMode.assisted => AppDrawing.bodyAssisted,
    },
    TrackingType.reps when kit == Kit.bodyweight => AppDrawing.bodyReps,
    TrackingType.duration || TrackingType.distance
        when _mode == LoadMode.none ||
            kit == Kit.bodyweight ||
            kit == Kit.cardio =>
      howOptions(null)
              .firstWhereOrNull(
                (o) => o.draft.type == type && o.draft._mode == _mode,
              )
              ?.drawing ??
          kit.drawing,
    _ when asksPair =>
      _moveOptions()
          .firstWhere(
            (o) =>
                o.draft.perDumbbell == perDumbbell &&
                (type == TrackingType.distance || o.draft.perSide == perSide),
          )
          .drawing,
    TrackingType.weights => switch (entry) {
      PlateEntry.oneSide when asksEntry(own) => AppDrawing.entrySide,
      PlateEntry.oneEnd when asksEntry(own) => AppDrawing.entryEnd,
      _ when equipment.isBar => _barTotal,
      _ => kitDrawing(own),
    },
    _ => kitDrawing(own),
  };

  AppDrawing get countDrawing => switch (type) {
    TrackingType.distance => AppDrawing.distance,
    TrackingType.duration => perSide ? AppDrawing.timeSide : AppDrawing.time,
    _ => perSide ? AppDrawing.repsSide : AppDrawing.reps,
  };

  /// What is lifted, and which number of it is entered.
  (String, String?) loadText(CustomEquipment? own) {
    final label = own?.name ?? (kit == Kit.other ? 'Weight' : kit.label);
    final bare = kit == Kit.bodyweight || kit == Kit.cardio;
    if (type == TrackingType.bodyweight || bare) {
      return (
        label,
        switch (_mode) {
          _ when type == TrackingType.reps => 'Reps only',
          LoadMode.none => null,
          LoadMode.added when _timed.contains(type) => 'With a weight',
          LoadMode.added => 'Plus extra weight',
          LoadMode.assisted => 'Minus assistance',
        },
      );
    }
    if (type == TrackingType.reps ||
        _timed.contains(type) && _mode != LoadMode.added) {
      return (label, 'No weight');
    }
    if (asksEntry(own)) {
      final bar = equipment.isBar || (own?.barWeightKg ?? 0) > 0;
      return (
        label,
        switch (entry) {
          PlateEntry.total => bar ? 'Bar and plates' : 'All plates',
          PlateEntry.oneSide => 'Plates on one side',
          PlateEntry.oneEnd => 'Plates on one end',
        },
      );
    }
    final many = label.toLowerCase();
    if (perDumbbell) return ('Two ${many}s', 'Weight of one');
    if (kit == Kit.dumbbell || kit == Kit.kettlebell) {
      return ('One $many', null);
    }
    if (kit == Kit.cable || kit == Kit.machine) {
      return (label, 'Weight on the stack');
    }
    return (label, null);
  }

  /// What is counted.
  (String, String?) countText(WeightUnit unit) {
    return switch (type) {
      TrackingType.distance => (
        'Distance',
        'In ${distanceIn(unit).title.toLowerCase()}',
      ),
      TrackingType.duration => (perSide ? 'Time per side' : 'Time', null),
      _ => (perSide ? 'Reps per side' : 'Reps', null),
    };
  }

  /// Says so when volume counts more than what is entered.
  String? volumeNote(CustomEquipment? own) {
    final d = fitted(own);
    if (!d.type.hasReps || d.type == TrackingType.reps) return null;
    final bar = d.equipment.isBar || (own?.barWeightKg ?? 0) > 0;
    final what = d.perDumbbell
        ? 'both ${d.kit.label.toLowerCase()}s'
        : d.entry == PlateEntry.oneSide
        ? 'the plates on both sides'
        : null;
    final sides = d.perSide ? 'each side' : null;
    final counts = switch ((what, sides)) {
      (final w?, final s?) => 'Volume counts $w, for $s',
      (final w?, null) => 'Volume counts $w',
      (null, _?) => 'Volume counts both sides',
      _ => null,
    };
    final noBar = bar && d.entry != PlateEntry.total;
    return switch ((counts, noBar)) {
      (null, true) => 'Volume leaves out the bar.',
      (final c?, true) => '$c, but not the bar.',
      (final c?, false) => '$c.',
      _ => null,
    };
  }
}

/// What the setup can take from the name of a new exercise.
class SetupGuess {
  const SetupGuess(
    this.draft, {
    this.kit = false,
    this.how = false,
    this.likely,
  });

  factory SetupGuess.of(String name, CustomEquipmentById custom) {
    final g = guessExercise(name);
    final like = g.like;
    var d = like == null ? const ExerciseDraft() : ExerciseDraft.of(like);
    if (g.oneSide) d = d.copyWith(perSide: true);

    // Whether the catalogue says how it goes with a kit. A press can be done
    // with both arms or one after the other, unless it goes by its usual name.
    // A goblet squat and a lunge leave no doubt, nor does a cable.
    bool sure(Kit kit) =>
        like != null &&
        ExerciseDraft.of(like).kit == kit &&
        (g.exact ||
            !g.oneLeg &&
                (kit != Kit.dumbbell || like.perDumbbell == like.perSide));

    // The user's own equipment, by its whole name.
    final words = exerciseWords(name).join(' ');
    for (final q in custom.values) {
      final own = exerciseWords(q.name).join(' ');
      if (own.isNotEmpty && ' $words '.contains(' $own ')) {
        return SetupGuess(
          d.withKit(Kit.other, own: q, fresh: true),
          kit: true,
          how: true,
        );
      }
    }

    if (g.plateLoaded) {
      return SetupGuess(
        d.withKit(Kit.plates, fresh: true),
        kit: true,
        how: true,
      );
    }
    final body = like != null && !_timedOrWeights(like);
    switch (g.equipment) {
      // “Bodyweight squat” counts it or only the reps.
      case Equipment.none when d.kit != Kit.bodyweight && d.kit != Kit.cardio:
        return SetupGuess(d.withKit(Kit.bodyweight, fresh: true), kit: true);
      case null || Equipment.none:
        final weighted = g.mode == LoadMode.added;
        if (like == null) break;
        if (d.kit == Kit.bodyweight || d.kit == Kit.cardio || body) {
          // “Weighted crunch” could be a plate or a cable.
          if (weighted && d.type == TrackingType.reps) {
            return SetupGuess(d, likely: Kit.other);
          }
          return SetupGuess(
            g.mode == null || d.type == TrackingType.reps
                ? d
                : d.copyWith(mode: g.mode!.forType(d.type)),
            kit: true,
            how: true,
          );
        }
        return SetupGuess(d, how: sure(d.kit), likely: d.kit);
      case Equipment.band
          when like?.trackingType == TrackingType.bodyweight &&
              like?.loadMode != LoadMode.none:
        return SetupGuess(
          d
              .withKit(Kit.band)
              .copyWith(type: TrackingType.bodyweight, mode: LoadMode.assisted),
          kit: true,
          how: true,
        );
      case Equipment.machine when g.mode == LoadMode.assisted:
        return SetupGuess(
          d
              .withKit(Kit.machine)
              .copyWith(type: TrackingType.bodyweight, mode: LoadMode.assisted),
          kit: true,
          how: true,
        );
      // It could be a stack or plates.
      case Equipment.machine
          when like == null || like.equipment != Equipment.machine:
        return SetupGuess(d, likely: Kit.machine);
      case Equipment.machine:
        return SetupGuess(d, kit: g.exact, how: g.exact, likely: d.kit);
      case final said:
        final kit = Kit.values.firstWhere((k) => k.equipment == said);
        final same = like?.equipment == said;
        d = same ? d : d.withKit(kit, fresh: true);
        if (g.oneEnd) d = d.copyWith(entry: PlateEntry.oneEnd);
        if (g.oneArm) d = d.copyWith(pair: false, perSide: true);
        return SetupGuess(d, kit: true, how: g.oneArm || sure(kit));
    }
    return SetupGuess(d);
  }

  static bool _timedOrWeights(Exercise e) =>
      e.trackingType == TrackingType.weights || _timed.contains(e.trackingType);

  final ExerciseDraft draft;

  /// Whether the name says what it is done with, and how with the kit of the
  /// [draft].
  final bool kit;
  final bool how;

  /// The usual kit, when the name doesn't say it.
  final Kit? likely;
}
