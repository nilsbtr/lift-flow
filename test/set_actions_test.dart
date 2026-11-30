import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lift_flow/theme/app_theme.dart';
import 'package:lift_flow/theme/tokens.dart';
import 'package:lift_flow/widgets/set_actions.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  // The widths only mean something with the real font.
  setUpAll(() async {
    final loader = FontLoader(Fonts.body)
      ..addFont(rootBundle.load('assets/fonts/NunitoSans-Bold.ttf'));
    await loader.load();
  });

  for (final (width, scale) in [(320.0, 1.0), (411.0, 1.0), (320.0, 2.0)]) {
    testWidgets('set buttons never wrap their text, $width dp ×$scale', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark(),
          builder: (context, child) => MediaQuery.withClampedTextScaling(
            minScaleFactor: scale,
            maxScaleFactor: scale,
            child: child!,
          ),
          home: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              // A card between the screen’s side padding.
              width: width - 32,
              child: SetActions(onAdd: () {}, onWarmup: () {}),
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      final line = tester.getSize(find.text('Add set')).height;
      expect(tester.getSize(find.text('Add warm-up')).height, line);
      final sameRow =
          tester.getCenter(find.text('Add set')).dy ==
          tester.getCenter(find.text('Add warm-up')).dy;
      expect(sameRow, scale == 1);
    });
  }
}
