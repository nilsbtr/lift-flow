import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lift_flow/features/gym/exercise_editor_sheet.dart';
import 'package:lift_flow/theme/app_theme.dart';
import 'package:material_ui/material_ui.dart';

Widget host() => ProviderScope(
  child: MaterialApp(
    theme: AppTheme.light(),
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context)
          .copyWith(textScaler: const TextScaler.linear(2)),
      child: child!,
    ),
    home: Builder(
      builder: (context) => Scaffold(
        body: Center(
          child: FilledButton(
            onPressed: () => unawaited(showExerciseEditor(context)),
            child: const Text('Open'),
          ),
        ),
      ),
    ),
  ),
);

void main() {
  testWidgets('new exercise needs a muscle group (narrow, large text)', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(host());
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, 'Zercher thing');
    expect(find.text('Pick the main muscle'), findsNothing);
    // Only the default type and equipment are preselected.
    expect(
      [
        for (final c in tester.widgetList<ChoiceChip>(find.byType(ChoiceChip)))
          if (c.selected) (c.label as Text).data,
      ],
      ['Weights', 'None'],
    );

    Future<void> tap(Finder f) async {
      await tester.ensureVisible(f);
      await tester.pumpAndSettle();
      await tester.tap(f);
      await tester.pumpAndSettle();
    }

    await tap(find.text('Create'));
    expect(find.text('Pick the main muscle'), findsOneWidget);
    expect(find.text('New exercise'), findsOneWidget);

    await tap(find.text('Main muscle'));
    expect(find.text('LEGS'), findsOneWidget);
    expect(find.text('Arms'), findsNothing, reason: 'legacy group');
    await tap(find.widgetWithText(ListTile, 'Quads'));
    expect(find.text('Pick the main muscle'), findsNothing);
    expect(find.text('Quads'), findsOneWidget);
    expect(tester.testTextInput.isVisible, isFalse, reason: 'keyboard');

    await tap(find.text('Also works'));
    // The main muscle is not offered as a secondary one.
    expect(find.text('Front of the thigh'), findsNothing);
    expect(find.text('Full body'), findsNothing);
    await tap(find.widgetWithText(ListTile, 'Glutes'));
    await tap(find.widgetWithText(ListTile, 'Hamstrings'));
    await tap(find.text('Done'));
    expect(find.text('Hamstrings, Glutes'), findsOneWidget);

    // Making a secondary muscle the main one drops it from the others.
    await tap(find.text('Main muscle'));
    await tap(find.widgetWithText(ListTile, 'Glutes'));
    expect(find.text('Hamstrings, Glutes'), findsNothing);
    expect(find.text('Hamstrings'), findsOneWidget);

    // The questions about pairs and sides are separate.
    expect(find.text('Each of two'), findsNothing);
    expect(find.text('Reps per side'), findsOneWidget);
    await tap(find.widgetWithText(ChoiceChip, 'Dumbbell'));
    expect(find.text('Reps per side'), findsOneWidget);
    ChoiceChip chip(String label) =>
        tester.widget(find.widgetWithText(ChoiceChip, label));
    expect(chip('Each of two').selected, isTrue, reason: 'the usual way');
    await tap(find.widgetWithText(ChoiceChip, 'Total'));
    expect(find.text('One dumbbell, or two added up.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
