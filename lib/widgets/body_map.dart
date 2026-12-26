import 'dart:ui' as ui;

import 'package:collection/collection.dart';
import 'package:material_ui/material_ui.dart';

import '../data/enums.dart';
import '../theme/app_theme.dart';
import '../theme/tokens.dart';

/// The front and the back of a body with the [main] muscle in the accent color
/// and the ones that [help] in a weaker one. A tap reports the nearest muscle.
/// Screen readers need the names beside it.
class BodyMap extends StatelessWidget {
  const BodyMap({
    super.key,
    this.main,
    this.help = const {},
    required this.height,
    this.onTap,
    this.ground,
  });

  final MuscleGroup? main;
  final Set<MuscleGroup> help;
  final double height;
  final ValueChanged<MuscleGroup>? onTap;

  /// The color behind it, a card unless given.
  final Color? ground;

  /// Two bodies side by side.
  static const _whole = Rect.fromLTWH(0, 0, 224, 218);
  static const _frontAt = 56.0;
  static const _backAt = 168.0;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final lift = LiftColors.of(context);
    final ground = this.ground ?? scheme.surface;
    const view = _whole;
    final size = Size(height * view.width / view.height, height);
    final mains = _single(main);
    final helps = {for (final g in help) ..._single(g)};
    Widget map = TweenAnimationBuilder(
      tween: _ToneTween(
        end: [
          for (final m in _muscles)
            mains.contains(m.group)
                ? 1.0
                : helps.contains(m.group)
                ? _helping
                : 0.0,
        ],
      ),
      duration: Motion.of(context, Motion.fast),
      curve: Motion.curve,
      builder: (_, tones, _) => CustomPaint(
        size: size,
        painter: _BodyPainter(
          tones!,
          view: view,
          skin: Color.lerp(ground, lift.muted, 0.22)!,
          muscle: Color.lerp(ground, lift.muted, 0.46)!,
          accent: scheme.primary,
          // Strong, because small muscles have little to show.
          pale: Color.lerp(ground, scheme.primary, 0.58)!,
        ),
      ),
    );
    if (onTap case final onTap?) {
      map = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapUp: (d) {
          final at = view.topLeft + d.localPosition / (height / view.height);
          if (muscleAt(at) case final g?) onTap(g);
        },
        child: map,
      );
    }
    return ExcludeSemantics(child: map);
  }

  /// The muscle at [point] of the picture or close to it.
  @visibleForTesting
  static MuscleGroup? muscleAt(Offset point) {
    final back = point.dx > _whole.center.dx;
    final at = Offset((point.dx - (back ? _backAt : _frontAt)).abs(), point.dy);
    const reach = 7.0;
    MuscleGroup? near;
    var best = reach;
    for (final m in _muscles) {
      if (m.back != back) continue;
      for (final p in m.paths) {
        if (p.contains(at)) return m.group;
        for (var r = 1.0; r < best; r++) {
          final touched = [
            for (var i = 0; i < 12; i++)
              at + Offset.fromDirection(i * 3.1416 / 6, r),
          ].any(p.contains);
          if (touched) {
            best = r;
            near = m.group;
          }
        }
      }
    }
    return near;
  }
}

/// The share of the accent that a helping muscle gets.
const _helping = 0.5;

/// The muscles on the map that [group] stands for.
Set<MuscleGroup> _single(MuscleGroup? group) => switch (group) {
  null || MuscleGroup.other => {},
  MuscleGroup.arms => {
    MuscleGroup.biceps,
    MuscleGroup.triceps,
    MuscleGroup.forearms,
  },
  MuscleGroup.legs => {
    MuscleGroup.quads,
    MuscleGroup.hamstrings,
    MuscleGroup.glutes,
    MuscleGroup.calves,
  },
  MuscleGroup.fullBody => {for (final m in _muscles) m.group},
  _ => {group},
};

class _ToneTween extends Tween<List<double>?> {
  _ToneTween({super.end});

  @override
  List<double>? lerp(double t) => begin == null || end == null
      ? end
      : [
          for (var i = 0; i < end!.length; i++)
            ui.lerpDouble(begin![i], end![i], t)!,
        ];
}

class _BodyPainter extends CustomPainter {
  const _BodyPainter(
    this.tones, {
    required this.view,
    required this.skin,
    required this.muscle,
    required this.accent,
    required this.pale,
  });

  /// For each of [_muscles]: 0 at rest, [_helping], 1 for the main one.
  final List<double> tones;
  final Rect view;
  final Color skin;
  final Color muscle;
  final Color accent;
  final Color pale;

  Color _color(double tone) => tone <= _helping
      ? Color.lerp(muscle, pale, tone / _helping)!
      : Color.lerp(pale, accent, (tone - _helping) / (1 - _helping))!;

  /// Fills a shape and rounds its corners.
  static void _shape(Canvas canvas, Path path, Color color, double round) {
    canvas
      ..drawPath(path, Paint()..color = color)
      ..drawPath(
        path,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = round
          ..strokeJoin = StrokeJoin.round,
      );
  }

  void _half(Canvas canvas, {required bool back}) {
    for (final p in _silhouette) {
      _shape(canvas, p, skin, 0.6);
    }
    for (final (i, m) in _muscles.indexed) {
      if (m.back != back) continue;
      for (final p in m.paths) {
        _shape(canvas, p, _color(tones[i]), 2);
      }
    }
  }

  void _body(Canvas canvas, {required bool back}) {
    _half(canvas, back: back);
    canvas
      ..save()
      ..scale(-1, 1);
    _half(canvas, back: back);
    canvas.restore();
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..clipRect(Offset.zero & size)
      ..scale(size.height / view.height)
      ..translate(-view.left, -view.top);
    canvas.translate(BodyMap._frontAt, 0);
    _body(canvas, back: false);
    canvas.translate(BodyMap._backAt - BodyMap._frontAt, 0);
    _body(canvas, back: true);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_BodyPainter old) =>
      !const ListEquality<double>().equals(old.tones, tones) ||
      old.view != view ||
      old.skin != skin ||
      old.muscle != muscle ||
      old.accent != accent ||
      old.pale != pale;
}

/// A smooth outline through the points of [d], "x y x y …". A "!" after a point
/// keeps it a corner.
Path _outline(String d) {
  final t = d.split(' ');
  final points = [
    for (var i = 0; i < t.length; i += 2)
      (
        at: Offset(
          double.parse(t[i]),
          double.parse(t[i + 1].replaceFirst('!', '')),
        ),
        corner: t[i + 1].endsWith('!'),
      ),
  ];
  final n = points.length;
  Offset direction(int i) {
    if (points[i].corner) return Offset.zero;
    final along = points[(i + 1) % n].at - points[(i - 1) % n].at;
    return along / along.distance;
  }

  final path = Path()..moveTo(points.first.at.dx, points.first.at.dy);
  for (var i = 0; i < n; i++) {
    final from = points[i].at;
    final to = points[(i + 1) % n].at;
    final reach = (to - from).distance / 3;
    final a = from + direction(i) * reach;
    final b = to - direction((i + 1) % n) * reach;
    path.cubicTo(a.dx, a.dy, b.dx, b.dy, to.dx, to.dy);
  }
  return path..close();
}

/// One half of a body 218 tall, with x as the distance from its middle: ear,
/// head, trunk with leg, and arm. The other half mirrors it.
final _silhouette = [
  for (final s in const [
    '8.2 12 9.9 11.8 9.7 15.4 8 17.4',
    '0 2! 5.4 3.2 8.5 8 8.5 14.4 6.8 20.6 3.6 24.6 0 25.6!',
    '0 20! 5.8 20.5 6 27.6 9 31.6 16 34 23 36 25.4 44 23.8 54 22 62 19.6 72 '
        '16.8 82 16 90 17.4 98 20 106 21.8 116 21.8 127 20 139 18 150 18.6 158 '
        '20 167 19.2 178 16.8 190 15.4 201 16.8 207 21.2 211.6 20.4 215.6 '
        '13 216 9.4 213.6 9.2 206 9.4 199 8 187 6 174 6.4 163 7.2 152 5.6 141 '
        '2.8 127 0.7 117 0 114.4!',
    '16 36 24 35.4 30.2 38.2 33.4 45 34.6 54 37 63.6 40.4 73 43.4 81 '
        '45.8 90 47.8 98 50.8 102.6 53.4 108.4 54 114.8 52 119 49 118 46.8 113 '
        '45 109.4 43.2 111.8 41.4 109.4 41.8 104.4 42.2 100 38 93 33.2 85.6 '
        '28.8 77.6 25.6 68 23.8 58 20 48',
  ])
    _outline(s),
];

const _forearm =
    '37.4 77 40.8 81.4 43.2 89 44.8 96.4 43.2 96.8 39 90.4 34.8 83.4 '
    '33.6 78.6';

/// As few shapes as a muscle needs to be recognized, with even gaps.
final _muscles = [
  for (final (group, back, shapes) in const [
    (
      MuscleGroup.shoulders,
      false,
      [
        '21.6 39 26.6 38.4 30.8 42 32.2 48.4 31.8 53.4 28.9 52.8 25.8 48.8 '
            '23.6 43.6',
      ],
    ),
    (
      MuscleGroup.chest,
      false,
      [
        '1.9 43! 7 41.2 13.6 41.2 18.6 43.4 21.6 48.8 21.8 54.8 18.2 58.8 '
            '12.6 60.2 6.6 59.6 1.9 57.4!',
      ],
    ),
    (
      MuscleGroup.biceps,
      false,
      [
        '27.6 57.4 31.6 58.4 34.6 64.6 36.2 71 34.6 74.4 31.2 72.2 '
            '28.4 65.6',
      ],
    ),
    (
      MuscleGroup.core,
      false,
      [
        '1.9 64.6! 6.6 64.4 8.9 66.2 8.9 69.8 6.8 71.6 1.9 71.6!',
        '1.9 75.4! 6.8 75.3 8.9 77 8.8 80.6 6.6 82.4 1.9 82.4!',
        '1.9 86.2! 6.4 86.1 8.4 88 7.8 94.4 5.4 101.6 1.9 107!',
        '12.8 66 16.6 63.2 19.8 63 18.8 71 16.2 80.4 14.8 88.4 15.6 96.4 '
            '12.8 95 11.8 86 12.2 75',
      ],
    ),
    (MuscleGroup.forearms, false, [_forearm]),
    (
      MuscleGroup.quads,
      false,
      [
        '14.4 106.2 18 107 19.9 115 19.9 126.6 18.2 138 16 145.4 13.8 143.4 '
            '11.8 133 10.4 121 11.2 111.6',
        '5 121.6 7.4 128 9.6 136.6 10.6 144.8 9.2 147.4 7.2 141 5.2 131',
      ],
    ),
    (
      MuscleGroup.calves,
      false,
      [
        '12.6 157 16.4 159.6 17.9 167.4 16.8 178 14.6 187.4 12.4 187.4 '
            '9.8 178 8.2 168 9.2 160',
      ],
    ),
    (
      MuscleGroup.back,
      true,
      [
        '1.8 28.8! 4 30 7 34.8 13 37.6 18 40.4 15 44.6 10.4 51.6 6 62.6 '
            '1.8 73.6!',
        '18.6 49.4 21.8 53.6 21.2 62 18.8 72 15.6 82 12 89 8.4 85.4 6 77.4 '
            '7.4 68.4 10.6 59 14.4 51.8',
        '1.8 79.4! 3.8 82.6 6.2 90 9 95.6 7.6 98.8 4.4 100.6 1.8 103.2!',
      ],
    ),
    (
      MuscleGroup.shoulders,
      true,
      [
        '23 38.8 28 39.6 31.4 45 32.2 54.4 28.6 52.4 24 48.4 20.4 45.4 '
            '20.6 41.2',
      ],
    ),
    (
      MuscleGroup.triceps,
      true,
      ['27 56.4 31.6 58 34.8 64.6 36.4 71.6 34.4 74 31 71.4 28.2 64.8'],
    ),
    (MuscleGroup.forearms, true, [_forearm]),
    (
      MuscleGroup.glutes,
      true,
      [
        '1.8 108.6! 5 104.2 11 101.8 17 103.4 19.8 109.6 18.8 117.4 '
            '13 121.4 6 120.8 1.8 116!',
      ],
    ),
    (
      MuscleGroup.hamstrings,
      true,
      [
        '13.4 126.4 18.4 125 19 134 17.4 143.6 15.6 148.6 13.8 144.6 '
            '13.2 135',
        '4.8 125 9 126.4 9.6 136 10 146 8.6 147.6 7 140 5.2 131.4',
      ],
    ),
    (
      MuscleGroup.calves,
      true,
      [
        '14.2 156.6 17 158.8 18 166.6 16.8 177 14.6 176.6 14 166',
        '10.2 156.6 8.2 159.4 7.9 167.6 9.6 178.4 10.8 177 10.4 166',
      ],
    ),
  ])
    (group: group, back: back, paths: [for (final s in shapes) _outline(s)]),
];
