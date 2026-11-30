import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lift_flow/data/enums.dart';
import 'package:lift_flow/domain/loading.dart';
import 'package:lift_flow/theme/app_theme.dart';
import 'package:lift_flow/theme/tokens.dart';
import 'package:lift_flow/widgets/bar_view.dart';
import 'package:material_ui/material_ui.dart';

/// Pixels per dp of the rendered picture.
const _ratio = 8.0;

void main() {
  // Centering only means something with the real font.
  setUpAll(() async {
    final loader = FontLoader(Fonts.body)
      ..addFont(rootBundle.load('assets/fonts/NunitoSans-Bold.ttf'));
    await loader.load();
  });

  /// How far the label of the only plate is from the plate's center, in dp at
  /// zoom 1, for the plates on the left and on the right.
  Future<List<Offset>> offsets(
    WidgetTester tester,
    double kg, {
    required ThemeData theme,
    required double scale,
  }) async {
    final key = GlobalKey();
    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        builder: (context, child) => MediaQuery.withClampedTextScaling(
          minScaleFactor: scale,
          maxScaleFactor: scale,
          child: child!,
        ),
        home: Center(
          child: RepaintBoundary(
            key: key,
            child: BarView(load: PlateLoad([kg], 0), unit: WeightUnit.kg),
          ),
        ),
      ),
    );
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final (image, bytes) = (await tester.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: _ratio);
      return (image, (await image.toByteData())!);
    }))!;
    Color at(int x, int y) {
      final i = (y * image.width + x) * 4;
      return Color.fromARGB(
        bytes.getUint8(i + 3),
        bytes.getUint8(i),
        bytes.getUint8(i + 1),
        bytes.getUint8(i + 2),
      );
    }

    final px = _ratio * scale;
    final width = image.width / px;
    final height = image.height / px;
    final out = <Offset>[];
    // 4 dp of collar beside the 40 dp shaft, then 14 dp of plate.
    for (final left in [(width - 40) / 2 - 4 - 14, (width + 40) / 2 + 4]) {
      // The smallest plate is 28 dp high.
      final area = Rect.fromLTWH(left + 0.75, height / 2 - 13, 12.5, 26);
      final ground = at(((left + 0.4) * px).round(), (height / 2 * px).round());
      final ink = ground.computeLuminance() > 0.179
          ? Colors.black
          : Colors.white;
      double distance(Color a, Color b) =>
          (a.r - b.r).abs() + (a.g - b.g).abs() + (a.b - b.b).abs();
      var (x0, y0, x1, y1) = (1 << 30, 1 << 30, -1, -1);
      for (var y = (area.top * px).round(); y < area.bottom * px; y++) {
        for (var x = (area.left * px).round(); x < area.right * px; x++) {
          final c = at(x, y);
          if (distance(c, ink) > distance(c, ground)) continue;
          (x0, y0) = (math.min(x0, x), math.min(y0, y));
          (x1, y1) = (math.max(x1, x), math.max(y1, y));
        }
      }
      expect(x1, greaterThan(x0), reason: 'no label for $kg');
      out.add(
        Offset((x0 + x1 + 1) / 2, (y0 + y1 + 1) / 2) / px -
            Offset(left + 7, height / 2),
      );
    }
    image.dispose();
    return out;
  }

  // The short ones are upright, the others run along the plate.
  for (final kg in [25.0, 20.0, 15.0, 10.0, 5.0, 2.5, 1.25]) {
    testWidgets('the label of a $kg kg plate is in its center', (tester) async {
      for (final (name, theme) in [
        ('light', AppTheme.light()),
        ('dark', AppTheme.dark()),
      ]) {
        for (final scale in [1.0, 1.5]) {
          final both = await offsets(tester, kg, theme: theme, scale: scale);
          for (final (side, o) in [('left', both[0]), ('right', both[1])]) {
            final reason = '$name ×$scale $side: $o';
            expect(o.dx.abs(), lessThan(0.35), reason: reason);
            expect(o.dy.abs(), lessThan(0.35), reason: reason);
          }
        }
      }
    });
  }
}
