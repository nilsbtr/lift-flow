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
  static const _whole = Rect.fromLTWH(2, 0, 194, 218);
  static const _backAt = 98.0;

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
    final x = point.dx - (back ? _backAt : 0);
    // The halves are drawn once and mirrored.
    final at = Offset(x < 50 ? 100 - x : x, point.dy);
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
        _shape(canvas, p, _color(tones[i]), 0.8);
      }
    }
  }

  void _body(Canvas canvas, {required bool back}) {
    _half(canvas, back: back);
    canvas
      ..save()
      ..translate(100, 0)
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
    _body(canvas, back: false);
    canvas.translate(BodyMap._backAt, 0);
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

/// The right half of a body 100 wide and 218 tall: ear, head, trunk with leg,
/// and arm. The left one mirrors it.
final _silhouette = [
  for (final s in const [
    '58 11.8 59.8 11.6 59.6 15 58 17.4',
    '50 1.8! 55.4 3.2 58.4 8.4 58.4 14.6 56.9 20.6 54 25 50 26.6!',
    '50 20! 55 21 55.4 28 58.4 33 66 36.2 73 38.8 77 46 74.4 56 72.8 65 '
        '70.6 75.5 67.8 85.5 67 92.5 68.8 100.5 71.6 108.5 73 118.5 72.4 131 '
        '70.2 145 67.8 156 68.6 164 70.4 172.5 69.6 183 65.8 195.5 63.8 203.5 '
        '65.8 208.4 69.6 212.4 68.4 215.6 61.6 216 57.8 213.8 57.7 206 57.7 199 '
        '56.3 189 54 176 54.4 165 55 156.5 53.6 146 51.8 130 50.7 119 50 115.5!',
    '66 37 75 38.6 81.4 43.4 84 52 84.6 62.6 87 72 90.4 83 92.9 94 94 103.5 '
        '95.8 109.5 96.2 116.5 94.8 123 92.2 125.4 90 122.4 89.2 116.5 '
        '87.4 118.2 86 115.8 86.8 110 87.4 104.6 83.4 95.4 78.6 86.4 75.2 77 '
        '73.6 67 72.4 57 68 48',
  ])
    _outline(s),
];

const _forearm = [
  '85 74.6 87.4 80 89.9 88.4 91.4 97.6 90 98.6 87.4 91.6 84.8 84 84 78',
  '79.4 80.4 82.2 82.8 85.4 91 88.4 101 87 100.8 83 92.6 80 85.6',
];

final _muscles = [
  for (final (group, back, shapes) in const [
    (
      MuscleGroup.back,
      false,
      ['56.8 31.4 60 34.6 66.6 37.4 62.6 38.6 58.4 37.6'],
    ),
    (
      MuscleGroup.shoulders,
      false,
      [
        '68.6 39.8 75 40.2 80 44.6 82.2 51.8 82.4 58.6 79.4 56.4 75.6 51.2 '
            '71.8 45.2',
      ],
    ),
    (
      MuscleGroup.chest,
      false,
      [
        '51 43.4! 55.4 41.4 62.4 41 68.6 43.2 72.6 49 73.2 55.2 69.6 59.6 '
            '63 61.8 56.4 61.2 51 58.6!',
      ],
    ),
    (
      MuscleGroup.biceps,
      false,
      ['75.2 57.6 78.8 59.2 82 63.4 82.8 70.4 81.6 77.4 78.6 76 76 69.2'],
    ),
    (
      MuscleGroup.core,
      false,
      [
        '51 64.4! 56 64.2 59 66 59.2 69.6 56.6 71.8 51 71.8!',
        '51 74! 56.4 73.9 59.4 75.6 59.4 79 56.8 81.1 51 81.1!',
        '51 83.3! 56.6 83.2 59.3 84.8 59.1 88.4 56.4 90.4 51 90.4!',
        '51 92.6! 56.2 92.5 58.6 94.4 57.6 99.6 54.8 105.6 51 111!',
        '70.6 63.2 70 72 67.4 81.4 65.2 89.8 66.4 98 64.2 99.4 61.4 95 '
            '61.4 84 61.6 74 63.4 66.6 67.2 64.4',
      ],
    ),
    (MuscleGroup.forearms, false, _forearm),
    (
      MuscleGroup.quads,
      false,
      [
        '66.8 107.4 70.4 114 71.4 124 70.4 137 67.8 149 65.8 146.6 66 133 '
            '65.6 118',
        '61.6 109.4 64 114.4 64.5 126 64.2 138 62.8 147 60.8 138.6 59 126 '
            '59.2 115',
        '56.8 131.6 58.6 139 60.6 148.6 59.4 154 57 151 55.6 141.4',
        '53 119 56.8 113 57.3 120 56.3 128.4 54.2 127',
      ],
    ),
    (
      MuscleGroup.calves,
      false,
      [
        '66.8 164.6 68.4 173 67.2 183.6 65.6 189 65.2 177.6',
        '56.6 167 58.6 175.4 59.6 187 58.2 185.6 56.2 176',
      ],
    ),
    (
      MuscleGroup.back,
      true,
      [
        '51 26! 53.8 28 55.8 33.4 61 37.2 68 39.8 66.4 43 61.4 48 57.4 56.6 '
            '54.4 67 51 76.4!',
        '66.6 46 70.4 50 73.6 55.2 70.6 58.4 64.6 60 59.8 59.6 61.4 53.6',
        '72 60.4 71.4 68 69 77.4 66 86.4 62.4 93.2 58.4 93.4 56 86 '
            '55.8 75.6 58 66 64.8 62.4',
        '51 80! 53 82.8 54.4 89 57 95.4 59 100 56 104 51 108.8!',
      ],
    ),
    (
      MuscleGroup.shoulders,
      true,
      [
        '70.8 40.6 76.4 41 81 45.4 82.8 52.4 82.8 58.8 78.2 55 73.6 50 '
            '69 45',
      ],
    ),
    (
      MuscleGroup.triceps,
      true,
      [
        '75 57.2 77.8 59.4 78.9 66.4 79 75 77 73.4 75.2 65.4',
        '80 59.6 82.4 63.8 83.4 69.8 82.6 75.4 81 73.4 80.4 66.6',
      ],
    ),
    (MuscleGroup.forearms, true, _forearm),
    (
      MuscleGroup.glutes,
      true,
      [
        '51.2 112! 55 106.2 61.8 103.6 68.4 106.4 71.4 114 70 121.8 '
            '63.8 126 56.2 125.2 51.2 120.4!',
      ],
    ),
    (
      MuscleGroup.hamstrings,
      true,
      [
        '63.6 130 67.4 128.4 70.4 127.2 70.4 137 68.6 148 66.8 156 65 151.4 '
            '63.6 141.4',
        '53.8 127.2 57.4 129.2 61.5 130.2 61.8 140 60.6 150 58.2 157 '
            '56.4 149 54.8 138',
      ],
    ),
    (
      MuscleGroup.calves,
      true,
      [
        '63.2 161.4 66.2 162 68.8 167.6 69 176 67 184 64.2 182 63 172',
        '61.2 161.4 58 162.4 55.8 168 55.6 176.6 57.9 185.6 60.6 184 '
            '61.6 173',
      ],
    ),
  ])
    (group: group, back: back, paths: [for (final s in shapes) _outline(s)]),
];
