import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../domain/dates.dart';
import '../../domain/stats.dart';
import '../../domain/units.dart';
import '../../theme/tokens.dart';
import 'chart_style.dart';

/// GitHub-style grid of recent days, one column per week with [firstDay] on
/// top.
class DotCalendar extends StatefulWidget {
  const DotCalendar({
    super.key,
    required this.activity,
    required this.now,
    required this.semanticLabel,
    this.firstDay = DateTime.monday,
    this.labelBuilder,
    this.onTapDay,
  });

  final DayActivity activity;
  final DateTime now;
  final String semanticLabel;

  /// [DateTime.monday] … [DateTime.sunday].
  final int firstDay;

  /// Builds the label from the number of weeks actually shown (4–26 by
  /// width), overriding [semanticLabel].
  final String Function(int weeks)? labelBuilder;

  /// Called for training days only.
  final ValueChanged<DateTime>? onTapDay;

  static const _gap = 3.0;
  static const _target = 16.0;

  @override
  State<DotCalendar> createState() => _DotCalendarState();
}

class _DotCalendarState extends State<DotCalendar> {
  static const _gap = DotCalendar._gap;

  /// The training day a screen reader is at. Null is the latest.
  DateTime? _day;

  @override
  Widget build(BuildContext context) {
    final DotCalendar(:activity, :now, :firstDay, :onTapDay) = widget;
    final style = ChartStyle.of(context);
    final scaler = MediaQuery.textScalerOf(context);
    final labelH = scaler.scale(style.label.fontSize!) * style.label.height!;
    return LayoutBuilder(
      builder: (context, c) {
        final w = c.maxWidth;
        final weeks = ((w + _gap) / (DotCalendar._target + _gap)).floor().clamp(
          4,
          26,
        );
        final cell = (w + _gap) / weeks - _gap;
        final layout = _Layout(
          first: addDays(weekStart(now, firstDay), -7 * (weeks - 1)),
          weeks: weeks,
          cell: cell,
          top: labelH + _gap * 2,
        );
        final trained = [
          for (final d in activity.sets.keys)
            if (!d.isBefore(layout.first)) d,
        ]..sort();
        final day = trained.contains(_day) ? _day : trained.lastOrNull;
        return ChartSemantics(
          label: widget.labelBuilder?.call(weeks) ?? widget.semanticLabel,
          points: trained.length,
          at: day == null ? 0 : trained.indexOf(day),
          describe: (i) =>
              '${fmtSpokenDay(trained[i], now)}, '
              '${fmtCount(activity.sets[trained[i]]!, 'set')}',
          onStep: (i) => setState(() => _day = trained[i]),
          onOpen: day == null || onTapDay == null ? null : () => onTapDay(day),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            spacing: Space.sm,
            children: [
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapUp: onTapDay == null
                    ? null
                    : (d) {
                        final day = layout.nearest(d.localPosition, trained);
                        if (day != null) onTapDay(day);
                      },
                child: CustomPaint(
                  size: Size(w, layout.top + 7 * (cell + _gap) - _gap),
                  painter: _CalendarPainter(
                    layout: layout,
                    activity: activity,
                    today: dayOf(now),
                    style: style,
                    scaler: scaler,
                  ),
                ),
              ),
              FittedBox(fit: BoxFit.scaleDown, child: _Legend(style)),
            ],
          ),
        );
      },
    );
  }
}

/// What the colors mean.
class _Legend extends StatelessWidget {
  const _Legend(this.style);
  final ChartStyle style;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    spacing: Space.xs,
    children: [
      Text('Fewer sets', style: style.label),
      for (final color in style.ramp.skip(1))
        Container(
          width: Space.md,
          height: Space.md,
          decoration: BoxDecoration(
            color: color,
            borderRadius: const BorderRadius.all(Radius.circular(3)),
          ),
        ),
      Text('More', style: style.label),
    ],
  );
}

class _Layout {
  const _Layout({
    required this.first,
    required this.weeks,
    required this.cell,
    required this.top,
  });

  final DateTime first;
  final int weeks;
  final double cell;
  final double top;

  double get pitch => cell + DotCalendar._gap;

  Rect rect(int week, int weekday) =>
      Rect.fromLTWH(week * pitch, top + weekday * pitch, cell, cell);

  /// The one of [days] a tap at [p] means. The cells are smaller than a
  /// finger, so a near miss counts, but not a tap in the middle of another.
  DateTime? nearest(Offset p, Iterable<DateTime> days) {
    DateTime? best;
    var bestD = pitch * 0.9;
    for (final day in days) {
      final i = daysBetween(first, day);
      final d = (rect(i ~/ 7, i % 7).center - p).distance;
      if (d < bestD) (best, bestD) = (day, d);
    }
    return best;
  }

  @override
  bool operator ==(Object other) =>
      other is _Layout &&
      other.first == first &&
      other.weeks == weeks &&
      other.cell == cell &&
      other.top == top;

  @override
  int get hashCode => Object.hash(first, weeks, cell, top);
}

class _CalendarPainter extends CustomPainter {
  _CalendarPainter({
    required this.layout,
    required this.activity,
    required this.today,
    required this.style,
    required this.scaler,
  });

  final _Layout layout;
  final DayActivity activity;
  final DateTime today;
  final ChartStyle style;
  final TextScaler scaler;

  @override
  void paint(Canvas canvas, Size size) {
    var labelRight = double.negativeInfinity;
    for (var w = 0; w < layout.weeks; w++) {
      final start = addDays(layout.first, w * 7);
      // Label the column where a month starts.
      if (w == 0 || start.day <= 7) {
        final tp = TextPainter(
          text: TextSpan(text: fmtMonthName(start), style: style.label),
          textDirection: TextDirection.ltr,
          textScaler: scaler,
          maxLines: 1,
        )..layout();
        final x = w * layout.pitch;
        if (x > labelRight + DotCalendar._gap * 2 &&
            x + tp.width <= size.width) {
          tp.paint(canvas, Offset(x, 0));
          labelRight = x + tp.width;
        }
        tp.dispose();
      }
      for (var d = 0; d < 7; d++) {
        final day = addDays(start, d);
        if (day.isAfter(today)) break;
        final r = RRect.fromRectAndRadius(
          layout.rect(w, d),
          Radius.circular(math.min(4, layout.cell / 3)),
        );
        canvas.drawRRect(r, Paint()..color = style.ramp[activity.level(day)]);
        if (day == today) {
          canvas.drawRRect(
            r.deflate(0.75),
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.5
              ..color = style.line,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(_CalendarPainter old) =>
      old.layout != layout ||
      old.today != today ||
      old.style != style ||
      old.scaler != scaler ||
      !identical(old.activity, activity);
}
