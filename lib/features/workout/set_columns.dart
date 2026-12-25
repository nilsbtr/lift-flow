import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../data/database.dart';
import '../../domain/units.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/set_type.dart';
import '../../widgets/text_metrics.dart';
import 'workout_controller.dart';

/// Column widths shared by the header and rows, at text scale 1.
abstract final class SetCols {
  static const double set = SetTypeButton.width;
  static const double load = 76;
  static const double reps = 64;
  static const double distance = 64;
  static const double effort = 48;
  static const double check = 48;
  static const double gap = Space.sm;

  /// The start and stop button of a time set. It doesn't scale.
  static const double timer = kCompactTap;

  /// Below this the Previous column is left empty.
  static const double minPrevious = 40;

  /// A distance row has up to four inputs, so its text may get this small.
  static const double minDistanceScale = 0.75;

  /// Fits the columns into [width]. The inputs grow with [textScale] and take
  /// their room from Previous. Only once that is used up do the inputs, and
  /// their text with them, shrink.
  ///
  /// `reps` is the reps column, or the time column of a time or distance
  /// exercise. [distance] adds the distance column before it and [timer] the
  /// stopwatch button after it.
  static SetWidths fit(
    double width, {
    required double textScale,
    required bool load,
    bool effort = false,
    bool distance = false,
    bool timer = false,
  }) {
    final scale = textScale.clamp(1.0, 2.0);
    final set = SetTypeButton.widthFor(scale);
    final gaps =
        gap *
        (1 +
            (load ? 1 : 0) +
            (effort ? 1 : 0) +
            (distance ? 1 : 0) +
            (timer ? 1 : 0));
    final room = math.max(
      0.0,
      width - set - check - gaps - (timer ? SetCols.timer : 0),
    );
    final wanted =
        ((load ? SetCols.load : 0.0) +
            (distance ? SetCols.distance : 0.0) +
            reps +
            (effort ? SetCols.effort : 0.0)) *
        scale;
    final f = wanted <= room ? 1.0 : room / wanted;
    return SetWidths(
      set: set,
      previous: room - wanted * f,
      load: SetCols.load * scale * f,
      distance: SetCols.distance * scale * f,
      reps: reps * scale * f,
      effort: SetCols.effort * scale * f,
      inputScale: math.max(distance ? minDistanceScale : 1.0, scale * f),
    );
  }

  /// [fit] for the columns of [exercise] at the text scale of [context].
  static SetWidths of(
    BuildContext context,
    double width, {
    required DraftExercise exercise,
    required bool effort,
  }) => fit(
    width,
    textScale: textScaleOf(context),
    load: exercise.hasLoad,
    effort: effort,
    distance: exercise.type == TrackingType.distance,
    timer: exercise.type == TrackingType.duration,
  );
}

class SetWidths {
  const SetWidths({
    required this.set,
    required this.previous,
    required this.load,
    required this.distance,
    required this.reps,
    required this.effort,
    required this.inputScale,
  });

  final double set;
  final double previous;
  final double load;
  final double distance;

  /// Reps, or the time of a time or distance exercise.
  final double reps;
  final double effort;

  /// Largest text scale that still fits the input columns.
  final double inputScale;
}

String loadHeader(DraftExercise ex, WeightUnit unit) {
  final u = unit.label.toUpperCase();
  if (ex.exercise.plateEntry == PlateEntry.oneSide) return '$u / SIDE';
  if (ex.type != TrackingType.bodyweight) return u;
  return switch (ex.mode) {
    LoadMode.none => '',
    LoadMode.added => '+$u',
    LoadMode.assisted => '$kMinus$u',
  };
}

class SetHeader extends StatelessWidget {
  const SetHeader({
    super.key,
    required this.exercise,
    required this.unit,
    this.effort = EffortMode.off,
  });
  final DraftExercise exercise;
  final WeightUnit unit;
  final EffortMode effort;

  @override
  Widget build(BuildContext context) {
    final style = CardText.of(context).label;
    final hasEffort = effort != EffortMode.off;
    // Labels scale down rather than wrap when large text narrows a column.
    Widget cell(double width, String text) => SizedBox(
      width: width,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(text, style: style, maxLines: 1),
      ),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Space.md),
      child: LayoutBuilder(
        builder: (context, box) {
          final w = SetCols.of(
            context,
            box.maxWidth,
            exercise: exercise,
            effort: hasEffort,
          );
          return Row(
            children: [
              cell(w.set, 'SET'),
              const SizedBox(width: SetCols.gap),
              Expanded(
                child: w.previous < SetCols.minPrevious
                    ? const SizedBox.shrink()
                    : Text(
                        'PREVIOUS',
                        style: style,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
              ),
              if (exercise.hasLoad) ...[
                cell(w.load, loadHeader(exercise, unit)),
                const SizedBox(width: SetCols.gap),
              ],
              if (exercise.type == TrackingType.distance) ...[
                cell(
                  w.distance,
                  DistanceUnit.of(unit, exercise.mode).label.toUpperCase(),
                ),
                const SizedBox(width: SetCols.gap),
              ],
              cell(w.reps, exercise.type.hasReps ? 'REPS' : 'TIME'),
              if (exercise.type == TrackingType.duration)
                const SizedBox(width: SetCols.gap + SetCols.timer),
              if (hasEffort) ...[
                const SizedBox(width: SetCols.gap),
                cell(w.effort, effort.label.toUpperCase()),
              ],
              const SizedBox(width: SetCols.check),
            ],
          );
        },
      ),
    );
  }
}
