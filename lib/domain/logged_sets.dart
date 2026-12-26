import '../data/enums.dart';

/// What the sets of an exercise hold. It decides what the exercise can still
/// change to without giving logged numbers another meaning.
class LoggedSets {
  const LoggedSets({
    this.any = false,
    this.added = false,
    this.assisted = false,
    this.planned = false,
  });

  /// Whether a set has numbers in it.
  final bool any;

  /// Whether one has a weight above zero, or below it as assistance.
  final bool added;
  final bool assisted;

  /// Whether a template has a target weight for it, which rules out nothing.
  final bool planned;

  /// Whether there are weights that would mean something else once the entered
  /// weight counts differently.
  bool get hasWeights => added || planned;

  /// Bodyweight and reps only hold the same as long as there is no weight.
  bool allowsType(TrackingType from, TrackingType to) =>
      from == to ||
      !any ||
      !added &&
          !assisted &&
          const {
            TrackingType.bodyweight,
            TrackingType.reps,
          }.containsAll([from, to]);

  bool allowsMode(LoadMode from, LoadMode to) =>
      from == to ||
      switch (to) {
        LoadMode.none => !added && !assisted,
        LoadMode.added => !assisted,
        LoadMode.assisted => !added,
      };
}
