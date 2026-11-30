import 'dart:math' as math;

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

  testWidgets('every card type shows its title and lines in the same styles', (
    tester,
  ) async {
    TextStyle style(String s) => tester.widget<Text>(find.text(s)).style!;
    await pump(
      tester,
      const Column(
        children: [
          ChartCard(
            title: 'Chart',
            caption: 'Note',
            child: StatText('80 kg', label: 'Heaviest'),
          ),
          CardHeading('Push day', support: 'Bench press', caption: 'Today'),
        ],
      ),
    );
    final text = CardText.of(tester.element(find.text('Chart')));
    expect(style('Chart'), text.title);
    expect(style('Push day'), text.title);
    expect(style('80 kg'), text.stat);
    expect(style('Bench press'), text.support);
    for (final s in ['Note', 'Heaviest', 'Today']) {
      expect(style(s), text.caption);
    }
  });

  test('card text has bundled weights and a clear size order in both themes', () {
    for (final theme in [AppTheme.light(), AppTheme.dark()]) {
      final text = theme.extension<CardText>()!;
      final sizes = [text.stat, text.title, text.item, text.body, text.caption];
      for (var i = 1; i < sizes.length; i++) {
        expect(sizes[i].fontSize, lessThan(sizes[i - 1].fontSize!));
      }
      for (final s in [...sizes, text.value, text.support, text.label, text.tag]) {
        expect(s.fontStyle, isNot(FontStyle.italic));
        expect(s.fontFeatures, Fonts.tabular);
      }
      expect(text.support.color, theme.extension<LiftColors>()!.muted);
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

  test('a pressed card keeps its text readable', () {
    double contrast(Color a, Color b) {
      final (la, lb) = (a.computeLuminance(), b.computeLuminance());
      return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
    }

    for (final (name, theme) in [
      ('light', AppTheme.light()),
      ('dark', AppTheme.dark()),
      ('black', AppTheme.dark(pureBlack: true)),
      for (final b in Brightness.values)
        (
          'dynamic ${b.name}',
          AppTheme.dynamicTheme(
            ColorScheme.fromSeed(seedColor: Colors.teal, brightness: b),
          ),
        ),
    ]) {
      final surface = theme.colorScheme.surface;
      final pressed = Color.alphaBlend(
        theme.splashColor,
        Color.alphaBlend(theme.highlightColor, surface),
      );
      expect(pressed, isNot(surface), reason: name);
      final muted = theme.extension<LiftColors>()!.muted;
      expect(contrast(muted, pressed), greaterThan(3.5), reason: name);
      expect(
        contrast(theme.colorScheme.onSurface, pressed),
        greaterThan(7),
        reason: name,
      );
    }
  });
}
