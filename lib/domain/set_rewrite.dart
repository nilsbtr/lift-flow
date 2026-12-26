import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../data/database.dart';
import 'loading.dart';

/// What the numbers entered for an exercise stand for.
@immutable
class EntryRule {
  const EntryRule({
    this.entry = PlateEntry.total,
    this.barKg = 0,
    this.pair = false,
    this.perSide = false,
  });

  /// [barKg] is the weight without plates, if it takes any.
  EntryRule.of(Exercise e, {double? barKg})
    : this(
        entry: e.plateEntry,
        barKg: barKg ?? 0,
        pair: e.perDumbbell,
        perSide: e.perSide,
      );

  final PlateEntry entry;
  final double barKg;

  /// The weight is that of each of two.
  final bool pair;

  /// The reps or the time are those of one side.
  final bool perSide;

  int get _weights => pair ? 2 : 1;
  int get _sides => perSide ? 2 : 1;
}

/// Turns numbers entered one way into what they would have been if they had
/// been entered another way: 80 kg on a 20 kg bar are 30 kg per side.
@immutable
class SetRewrite {
  const SetRewrite._(this.from, this.to);

  /// Null when the numbers mean the same either way for an exercise that has
  /// been of that [type].
  static SetRewrite? between(
    EntryRule from,
    EntryRule to, {
    TrackingType type = TrackingType.weights,
  }) {
    final weight = from.entry != to.entry || from.pair != to.pair;
    final count = from.perSide != to.perSide;
    // One arm at a time instead of both together: 20 kg for 10 reps are still
    // 20 kg for 10 reps, and as much volume. The body weight isn’t split
    // between two hands, so on top of it they aren’t.
    final same =
        (type == TrackingType.weights || !type.hasReps) &&
        from.entry == to.entry &&
        from._weights * from._sides == to._weights * to._sides;
    if (!weight && !count) return null;
    if (!same) return SetRewrite._(from, to);
    // The weight in one hand is the same, but the time of both sides isn’t.
    return !type.hasReps && count
        ? SetRewrite._(
            EntryRule(
              entry: from.entry,
              barKg: from.barKg,
              pair: to.pair,
              perSide: from.perSide,
            ),
            to,
          )
        : null;
  }

  final EntryRule from;
  final EntryRule to;

  /// Whether weights get other numbers, and whether reps and times do.
  bool get changesLoad => from.entry != to.entry || from.pair != to.pair;
  bool get changesCount => from.perSide != to.perSide;

  /// Whether the bar matters, which was part of the number or becomes it.
  bool get usesBar =>
      changesLoad &&
      (from.entry == PlateEntry.total) != (to.entry == PlateEntry.total) &&
      barKg > 0;

  /// The weight of that bar: the one of the rule that counts it.
  double get barKg => from.entry == PlateEntry.total ? from.barKg : to.barKg;

  double? load(double? kg) {
    // Assistance is no weight on a bar or in a hand.
    if (kg == null || kg < 0 || !changesLoad) return kg;
    // Nothing entered is the empty bar.
    return math.max(0, _load(kg));
  }

  double _load(double kg) {
    // Plates stay plates, whatever bar they are on.
    final bar = usesBar ? barKg : 0.0;
    final total = from.entry.toTotal(kg, bar) * from._weights;
    return to.entry.fromTotal(total / to._weights, bar);
  }

  /// Whether [kg] is lighter than the bar, so the bar can't be part of it.
  bool rulesOut(double? kg) =>
      changesLoad && kg != null && kg > 0 && _load(kg) < -1e-6;

  /// Reps or seconds. Half a rep counts as one.
  int? count(int? n) =>
      n == null || !changesCount ? n : (n * from._sides / to._sides).ceil();

  /// A range of reps. Null for a max that is no more than the min.
  ({int? min, int? max}) range(int? min, int? max) {
    final a = count(min);
    final b = count(max);
    return (min: a, max: changesCount && a == b ? null : b);
  }

  /// Whether [n] can't be split between two sides.
  bool rounds(int? n) =>
      n != null && changesCount && n * from._sides % to._sides != 0;
}

/// What a [SetRewrite] would do to an exercise.
@immutable
class RewritePreview {
  const RewritePreview({
    this.sets = 0,
    this.targets = 0,
    this.tooLight = 0,
    this.tooMuch = 0,
    this.rounded = 0,
    this.last,
  });

  /// Logged sets, and planned ones in templates, that hold such numbers.
  final int sets;
  final int targets;

  /// How many working sets are lighter than the bar, which rules it out. Lighter
  /// warm-ups become the empty bar.
  final int tooLight;

  /// How many would get more reps, time or weight than a set can have.
  final int tooMuch;

  /// How many have an odd number of reps or seconds to halve.
  final int rounded;

  /// The set logged last, to show what happens.
  final WorkoutSet? last;

  bool get isEmpty => sets + targets == 0;

  /// Whether every number can be converted.
  bool get isPossible => tooLight + tooMuch == 0;
}
