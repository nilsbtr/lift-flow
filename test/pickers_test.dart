import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lift_flow/data/database.dart';
import 'package:lift_flow/data/exercise_repository.dart';
import 'package:lift_flow/data/settings_repository.dart';
import 'package:lift_flow/domain/exercise_catalog.dart';
import 'package:lift_flow/domain/exercise_search.dart';
import 'package:lift_flow/features/gym/exercise_picker_sheet.dart';
import 'package:lift_flow/features/gym/gym_screen.dart';
import 'package:lift_flow/features/gym/muscle_picker_sheet.dart';
import 'package:lift_flow/providers.dart';
import 'package:lift_flow/theme/app_theme.dart';
import 'package:lift_flow/widgets/picker.dart';
import 'package:lift_flow/widgets/sheets.dart';
import 'package:material_ui/material_ui.dart';

Exercise ex(int id, String name, [MuscleGroup group = MuscleGroup.chest]) =>
    Exercise(
      id: id,
      name: name,
      muscleGroup: group,
      trackingType: TrackingType.weights,
      loadMode: LoadMode.none,
      isArchived: false,
      createdAt: DateTime(2025),
      equipment: Equipment.none,
      perSide: false,
      perDumbbell: false,
      secondaryMuscles: const [],
      takesPlates: false,
      plateEntry: PlateEntry.total,
    );

final library = [
  ex(1, 'Plank', MuscleGroup.core),
  ex(2, 'Bench press'),
  ex(3, 'Romanian deadlift', MuscleGroup.hamstrings),
  ex(4, 'Barbell row', MuscleGroup.back),
];

/// Tall enough for every muscle without scrolling.
const tall = Size(400, 2000);

void main() {
  /// Opens a picker from a button; [result] gets what it returns.
  Future<void> pump(
    WidgetTester tester,
    Future<Object?> Function(BuildContext) open, {
    Map<int, ExerciseUsage> usage = const {},
    void Function(Object?)? result,
    Size size = const Size(400, 800),
    List<Exercise>? own,
    AppDatabase? db,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final settings = db == null
        ? null
        : await tester.runAsync(SettingsRepository(db).get);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          if (db != null) databaseProvider.overrideWithValue(db),
          if (settings != null)
            initialSettingsProvider.overrideWithValue(settings),
          exercisesProvider.overrideWith((ref) => Stream.value(own ?? library)),
          archivedExercisesProvider.overrideWith(
            (ref) => Stream.value([
              ex(5, 'Old plank', MuscleGroup.core).copyWith(isArchived: true),
            ]),
          ),
          exerciseUsageProvider.overrideWith((ref) => Stream.value(usage)),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: FilledButton(
                  onPressed: () async {
                    final r = await open(context);
                    result?.call(r);
                  },
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
  }

  Future<void> search(WidgetTester tester, String text) async {
    await tester.enterText(find.byType(TextField), text);
    await tester.pumpAndSettle();
  }

  testWidgets('archived exercises stay in reach without an active one', (
    tester,
  ) async {
    final settings = (await tester.runAsync(() async {
      final db = AppDatabase(NativeDatabase.memory());
      final s = await SettingsRepository(db).get();
      await db.close();
      return s;
    }))!;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          initialSettingsProvider.overrideWithValue(settings),
          customEquipmentProvider.overrideWithBuild((_, _) => const {}),
          exercisesProvider.overrideWith((ref) => Stream.value(const [])),
          archivedExercisesProvider.overrideWith(
            (ref) =>
                Stream.value([ex(5, 'Old plank').copyWith(isArchived: true)]),
          ),
          exerciseUsageProvider.overrideWith((ref) => Stream.value(const {})),
        ],
        child: MaterialApp(theme: AppTheme.light(), home: const GymScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('No exercises yet'), findsNothing);
    expect(find.text('Old plank'), findsOneWidget);
    expect(find.byTooltip('Search'), findsOneWidget);
  });

  Finder tile(String name) => find.widgetWithText(ListTile, name);

  testWidgets('an exercise already added is shown, not offered', (
    tester,
  ) async {
    await pump(tester, (c) => showExercisePicker(c, exclude: {1}));
    expect(find.text('Add exercises'), findsOneWidget);
    expect(find.text('Plank'), findsNothing);

    await search(tester, 'plank');
    expect(find.text('ALREADY ADDED'), findsOneWidget);
    expect(tester.widget<ListTile>(tile('Plank')).enabled, isFalse);
    // An archived one can't be added either, nor created again.
    expect(find.text('ARCHIVED'), findsOneWidget);
    expect(find.text('Restore it in Gym to use it'), findsOneWidget);
    expect(find.textContaining('Create'), findsNothing);
    await search(tester, 'old plank');
    expect(find.text('Nothing else matches “old plank”'), findsOneWidget);

    await search(tester, 'zzz');
    expect(find.text('No exercises match “zzz”'), findsOneWidget);
    expect(find.text('Create “zzz”'), findsOneWidget);
  });

  testWidgets('a muscle filter says what the search finds elsewhere', (
    tester,
  ) async {
    await pump(tester, (c) => showExercisePicker(c));
    await tester.tap(find.widgetWithText(ChoiceChip, 'Chest'));
    await tester.pumpAndSettle();
    expect(find.text('Barbell row'), findsNothing);

    // Abbreviations rank as they do in Gym.
    await search(tester, 'rdl');
    expect(find.text('Romanian deadlift'), findsNothing);
    expect(find.text('1 more in another muscle group'), findsOneWidget);
    await tester.tap(find.text('Show all'));
    await tester.pumpAndSettle();
    expect(find.text('Romanian deadlift'), findsOneWidget);
    expect(find.text('1 more in another muscle group'), findsNothing);
  });

  testWidgets('a multiple choice waits for Add and keeps the tap order', (
    tester,
  ) async {
    Object? picked = 'open';
    await pump(tester, (c) => showExercisePicker(c), result: (r) => picked = r);
    final addButton = find.widgetWithText(FilledButton, 'Select exercises');
    expect(tester.widget<FilledButton>(addButton).onPressed, isNull);

    await tester.tap(find.text('Barbell row'));
    await tester.tap(find.text('Bench press'));
    await tester.pumpAndSettle();
    // Ticked rows say so to a screen reader, unticked ones too.
    expect(
      tester.getSemantics(tile('Barbell row')),
      isSemantics(isChecked: true, isSelected: true),
    );
    expect(tester.getSemantics(tile('Plank')), isSemantics(isChecked: false));
    await tester.tap(find.text('Add 2'));
    await tester.pumpAndSettle();
    expect(
      [for (final e in picked! as List<Exercise>) e.name],
      ['Barbell row', 'Bench press'],
    );

    // Dismissed, it adds nothing.
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Plank'));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(picked, isNull);
  });

  testWidgets('recent exercises keep the keyboard down', (tester) async {
    await pump(
      tester,
      (c) => pickExercise(c, title: 'Replace Plank', exclude: {1}),
      usage: {4: ExerciseUsage(3, DateTime.now())},
    );
    expect(find.text('Replace Plank'), findsOneWidget);
    expect(find.text('RECENT'), findsOneWidget);
    expect(tester.testTextInput.isVisible, isFalse);
    // A single choice has no boxes and no footer.
    expect(find.byType(SheetFooter), findsNothing);
    expect(tester.widget<ListTile>(tile('Barbell row')).trailing, isNull);
  });

  testWidgets('a replacement starts with the same muscle', (tester) async {
    await pump(
      tester,
      (c) => pickExercise(c, exclude: {2}, group: MuscleGroup.hamstrings),
      usage: {4: ExerciseUsage(3, DateTime.now())},
    );
    final chip = find.widgetWithText(ChoiceChip, 'Hamstrings');
    expect(tester.widget<ChoiceChip>(chip).selected, isTrue);
    expect(tester.getRect(chip).right, lessThanOrEqualTo(400));
    expect(tile('Romanian deadlift'), findsOneWidget);
    expect(tile('Barbell row'), findsNothing);
    expect(tester.testTextInput.isVisible, isFalse);

    // A search looks through all of them, unless a muscle was tapped.
    await search(tester, 'row');
    expect(tile('Barbell row'), findsOneWidget);
    await search(tester, '');
    expect(tile('Barbell row'), findsNothing);
    await tester.tap(chip);
    await search(tester, 'barbell row');
    expect(tile('Barbell row'), findsNothing);
    expect(find.textContaining('in another muscle group'), findsOneWidget);
  });

  testWidgets('a new user picks from the suggestions', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    Object? picked;
    await pump(
      tester,
      (c) => showExercisePicker(c),
      own: const [],
      db: db,
      size: const Size(400, 1400),
      result: (r) => picked = r,
    );
    expect(tester.testTextInput.isVisible, isFalse);
    expect(find.text('Create exercise'), findsOneWidget);
    expect(find.text('SUGGESTIONS'), findsOneWidget);
    expect(find.text('Bench press'), findsOneWidget);

    await tester.tap(find.widgetWithText(ChoiceChip, 'Back'));
    await tester.pumpAndSettle();
    expect(find.text('Bench press'), findsNothing);
    await tester.tap(find.widgetWithText(ChoiceChip, 'All'));
    await tester.pumpAndSettle();

    // A new one is on offer below the matches, but not under a name that is
    // there, however it is spelled.
    await search(tester, 'push');
    expect(
      tester.getTopLeft(find.text('Create “push”')).dy,
      greaterThan(tester.getTopLeft(tile('Push-up')).dy),
    );
    await search(tester, 'pushup');
    expect(find.textContaining('Create'), findsNothing);
    await tester.tap(tile('Push-up'));
    await search(tester, 'bench press');
    await tester.tap(tile('Bench press'));
    await tester.pumpAndSettle();
    expect(await tester.runAsync(db.select(db.exercises).get), isEmpty);
    await tester.tap(find.text('Add 2'));
    await tester.runAsync(pumpEventQueue);
    await tester.pumpAndSettle();
    final got = picked! as List<Exercise>;
    expect([for (final e in got) e.name], ['Push-up', 'Bench press']);
    expect(got.every((e) => e.id > 0), isTrue);
    expect(got.last.equipment, Equipment.barbell);
    expect(got.last.secondaryMuscles, contains(MuscleGroup.triceps));
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(db.close);
  });

  testWidgets('one created on its own is picked right away', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    Object? picked;
    await pump(
      tester,
      (c) => showExercisePicker(c),
      db: db,
      size: tall,
      result: (r) => picked = r,
    );
    Future<void> create(String name) async {
      await search(tester, name);
      await tester.tap(find.text('Create “$name”'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Main muscle'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ListTile, 'Forearms'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Create'));
      await tester.runAsync(pumpEventQueue);
      await tester.pumpAndSettle();
    }

    await create('Zottman');
    expect([for (final e in picked! as List<Exercise>) e.name], ['Zottman']);

    // With others chosen, it joins them.
    picked = null;
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.tap(tile('Plank'));
    await create('Grip thing');
    expect(picked, isNull);
    await tester.tap(find.text('Add 2'));
    await tester.pumpAndSettle();
    expect(
      [for (final e in picked! as List<Exercise>) e.name],
      ['Plank', 'Grip thing'],
    );
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(db.close);
  });

  testWidgets('one created under the name of a chosen suggestion replaces it', (
    tester,
  ) async {
    final db = AppDatabase(NativeDatabase.memory());
    Object? picked;
    await pump(
      tester,
      (c) => showExercisePicker(c),
      db: db,
      size: tall,
      result: (r) => picked = r,
    );
    await search(tester, 'Overhead press');
    await tester.tap(tile('Overhead press'));
    await search(tester, 'Grip thing');
    await tester.tap(find.text('Create “Grip thing”'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Overhead press');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Create'));
    await tester.runAsync(pumpEventQueue);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add 1'));
    await tester.runAsync(pumpEventQueue);
    await tester.pumpAndSettle();
    final e = (picked! as List<Exercise>).single;
    expect((e.name, e.isSuggestion), ('Overhead press', false));
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(db.close);
  });

  test('search words keep their umlauts', () {
    final found = rankExercises([
      ex(1, 'Rückenstrecker'),
      ex(2, 'Beinpresse'),
    ], query: 'rücken').exercises;
    expect([for (final e in found) e.name], ['Rückenstrecker']);
    expect(exerciseKey('Überzüge'), exerciseKey('überzüge'));
    expect(exerciseKey('Überzüge'), isNot(exerciseKey('berzge')));
  });

  test('suggestions leave out what the user has', () {
    final names = [
      for (final e in suggestedExercises([
        ex(1, 'Pushups'),
        ex(2, 'BENCH PRESS'),
      ]))
        e.name,
    ];
    expect(names, isNot(contains('Push-up')));
    expect(names, isNot(contains('Bench press')));
    expect(names, contains('Pull-up'));
  });

  test('the catalogue is sound', () async {
    final db = AppDatabase(NativeDatabase.memory());
    final repo = ExerciseRepository(db);
    expect({
      for (final e in exerciseCatalog) exerciseKey(e.name),
    }, hasLength(exerciseCatalog.length));
    for (final e in exerciseCatalog) {
      expect(e.isSuggestion, isTrue);
      final stored = await repo.adopt(e);
      // Storing it changes nothing.
      expect(
        stored.copyWith(secondaryMuscles: const []),
        e.copyWith(
          id: stored.id,
          createdAt: stored.createdAt,
          secondaryMuscles: const [],
        ),
      );
      expect(stored.secondaryMuscles, unorderedEquals(e.secondaryMuscles));
    }
    await db.close();
  });

  testWidgets('without recent exercises the search is ready to type', (
    tester,
  ) async {
    await pump(tester, (c) => showExercisePicker(c));
    expect(find.text('RECENT'), findsNothing);
    expect(tester.testTextInput.isVisible, isTrue);
  });

  testWidgets('the search keeps its height and fits a small landscape', (
    tester,
  ) async {
    await pump(
      tester,
      (c) => showExercisePicker(c),
      size: const Size(800, 360),
    );
    final sheet = find.byType(SearchPickerSheet);
    final height = tester.getSize(sheet).height;
    await search(tester, 'zzz');
    expect(tester.getSize(sheet).height, height);
    expect(tester.takeException(), isNull);

    // The keyboard takes half the window: the list keeps the room left.
    tester.view.viewInsets = const FakeViewPadding(bottom: 180);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.widgetWithText(TextField, 'zzz'), findsOneWidget);
    expect(find.byType(SheetHeader), findsNothing);
    expect(find.byType(SheetFooter), findsNothing);
    expect(tester.testTextInput.isVisible, isTrue, reason: 'still focused');
  });

  testWidgets('other muscles apply on Done, and a dismissal keeps them', (
    tester,
  ) async {
    Object? picked = 'open';
    await pump(
      tester,
      (c) => pickOtherMuscles(
        c,
        main: MuscleGroup.quads,
        selected: {MuscleGroup.glutes},
      ),
      result: (r) => picked = r,
      size: tall,
    );
    expect(find.text('Also works'), findsOneWidget);
    expect(tile('Quads'), findsNothing);
    expect(tester.widget<ListTile>(tile('Glutes')).selected, isTrue);
    await tester.tap(tile('Calves'));
    await tester.pumpAndSettle();
    expect(tester.widget<ListTile>(tile('Calves')).selected, isTrue);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(picked, isNull);

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(tester.widget<ListTile>(tile('Calves')).selected, isFalse);
    await tester.tap(tile('Calves'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(picked, {MuscleGroup.glutes, MuscleGroup.calves});
  });

  testWidgets('the main muscle marks the current one and applies at once', (
    tester,
  ) async {
    Object? picked;
    await pump(
      tester,
      (c) => pickMainMuscle(c, selected: MuscleGroup.chest),
      result: (r) => picked = r,
      size: tall,
    );
    expect(find.text('Main muscle'), findsOneWidget);
    expect(tester.widget<ListTile>(tile('Chest')).selected, isTrue);
    expect(tester.widget<ListTile>(tile('Back')).selected, isFalse);
    expect(find.byType(SheetFooter), findsNothing);
    await tester.tap(tile('Back'));
    await tester.pumpAndSettle();
    expect(picked, MuscleGroup.back);
  });
}
