import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lift_flow/data/bodyweight_repository.dart';
import 'package:lift_flow/data/database.dart';
import 'package:lift_flow/data/exercise_repository.dart';
import 'package:lift_flow/data/settings_repository.dart';
import 'package:lift_flow/data/workout_repository.dart';
import 'package:lift_flow/features/progress/bodyweight_entries_sheet.dart';
import 'package:lift_flow/features/progress/progress_screen.dart';
import 'package:lift_flow/features/progress/totals_card.dart';
import 'package:lift_flow/providers.dart';
import 'package:lift_flow/theme/app_theme.dart';
import 'package:lift_flow/widgets/common.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  testWidgets('totals are for all time or one year', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final settings = (await tester.runAsync(
      () => SettingsRepository(db).get(),
    ))!;
    Workout workout(int id, DateTime start) => Workout(
      id: id,
      name: 'Push',
      startedAt: start,
      endedAt: start.add(const Duration(hours: 1)),
      totalSets: 12,
      totalVolumeKg: 4200,
      exerciseCount: 4,
    );
    final old = workout(1, DateTime(2025, 12, 30));
    final recent = [
      workout(2, DateTime(2026, 1, 2)),
      workout(3, DateTime(2026, 1, 4)),
    ];

    Future<void> show(List<Workout> history) => tester.pumpWidget(
      ProviderScope(
        overrides: [
          initialSettingsProvider.overrideWithValue(settings),
          workoutContentProvider.overrideWith(
            (ref) => {
              1: const WorkoutContent(['Bench press'], 4),
              2: const WorkoutContent(['Bench press'], 1),
            },
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(body: TotalsCard(history)),
        ),
      ),
    );
    Finder stat(String value, String label) => find.descendant(
      of: find.ancestor(of: find.text(label), matching: find.byType(StatText)),
      matching: find.text(value),
    );

    await show([...recent, old]);
    await tester.pump();
    expect(stat('3', 'Workouts'), findsOneWidget);
    expect(stat('36', 'Sets'), findsOneWidget);
    expect(stat('5', 'Records'), findsOneWidget);

    await tester.tap(find.text('2025'));
    await tester.pumpAndSettle();
    expect(stat('1', 'Workouts'), findsOneWidget);
    expect(stat('4', 'Records'), findsOneWidget);

    // The chosen year goes with its last workout.
    await show(recent);
    await tester.pump();
    expect(stat('2', 'Workouts'), findsOneWidget);
    expect(find.byType(ChoiceChip), findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final dark in [false, true]) {
    testWidgets('progress tab at 320 dp (${dark ? 'dark' : 'light'})', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 4000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final db = AppDatabase(NativeDatabase.memory());
      final settings = await tester.runAsync(() async {
        final ex = await ExerciseRepository(db).create(
          name: 'Bench press',
          muscleGroup: MuscleGroup.chest,
          trackingType: TrackingType.weights,
        );
        final repo = WorkoutRepository(db);
        for (final kg in [80.0, 90.0, 100.0]) {
          final id = await repo.start();
          final (_, sets) = await repo.addExercise(
            id,
            ex.id,
            position: 0,
            sets: 1,
          );
          await repo.writeSets([
            sets.single.copyWith(
              loadKg: Value(kg),
              reps: const Value(5),
              isCompleted: true,
            ),
          ]);
          await repo.finish(id, bodyweightKg: null);
        }
        final now = DateTime.now();
        final bw = BodyweightRepository(db);
        for (var i = 0; i < 3; i++) {
          await bw.upsertDay(
            DateTime(now.year, now.month, now.day - i),
            80.0 + i,
          );
        }
        return SettingsRepository(db).get();
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            initialSettingsProvider.overrideWithValue(settings!),
          ],
          child: MaterialApp(
            theme: dark ? AppTheme.dark() : AppTheme.light(),
            home: const ProgressScreen(),
          ),
        ),
      );
      Future<void> settle() async {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 200)),
        );
        await tester.pumpAndSettle();
      }

      await settle();
      expect(tester.takeException(), isNull);
      for (final title in [
        'Weekly training',
        'Muscle balance',
        'Totals',
        'Body weight',
      ]) {
        expect(find.text(title), findsOneWidget, reason: title);
      }
      expect(find.text('Records'), findsNWidgets(2), reason: 'also a total');
      expect(find.text('Bench press'), findsWidgets);
      expect(find.textContaining('Heaviest'), findsNothing);
      expect(find.text('Best e1RM 116.7\u00A0kg\u00A0· +1\u00A0more'), findsOneWidget);
      expect(find.textContaining('7-day avg'), findsWidgets);

      // The target of the muscle balance is set where it shows.
      expect(find.textContaining('your target of 10–20.'), findsOneWidget);
      await tester.tap(find.text('Edit target'));
      await tester.pumpAndSettle();
      expect(find.textContaining('count half a set'), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, '8');
      await tester.tap(find.text('Save'));
      await settle();
      expect(find.textContaining('your target of 8–20.'), findsOneWidget);

      // Weekly range chips.
      for (final label in ['6M', '1Y', 'All', '3M']) {
        await tester.tap(find.widgetWithText(ChoiceChip, label));
        await tester.pumpAndSettle();
      }
      expect(tester.takeException(), isNull);

      // In the first year there is nothing to choose.
      expect(find.text('Training days'), findsOneWidget);
      expect(find.widgetWithText(ChoiceChip, 'All time'), findsNothing);

      // Entries: edit, delete, undo.
      await tester.tap(find.text('All entries (3)'));
      await tester.pumpAndSettle();
      await tester.tap(
        find
            .descendant(
              of: find.byType(BodyweightEntriesSheet),
              matching: find.byType(ListTile),
            )
            .first,
      );
      await tester.pumpAndSettle();
      expect(find.text('Edit weigh-in'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '79.5');
      await tester.tap(find.text('Save'));
      await settle();
      expect(find.text('79.5 kg'), findsWidgets);
      expect(
        (await tester.runAsync(() => SettingsRepository(db).get()))!
            .bodyweightKg,
        79.5,
      );

      await tester.tap(find.byTooltip(RegExp('^Delete ')).first);
      await settle();
      expect(find.textContaining('Deleted'), findsOneWidget);
      expect(find.text('All entries (2)'), findsOneWidget);
      await tester.tap(find.text('Undo'));
      await settle();
      expect(find.textContaining('Deleted'), findsNothing);
      expect(find.byTooltip(RegExp('^Delete ')), findsNWidgets(3));
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox());
      // Closing waits on stream cleanup that never runs in the test zone.
      await tester.pump(const Duration(seconds: 1));
    });
  }
}
