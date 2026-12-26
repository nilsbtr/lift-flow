import 'package:material_ui/material_ui.dart';
import 'package:vector_graphics/vector_graphics.dart';

import '../theme/app_icons.dart';
import '../theme/app_theme.dart';

/// A picture in `assets/drawings/`.
///
/// The colors in the files are roles: red is gear and people, green what is
/// logged, blue its pale twin that comes along (the other dumbbell), and black
/// the ground, for the gaps between limbs. Darker shades of them are that much
/// closer to the ground. [Drawing] gives them the colors of the theme.
enum AppDrawing {
  barbell,
  ezBar('ez_bar'),
  dumbbell,
  kettlebell,
  machine,
  plateMachine('plate_machine'),
  cable,
  band,
  weight,
  bag,
  trapBar('trap_bar'),
  entryTotal('entry_total'),
  ezTotal('ez_total'),
  entrySide('entry_side'),
  entryEnd('entry_end'),
  dumbbellTwo('dumbbell_two'),
  dumbbellArm('dumbbell_arm'),
  dumbbellOne('dumbbell_one'),
  dumbbellLeg('dumbbell_leg'),
  kettlebellTwo('kettlebell_two'),
  kettlebellArm('kettlebell_arm'),
  kettlebellOne('kettlebell_one'),
  kettlebellLeg('kettlebell_leg'),
  cableTwo('cable_two'),
  cableArm('cable_arm'),
  cableOne('cable_one'),
  cableLeg('cable_leg'),
  body,
  bodyAdded('body_added'),
  bodyAssisted('body_assisted'),
  bodyReps('body_reps'),
  bodyTime('body_time'),
  bodyTimeAdded('body_time_added'),
  run,
  stairs,
  ruck,
  sidesBoth('sides_both'),
  sidesOne('sides_one'),
  reps,
  repsSide('reps_side'),
  time,
  timeSide('time_side'),
  distance;

  const AppDrawing([this._name]);
  final String? _name;

  String get asset => 'assets/drawings/${_name ?? name}.svg';
}

/// An [AppDrawing] in the colors of the theme. It has no semantics: a label
/// always says the same.
class Drawing extends StatelessWidget {
  const Drawing(
    this.drawing, {
    super.key,
    required this.height,
    this.ground,
    this.muted = false,
  });
  final AppDrawing drawing;
  final double height;

  /// The color behind it, a card unless given.
  final Color? ground;

  /// Without the accent, for what isn't known or can't be chosen.
  final bool muted;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final picture = pictureOf(drawing.asset);
    final size = picture?.size ?? const Size(96, 72);
    final ground = this.ground ?? scheme.surface;
    final gear = LiftColors.of(context).muted;
    final accent = muted ? Color.lerp(ground, gear, 0.6)! : scheme.primary;
    return CustomPaint(
      size: Size(height * size.aspectRatio, height),
      painter: picture == null
          ? null
          : _DrawingPainter(
              picture,
              ground: ground,
              gear: muted ? accent : gear,
              accent: accent,
              pale: paleAccent(accent, ground),
            ),
    );
  }
}

/// The weaker twin of [accent] on [ground]: the other dumbbell, the muscles
/// that help.
Color paleAccent(Color accent, Color ground) =>
    Color.lerp(ground, accent, 0.52)!;

class _DrawingPainter extends CustomPainter {
  const _DrawingPainter(
    this.picture, {
    required this.ground,
    required this.gear,
    required this.accent,
    required this.pale,
  });

  final PictureInfo picture;
  final Color ground;
  final Color gear;
  final Color accent;
  final Color pale;

  @override
  void paint(Canvas canvas, Size size) {
    List<double> row(double Function(Color) channel) => [
      for (final c in [gear, accent, pale]) channel(c) - channel(ground),
      0,
      channel(ground) * 255,
    ];
    canvas
      ..saveLayer(
        Offset.zero & size,
        Paint()
          ..colorFilter = ColorFilter.matrix([
            ...row((c) => c.r),
            ...row((c) => c.g),
            ...row((c) => c.b),
            ...const [0, 0, 0, 1, 0],
          ]),
      )
      ..scale(size.height / picture.size.height)
      ..drawPicture(picture.picture)
      ..restore();
  }

  @override
  bool shouldRepaint(_DrawingPainter old) =>
      old.picture != picture ||
      old.ground != ground ||
      old.gear != gear ||
      old.accent != accent ||
      old.pale != pale;
}
