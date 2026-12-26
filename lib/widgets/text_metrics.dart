import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// The width that keeps each of [texts] on one line, for a layout that has to
/// choose before it builds them.
double textWidth(
  BuildContext context,
  Iterable<String> texts,
  TextStyle? style,
) {
  var merged = DefaultTextStyle.of(context).style.merge(style);
  // As Text does for the system's bold text setting.
  if (MediaQuery.boldTextOf(context)) {
    merged = merged.copyWith(fontWeight: FontWeight.bold);
  }
  var widest = 0.0;
  for (final text in texts) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: merged),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    widest = math.max(widest, painter.width);
    painter.dispose();
  }
  return widest.ceilToDouble();
}

/// How much text of the usual size has grown, to scale what is as wide as a few
/// letters. Android enlarges big text less than small text, so scaling a width
/// as if it were a font size leaves it too small.
double textScaleOf(BuildContext context) {
  const size = 14.0;
  return MediaQuery.textScalerOf(context).scale(size) / size;
}
