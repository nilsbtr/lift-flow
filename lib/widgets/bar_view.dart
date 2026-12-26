import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../data/enums.dart';
import '../domain/loading.dart';
import '../domain/units.dart';
import '../theme/app_theme.dart';
import '../theme/tokens.dart';

/// A small picture of a bar with the plates of [load] on it. Heavier plates
/// are taller and stronger in color, and as many as needed are squeezed on. It
/// has no semantics of its own.
class BarView extends StatelessWidget {
  const BarView({
    super.key,
    required this.load,
    required this.unit,
    this.oneEnd = false,
    this.curved = false,
  });

  final PlateLoad load;
  final WeightUnit unit;

  /// Loads the right end only. The other one is drawn as a pivot.
  final bool oneEnd;

  /// Draws the bends of an SZ bar.
  final bool curved;

  static const double height = 40;

  /// The picture grows with the text, up to a point.
  static TextScaler _scaler(BuildContext context) =>
      MediaQuery.textScalerOf(context)
          .clamp(minScaleFactor: 1, maxScaleFactor: 1.5);

  static double _zoom(BuildContext context) {
    final size = CardText.of(context).caption.fontSize!;
    return _scaler(context).scale(size) / size;
  }

  /// The width that shows [load] without squeezing its plates.
  static double widthOf(
    BuildContext context,
    PlateLoad load, {
    bool oneEnd = false,
  }) {
    final sleeve =
        _BarPainter.collar +
        math.max(3, load.perSide.length) * _BarPainter.maxPlate +
        _BarPainter.tip;
    return _zoom(context) *
        (_BarPainter.shaft +
            (oneEnd ? _BarPainter.pivot + sleeve : 2 * sleeve));
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final lift = LiftColors.of(context);
    final zoom = _zoom(context);
    return ExcludeSemantics(
      child: CustomPaint(
        size: Size(widthOf(context, load, oneEnd: oneEnd), height * zoom),
        painter: _BarPainter(
          plates: load.perSide,
          unit: unit,
          oneEnd: oneEnd,
          curved: curved,
          bar: lift.muted,
          light: Color.lerp(lift.raised, scheme.primary, 0.3)!,
          heavy: scheme.primary,
          label: CardText.of(context).caption.copyWith(
            fontWeight: FontWeight.w700,
            fontFeatures: Fonts.tabular,
          ),
          zoom: zoom,
        ),
      ),
    );
  }
}

/// Share of the full plate height and color, by weight: 0 to 1 at 25 kg.
double plateShare(double kg) =>
    math.pow((kg / 25).clamp(0.0, 1.0), 0.7).toDouble();

/// How wide each of [count] plates is drawn on a sleeve of [room].
double plateWidth(double room, int count) =>
    count == 0 ? 0 : math.min(_BarPainter.maxPlate, room / count);

class _BarPainter extends CustomPainter {
  const _BarPainter({
    required this.plates,
    required this.unit,
    required this.oneEnd,
    required this.curved,
    required this.bar,
    required this.light,
    required this.heavy,
    required this.label,
    required this.zoom,
  });

  final List<double> plates;
  final WeightUnit unit;
  final bool oneEnd;
  final bool curved;
  final Color bar;
  final Color light;
  final Color heavy;
  final TextStyle label;
  final double zoom;

  static const double shaft = 40;
  static const double collar = 4;
  static const double maxPlate = 15;

  /// Sleeve that stays free at the end.
  static const double tip = 6;

  /// Diameter of the pivot.
  static const double pivot = 14;

  /// Just enough for "1.25" along the plate.
  static const double _minPlateHeight = 28;
  static const double _shaftHeight = 4;
  static const double _sleeveHeight = 8;

  /// Labels squeezed below this share of their size are left out.
  static const double _minLabel = 0.7;

  /// Labels are laid out this much larger and drawn smaller again: text is
  /// painted on a baseline in whole pixels, which would move small labels.
  static const double _oversample = 8;

  /// Room for the height of a digit, as a share of the font size.
  static const double _digit = 0.75;

  /// The height of a digit of the label font, as a share of the font size.
  static const double _digitInk = 0.705;

  /// How far a leading 1 moves the middle of what is drawn to the right, as a
  /// share of the font size: it has more space before it than other digits.
  static const double _leadingOne = 0.025;

  @override
  void paint(Canvas canvas, Size box) {
    canvas.scale(zoom);
    final size = box / zoom;
    final mid = size.height / 2;
    final fill = Paint()..color = bar;
    final start = oneEnd ? pivot : (size.width - shaft) / 2;
    final end = start + shaft;

    final line = Path()..moveTo(start, mid);
    if (curved) {
      // Two dips where the hands go.
      const bend = 4.0;
      for (final (x, y) in const [
        (0.15, 0.0),
        (0.28, 1.0),
        (0.42, -1.0),
        (0.58, -1.0),
        (0.72, 1.0),
        (0.85, 0.0),
      ]) {
        line.lineTo(start + shaft * x, mid + bend * y);
      }
    }
    line.lineTo(end, mid);
    canvas.drawPath(
      line,
      Paint()
        ..color = bar
        ..style = PaintingStyle.stroke
        ..strokeWidth = _shaftHeight
        ..strokeJoin = StrokeJoin.round,
    );
    if (oneEnd) canvas.drawCircle(Offset(pivot / 2, mid), pivot / 2, fill);

    _paintSide(canvas, size, end, 1, fill);
    if (!oneEnd) _paintSide(canvas, size, start, -1, fill);
  }

  /// The sleeve that starts at [x] and runs outwards in direction [dir].
  void _paintSide(Canvas canvas, Size size, double x, int dir, Paint fill) {
    final mid = size.height / 2;
    final length = dir > 0 ? size.width - x : x;
    RRect box(double from, double width, double height, double radius) {
      final a = x + dir * from;
      final b = a + dir * width;
      return RRect.fromLTRBR(
        math.min(a, b),
        mid - height / 2,
        math.max(a, b),
        mid + height / 2,
        Radius.circular(radius),
      );
    }

    canvas
      ..drawRRect(box(0, length, _sleeveHeight, 2), fill)
      ..drawRRect(box(0, collar - 1, _sleeveHeight * 2, 1), fill);

    final width = plateWidth(length - collar - tip, plates.length);
    final gap = math.min(1.0, width * 0.2);
    for (final (i, kg) in plates.indexed) {
      final share = plateShare(kg);
      final height = _minPlateHeight + (size.height - _minPlateHeight) * share;
      final color = Color.lerp(light, heavy, share)!;
      final plate = box(
        collar + i * width,
        width - gap,
        height,
        math.min(3, width / 4),
      );
      canvas.drawRRect(plate, Paint()..color = color);
      _paintLabel(canvas, plate.outerRect, kg, color);
    }
  }

  /// The weight on a plate: upright if that gets it at least as large,
  /// otherwise along the plate.
  void _paintLabel(Canvas canvas, Rect plate, double kg, Color on) {
    // Too narrow for any label, so there is no need to measure one.
    if (plate.width - 2 < label.fontSize! * _minLabel / 2) return;
    final weight = fmtWeight(kg, unit);
    final size = label.fontSize! * _oversample;
    final text = TextPainter(
      text: TextSpan(
        text: weight,
        style: label.copyWith(
          fontSize: size,
          height: 1,
          color: on.computeLuminance() > 0.179 ? Colors.black : Colors.white,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final digit = text.height * _digit;
    double fit(double width, double height) =>
        math.min(1, _oversample * math.min(width / text.width, height / digit));
    final w = plate.width - 2;
    final h = plate.height - 2;
    final upright = fit(w, h);
    final along = fit(h, w);
    final scale = math.max(upright, along);
    if (scale >= _minLabel) {
      canvas
        ..save()
        ..translate(plate.center.dx, plate.center.dy);
      if (along > upright) canvas.rotate(-math.pi / 2);
      canvas.scale(scale / _oversample);
      // Digits stand on the baseline, above the middle of their line.
      final baseline = text.computeDistanceToActualBaseline(
        TextBaseline.alphabetic,
      );
      text.paint(
        canvas,
        Offset(
          -text.width / 2 - (weight.startsWith('1') ? _leadingOne * size : 0),
          _digitInk * size / 2 - baseline,
        ),
      );
      canvas.restore();
    }
    text.dispose();
  }

  @override
  bool shouldRepaint(_BarPainter old) =>
      !listEquals(old.plates, plates) ||
      old.unit != unit ||
      old.oneEnd != oneEnd ||
      old.curved != curved ||
      old.bar != bar ||
      old.light != light ||
      old.heavy != heavy ||
      old.label != label ||
      old.zoom != zoom;
}
