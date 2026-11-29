import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../data/enums.dart';
import '../domain/loading.dart';
import '../domain/units.dart';
import '../theme/app_theme.dart';
import '../theme/tokens.dart';

/// A picture of a bar with the plates of [load] on it. Heavier plates are
/// taller and stronger in color, and as many as needed are squeezed on. It has
/// no semantics of its own.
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

  static const double height = 76;
  static const double maxWidth = 420;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final lift = LiftColors.of(context);
    return ExcludeSemantics(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: maxWidth),
          child: CustomPaint(
            size: const Size(double.infinity, height),
            painter: _BarPainter(
              plates: load.perSide,
              unit: unit,
              oneEnd: oneEnd,
              curved: curved,
              bar: lift.muted,
              light: Color.lerp(lift.raised, scheme.primary, 0.3)!,
              heavy: scheme.primary,
              label: CardText.of(context).value
                  .copyWith(fontFeatures: Fonts.tabular),
              // Labels are fitted to their plate, so more wouldn't help.
              scaler: MediaQuery.textScalerOf(context)
                  .clamp(maxScaleFactor: 1.3),
            ),
          ),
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
    required this.scaler,
  });

  final List<double> plates;
  final WeightUnit unit;
  final bool oneEnd;
  final bool curved;
  final Color bar;
  final Color light;
  final Color heavy;
  final TextStyle label;
  final TextScaler scaler;

  static const double maxPlate = 26;
  static const double _minPlateHeight = 24;
  static const double _shaft = 6;
  static const double _sleeve = 11;
  static const double _collar = 6;

  /// Sleeve that stays free at the end.
  static const double _tip = 14;

  /// Labels below this share of their size at text scale 1 are left out.
  static const double _minLabel = 0.5;

  @override
  void paint(Canvas canvas, Size size) {
    final mid = size.height / 2;
    final fill = Paint()..color = bar;
    final shaft = oneEnd
        ? size.width * 0.4
        : (size.width * 0.28).clamp(56.0, 120.0);
    final start = oneEnd ? _sleeve : (size.width - shaft) / 2;
    final end = start + shaft;

    final line = Path()..moveTo(start, mid);
    if (curved) {
      // Two dips where the hands go.
      const bend = 7.0;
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
        ..strokeWidth = _shaft
        ..strokeJoin = StrokeJoin.round,
    );
    if (oneEnd) canvas.drawCircle(Offset(start, mid), _sleeve, fill);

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
      ..drawRRect(box(0, length, _sleeve, 3), fill)
      ..drawRRect(box(0, _collar, _sleeve * 2, 2), fill);

    final width = plateWidth(length - _collar - _tip, plates.length);
    final gap = math.min(1.5, width * 0.2);
    for (final (i, kg) in plates.indexed) {
      final share = plateShare(kg);
      final height = _minPlateHeight + (size.height - _minPlateHeight) * share;
      final color = Color.lerp(light, heavy, share)!;
      final plate = box(
        _collar + i * width + gap,
        width - gap,
        height,
        math.min(4, width / 4),
      );
      canvas.drawRRect(plate, Paint()..color = color);
      _paintLabel(canvas, plate.outerRect, kg, color);
    }
  }

  /// The weight on a plate: upright if that gets it at least as large,
  /// otherwise along the plate.
  void _paintLabel(Canvas canvas, Rect plate, double kg, Color on) {
    final text = TextPainter(
      text: TextSpan(
        text: fmtWeight(kg, unit),
        style: label.copyWith(
          height: 1,
          color: on.computeLuminance() > 0.179 ? Colors.black : Colors.white,
        ),
      ),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
    )..layout();
    double fit(double width, double height) =>
        math.min(1, math.min(width / text.width, height / text.height));
    final w = plate.width - 2;
    final h = plate.height - 4;
    final upright = fit(w, h);
    final along = fit(h, w);
    final scale = math.max(upright, along);
    final size = label.fontSize!;
    if (scale * scaler.scale(size) >= _minLabel * size) {
      canvas
        ..save()
        ..translate(plate.center.dx, plate.center.dy);
      if (along > upright) canvas.rotate(-math.pi / 2);
      canvas.scale(scale);
      text.paint(canvas, Offset(-text.width / 2, -text.height / 2));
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
      old.scaler != scaler;
}
