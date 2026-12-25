import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:lift_flow/data/database.dart';
import 'package:lift_flow/data/exercise_repository.dart';
import 'package:lift_flow/data/settings_repository.dart';
import 'package:lift_flow/data/template_repository.dart';
import 'package:lift_flow/data/workout_repository.dart';
import 'package:lift_flow/domain/backup_nudge.dart';
import 'package:lift_flow/features/workout/workout_screen.dart';
import 'package:lift_flow/providers.dart';
import 'package:lift_flow/router.dart';
import 'package:lift_flow/services/notifications.dart';
import 'package:lift_flow/theme/app_theme.dart';
import 'package:lift_flow/widgets/picker.dart';
import 'package:material_ui/material_ui.dart';

/// Ways into a workout, in the whole app.
void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late AppDatabase db;
  late GoRouter router;

  setUp(() => db = AppDatabase(NativeDatabase.memory()));
  tearDown(() => db.close());

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 3; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 80)),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
    }
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await settle(tester);
  }

  /// The app after [seed] has filled the database.
  Future<void> pumpApp(
    WidgetTester tester, [
    Future<void> Function()? seed,
  ]) async {
    tester.view.physicalSize = const Size(400, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final settings = (await tester.runAsync(() async {
      await seed?.call();
      return SettingsRepository(db).get();
    }))!;
    final container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        initialSettingsProvider.overrideWithValue(settings),
        notificationsProvider.overrideWithValue(NotificationService()),
      ],
    );
    addTearDown(container.dispose);
    router = container.read(routerProvider);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(
          theme: AppTheme.light(),
          routerConfig: router,
        ),
      ),
    );
    await settle(tester);
  }

  Future<void> close(WidgetTester tester) async {
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    // Closing waits on stream cleanup that never runs in the test zone.
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> template() async {
    final bench = await ExerciseRepository(db).create(
      name: 'Bench press',
      muscleGroup: MuscleGroup.chest,
      trackingType: TrackingType.weights,
    );
    await TemplateRepository(db).save(
      name: 'Push',
      items: [
        TemplateItem.uniform(
          exercise: bench,
          targetSets: 3,
          targetWeightKg: 60,
        ),
      ],
    );
  }

  testWidgets('an empty workout asks for its exercises first', (tester) async {
    await pumpApp(tester);
    await tap(tester, find.text('Start workout'));
    expect(find.byType(SearchPickerSheet), findsOneWidget);
    await tap(tester, find.widgetWithText(ListTile, 'Bench press'));
    await tap(tester, find.widgetWithText(ListTile, 'Overhead press'));
    await tap(tester, find.text('Add 2'));
    expect(find.byType(SearchPickerSheet), findsNothing);
    expect(find.byType(WorkoutScreen), findsOneWidget);
    expect(find.text('Bench press'), findsOneWidget);
    expect(find.text('Overhead press'), findsOneWidget);
    await close(tester);
  });

  testWidgets('without a choice the workout keeps its button', (tester) async {
    await pumpApp(tester);
    await tap(tester, find.text('Start workout'));
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.text('Add your first exercise'), findsOneWidget);
    expect(find.text('Use a template'), findsNothing, reason: 'live');
    await tap(tester, find.widgetWithText(FilledButton, 'Add exercise'));
    expect(find.byType(SearchPickerSheet), findsOneWidget);
    await tester.binding.handlePopRoute();
    await settle(tester);

    // Started by mistake: there is nothing to ask about.
    await tap(tester, find.widgetWithText(FilledButton, 'Finish'));
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('Start workout'), findsOneWidget);
    await close(tester);
  });

  testWidgets('going back from an empty workout ends it', (tester) async {
    await pumpApp(tester);
    await tap(tester, find.text('Start workout'));
    for (var i = 0; i < 2; i++) {
      await tester.binding.handlePopRoute();
      await settle(tester);
    }
    expect(find.byType(WorkoutScreen), findsNothing);
    expect(find.text('Start workout'), findsOneWidget);

    // With an exercise it goes on.
    await tap(tester, find.text('Start workout'));
    await tap(tester, find.widgetWithText(ListTile, 'Bench press'));
    await tap(tester, find.text('Add 1'));
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.byType(WorkoutScreen), findsNothing);
    expect(find.text('Start workout'), findsNothing);
    await close(tester);
  });

  testWidgets('a past workout can be logged from a template', (tester) async {
    await pumpApp(tester, template);
    router.go('/history');
    await settle(tester);
    await tap(tester, find.text('Log past workout'));
    await tap(tester, find.text('OK'));
    // With templates there, neither way is picked for the user.
    expect(find.byType(SearchPickerSheet), findsNothing);
    await tap(tester, find.text('Use a template'));
    expect(find.text('Bench press'), findsOneWidget);
    await tap(tester, find.widgetWithText(ListTile, 'Push'));
    expect(find.text('Add your first exercise'), findsNothing);
    expect(find.text('Push'), findsOneWidget);
    expect(find.byTooltip('Complete set'), findsNWidgets(3));
    await close(tester);
  });

  testWidgets('without templates a past workout asks for exercises', (
    tester,
  ) async {
    await pumpApp(tester);
    router.go('/history');
    await settle(tester);
    await tap(tester, find.text('Log past workout'));
    await tap(tester, find.text('OK'));
    expect(find.byType(SearchPickerSheet), findsOneWidget);
    await close(tester);
  });

  testWidgets('the backup reminder follows the start buttons', (tester) async {
    await pumpApp(tester, () async {
      await template();
      final repo = WorkoutRepository(db);
      for (var i = 0; i < kBackupNudgeEvery; i++) {
        final id = await repo.start();
        final (_, sets) = await repo.addExercise(id, 1, position: 0, sets: 1);
        await repo.writeSets([
          sets.single.copyWith(
            loadKg: const Value(60),
            reps: const Value(5),
            isCompleted: true,
          ),
        ]);
        await repo.finish(id, bodyweightKg: null);
      }
    });
    double top(Finder f) => tester.getTopLeft(f).dy;
    final nudge = find.textContaining('Back up');
    expect(nudge, findsWidgets);
    expect(top(nudge.first), greaterThan(top(find.text('Start Push'))));
    expect(top(nudge.first), lessThan(top(find.text('YOUR TEMPLATES'))));
    await close(tester);
  });
}
