import 'package:flutter_test/flutter_test.dart';
import 'package:lift_flow/theme/app_theme.dart';
import 'package:lift_flow/theme/tokens.dart';
import 'package:lift_flow/widgets/charts/chart_card.dart';
import 'package:lift_flow/widgets/common.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  Future<Rect> pump(WidgetTester tester, Widget card, {double scale = 1}) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        builder: (context, child) => MediaQuery.withClampedTextScaling(
          minScaleFactor: scale,
          maxScaleFactor: scale,
          child: child!,
        ),
        home: Scaffold(body: ListView(children: [card])),
      ),
    );
    return tester.getRect(find.byType(FlatCard));
  }

  testWidgets('a chart card insets its title the same with any header', (
    tester,
  ) async {
    for (final (trailing, action) in [
      (null, null),
      (const Tag('4-week streak', color: Colors.green), null),
      (null, TextButton(onPressed: () {}, child: const Text('Log'))),
    ]) {
      final card = await pump(
        tester,
        ChartCard(
          title: 'Trend',
          trailing: trailing,
          action: action,
          caption: 'Caption',
          child: const SizedBox(height: 20),
        ),
      );
      final title = tester.getRect(find.text('Trend'));
      expect(title.left - card.left, Space.lg);
      expect(title.top - card.top, closeTo(Space.md, 1));
      final caption = tester.getRect(find.text('Caption'));
      expect(card.bottom - caption.bottom, Space.md);
      if (action != null) {
        final label = tester.getRect(find.text('Log'));
        expect(card.right - label.right, closeTo(Space.lg, 1));
      }
    }
  });

  testWidgets('a chart card keeps its title padding with large text', (
    tester,
  ) async {
    final card = await pump(
      tester,
      const ChartCard(title: 'Trend', child: SizedBox(height: 20)),
      scale: 2,
    );
    final title = tester.getRect(find.text('Trend'));
    expect(title.top - card.top, closeTo(Space.md, 1));
  });
}
