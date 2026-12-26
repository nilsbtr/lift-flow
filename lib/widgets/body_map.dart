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
  }) : closeUp = false;

  /// Only the part of the body where [main] is, for a small space.
  const BodyMap.closeUp({
    super.key,
    this.main,
    this.help = const {},
    required this.height,
    this.ground,
  }) : onTap = null,
       closeUp = true;

  final MuscleGroup? main;
  final Set<MuscleGroup> help;
  final double height;
  final ValueChanged<MuscleGroup>? onTap;
  final bool closeUp;

  /// The color behind it, a card unless given.
  final Color? ground;

  /// Two bodies side by side.
  static const _whole = Rect.fromLTWH(2, 0, 194, 218);
  static const _backAt = 98.0;

  Rect get _view {
    if (!closeUp) return _whole;
    final m = _muscles.firstWhereOrNull((m) => _single(main).contains(m.group));
    if (m == null) return const Rect.fromLTWH(8, 18, 84, 84);
    final box = [for (final p in m.paths) p.getBounds()]
        .reduce((a, b) => a.expandToInclude(b));
    final top = (box.center.dy - 42).clamp(0.0, _whole.height - 84);
    return Rect.fromLTWH(m.back ? _backAt + 8 : 8, top, 84, 84);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final lift = LiftColors.of(context);
    final ground = this.ground ?? scheme.surface;
    final view = _view;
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
          // Stronger than in a drawing: small muscles have little to show.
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
    _shape(canvas, _silhouette, skin, 2.5);
    for (final (i, m) in _muscles.indexed) {
      if (m.back != back) continue;
      for (final p in m.paths) {
        _shape(canvas, p, _color(tones[i]), 1.6);
      }
    }
  }

  void _body(Canvas canvas, {required bool back}) {
    canvas.drawOval(
      const Rect.fromLTRB(41.2, 2, 58.8, 23.2),
      Paint()..color = skin,
    );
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

/// Reads the path commands M, L, H, V, C and Z with absolute numbers.
Path _path(String d) {
  final path = Path();
  var at = Offset.zero;
  for (final m in RegExp('([MLHVCZ])([^MLHVCZ]*)').allMatches(d)) {
    final n = [
      for (final x in RegExp(r'[\d.]+').allMatches(m[2]!)) double.parse(x[0]!),
    ];
    switch (m[1]) {
      case 'M':
        at = Offset(n[0], n[1]);
        path.moveTo(at.dx, at.dy);
      case 'C':
        for (var i = 0; i < n.length; i += 6) {
          path.cubicTo(n[i], n[i + 1], n[i + 2], n[i + 3], n[i + 4], n[i + 5]);
          at = Offset(n[i + 4], n[i + 5]);
        }
      case 'Z':
        path.close();
      case final c:
        at = switch (c) {
          'H' => Offset(n[0], at.dy),
          'V' => Offset(at.dx, n[0]),
          _ => Offset(n[0], n[1]),
        };
        path.lineTo(at.dx, at.dy);
    }
  }
  return path;
}

/// The right half of a body 100 wide and 218 tall. The left one mirrors it.
final _silhouette = _path(
  'M50 20H55.4L55.8 28.5C57.8 33.8 66.5 35 73 38C79.5 41 82.5 47 82.5 55'
  'L83.5 67C85.5 77 88.5 85 90 95L92 107C94 114.5 93 121.5 89.5 122.5'
  'C86 123 85 117 84 111L79.5 97C76.5 89 73.5 81 72.5 71L71 62'
  'C70 71 67.5 80 66.5 88C66.5 95 69.5 102 71.5 110C73.5 126 70.5 143 67.5 156'
  'C70.5 168 69.5 182 65.5 195C65.5 201 71 206 71 210.5C71 214 69 215.5 66 215.5'
  'H60C57.5 215.5 56.8 213.5 57 210.5C57.5 205 58 200 57.8 194'
  'C56 182 54.8 168 56.5 156C55.5 142 52.5 130 50.5 119H50Z',
);

const _delt =
    'M66.5 37.5C74 38.5 80 44 80 54C76.5 53.5 74 51 72.3 47.5'
    'C70.5 43.5 69 40 66.5 37.5Z';
const _forearm =
    'M77.8 79.5C80.3 78 82 76 82.5 73C85 83 88 93 89.3 104.5L85 106.5'
    'C82 97 78.8 90 77.8 79.5Z';

/// The first entry of a muscle is the side that shows it best.
final _muscles = [
  for (final (group, back, shapes) in const [
    (MuscleGroup.shoulders, false, [_delt]),
    (MuscleGroup.shoulders, true, [_delt]),
    (
      MuscleGroup.chest,
      false,
      [
        'M51.8 41.5C57 38 64.5 38 68.8 43.5C71.5 48.5 69.5 55.5 63 57.8'
            'C58 59.3 53 57.5 51.8 54.5Z',
      ],
    ),
    (
      MuscleGroup.biceps,
      false,
      [
        'M73.8 56C77 57.5 79.8 58.5 80.2 64.5C80.5 70 79.8 73.5 78 75'
            'C75.5 72.5 73.5 65 73.8 56Z',
      ],
    ),
    (
      MuscleGroup.core,
      false,
      [
        'M51.8 62.5H57.8C58.8 65 59.2 68 59.2 71H51.8Z',
        'M51.8 74.5H59.2C59.2 77.5 59 80.5 58.7 83.5H51.8Z',
        'M51.8 87H58.3C57.9 90.5 57.3 94 56.5 97H51.8Z',
        'M51.8 100.5H55.5C54.5 104 53.3 107 51.8 110Z',
        'M62.2 62C64.8 61.3 67 60 68.5 58.5C68 68.5 65.5 77 64.3 86'
            'C64.3 91.5 65.5 95.5 66.8 99.5C64.5 99 62 98.2 60.3 97.2'
            'C61.8 86 63 74 62.2 62Z',
      ],
    ),
    (MuscleGroup.forearms, false, [_forearm]),
    (MuscleGroup.forearms, true, [_forearm]),
    (
      MuscleGroup.quads,
      false,
      [
        'M62.3 110.5C67 109.5 70 113 70.5 119C71.5 131 69 142 66.5 149.5'
            'C64.5 151.5 62.8 149.5 62.3 146.5C61 136 60.5 122 62.3 110.5Z',
        'M58.5 113.5C57.3 125 58 138 59 148C57.5 148 56.5 145.5 56 143'
            'C54.5 134.5 52.5 127 52 120.5C54 118.5 56.5 116 58.5 113.5Z',
      ],
    ),
    (
      MuscleGroup.back,
      true,
      [
        'M51.8 30.5C55.5 34.5 61 36.5 65 39C62.5 47.5 57 57 51.8 68Z',
        'M69.3 53C71 60 70.5 67 68.5 73.5C65.5 81 60.5 85.5 55.5 88.5'
            'C54 84 53.5 79.5 54 75C59 67.5 64.5 61 69.3 53Z',
        'M51.8 93.5C56 92.5 60 90.5 63.5 88C64 91.5 64.8 94.5 65.5 97'
            'C60.5 98 55.5 100 51.8 103.5Z',
      ],
    ),
    (
      MuscleGroup.triceps,
      true,
      [
        'M73.5 55C77.5 56 80 59.5 80.2 66C80.3 71.5 79 74.5 77 74.5'
            'C74 70 72.8 62 73.5 55Z',
      ],
    ),
    (
      MuscleGroup.glutes,
      true,
      [
        'M51.8 108C57.5 101 66 102 69.5 110C71 119.5 66.5 125 60 125'
            'C55 125 51.8 121.5 51.8 117.5Z',
      ],
    ),
    (
      MuscleGroup.hamstrings,
      true,
      [
        'M62.8 129.5C66 129.5 69 128 71 125.5C71.5 137 69 146.5 67 154'
            'C64.5 152.5 63.3 151.5 62.8 149.5Z',
        'M59.3 129.3C57 129 55 128.2 53.5 127C54 136.5 56 146 57.7 154.5'
            'C58.8 153.2 59.3 151.5 59.3 149.5Z',
      ],
    ),
    (
      MuscleGroup.calves,
      true,
      [
        'M64.3 159.5C66.5 160 68 161.5 68.2 164.5C69.5 173 68 180 65.5 185'
            'C64 180 63.8 170 64.3 159.5Z',
        'M61.3 159.5C59 160.5 57.8 162.5 57.7 165.5C57.2 173 58.5 180 61 184'
            'C62 178 62 169 61.3 159.5Z',
      ],
    ),
  ])
    (group: group, back: back, paths: [for (final s in shapes) _path(s)]),
];
