import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:lift_flow/app_shell.dart';
import 'package:lift_flow/data/database.dart';
import 'package:lift_flow/data/exercise_repository.dart';
import 'package:lift_flow/data/settings_repository.dart';
import 'package:lift_flow/data/template_repository.dart';
import 'package:lift_flow/data/workout_repository.dart';
import 'package:lift_flow/features/gym/exercise_detail_screen.dart';
import 'package:lift_flow/features/gym/gym_screen.dart';
import 'package:lift_flow/features/history/history_screen.dart';
import 'package:lift_flow/features/history/workout_detail_screen.dart';
import 'package:lift_flow/features/history/workout_summary_card.dart';
import 'package:lift_flow/features/home/home_screen.dart';
import 'package:lift_flow/features/lock/lock_gate.dart';
import 'package:lift_flow/features/workout/workout_screen.dart';
import 'package:lift_flow/providers.dart';
import 'package:lift_flow/router.dart';
import 'package:lift_flow/services/notifications.dart';
import 'package:lift_flow/theme/app_icons.dart';
import 'package:lift_flow/theme/app_theme.dart';
import 'package:lift_flow/widgets/adaptive.dart';
import 'package:lift_flow/widgets/common.dart';
import 'package:lift_flow/widgets/picker.dart';
import 'package:material_ui/material_ui.dart';

/// Settings asks the plugin about exact alarms when it opens.
class _NoNotifications extends NotificationService {
  @override
  Future<bool> canScheduleExact() async => true;
}

const phone = Size(400, 800);
const medium = Size(700, 900);
const tablet = Size(1280, 800);

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late AppDatabase db;
  late GoRouter router;

  setUp(() => db = AppDatabase(NativeDatabase.memory()));
  tearDown(() => db.close());

  void resize(WidgetTester tester, Size size) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
  }

  /// Lets the database streams deliver, then runs the transitions out.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 2; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
    }
  }

  /// Two finished workouts: "Push day" (bench press) and "Leg day" (squat).
  /// With [live], a third one is still running.
  Future<void> pumpApp(
    WidgetTester tester,
    Size size, {
    double textScale = 1,
    bool live = false,
  }) async {
    resize(tester, size);
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    final settings = (await tester.runAsync(() async {
      final exercises = ExerciseRepository(db);
      final repo = WorkoutRepository(db);
      for (final (name, exercise, group) in [
        ('Push day', 'Bench press', MuscleGroup.chest),
        ('Leg day', 'Squat', MuscleGroup.quads),
      ]) {
        final ex = await exercises.create(
          name: exercise,
          muscleGroup: group,
          trackingType: TrackingType.weights,
        );
        final id = await repo.start(name: name);
        final (_, sets) = await repo.addExercise(
          id,
          ex.id,
          position: 0,
          sets: 1,
        );
        await repo.writeSets([
          sets.single.copyWith(
            loadKg: const Value(80),
            reps: const Value(5),
            isCompleted: true,
          ),
        ]);
        await repo.finish(id, bodyweightKg: null);
      }
      if (live) {
        final id = await repo.start(name: 'Pull day');
        await repo.addExercise(id, 1, position: 0, sets: 1);
      }
      return SettingsRepository(db).get();
    }))!;

    final container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        initialSettingsProvider.overrideWithValue(settings),
        notificationsProvider.overrideWithValue(_NoNotifications()),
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
          builder: (_, child) =>
              AdaptiveTheme(child: AppLockGate(child: child!)),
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

  String location() =>
      router.routerDelegate.currentConfiguration.uri.toString();

  Future<void> go(WidgetTester tester, String path) async {
    router.go(path);
    await settle(tester);
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await settle(tester);
  }

  Future<void> back(WidgetTester tester) async {
    await tester.binding.handlePopRoute();
    await settle(tester);
  }

  /// A tab in the bar or rail. The bar slides unselected labels below its
  /// edge, so there it is the whole destination.
  Finder tab(String label) {
    final destination = find.ancestor(
      of: find.text(label),
      matching: find.byType(NavigationDestination),
    );
    return destination.evaluate().isNotEmpty
        ? destination
        : find.descendant(
            of: find.byType(NavigationRail),
            matching: find.text(label),
          );
  }

  double left(WidgetTester tester, Type type) =>
      tester.getTopLeft(find.byType(type)).dx;

  testWidgets('a tab screen makes room for the keyboard once', (tester) async {
    await pumpApp(tester, phone);
    await tap(tester, tab('History'));
    await tap(tester, find.byTooltip('Search'));
    tester.view.viewInsets = const FakeViewPadding(bottom: 380);
    await settle(tester);
    // The list fills the space above the keyboard, and the search field,
    // filters and rows can still be reached.
    expect(
      tester.getBottomLeft(find.byType(HistoryScreen)).dy,
      phone.height - 380,
    );
    await tap(tester, find.text('Leg day'));
    expect(location(), '/history/2');
    await back(tester);
    await tap(tester, find.text('Template'));
    expect(find.text('No templates yet.'), findsOneWidget);
    await close(tester);
  });

  testWidgets('History marks the template filter when reopened', (tester) async {
    await tester.runAsync(() async {
      final templates = TemplateRepository(db);
      await templates.save(name: 'Push', items: const []);
      await templates.save(name: 'Pull', items: const []);
    });
    await pumpApp(tester, phone);
    await tap(tester, tab('History'));
    await tap(tester, find.text('Template'));
    await tap(tester, find.widgetWithText(ListTile, 'Push'));
    await tap(tester, find.widgetWithText(InputChip, 'Push'));
    ListTile row(String name) =>
        tester.widget(find.widgetWithText(ListTile, name));
    expect(row('Push').selected, isTrue);
    expect(row('Pull').selected, isFalse);
    await back(tester);
    expect(find.widgetWithText(InputChip, 'Push'), findsOneWidget);
    await close(tester);
  });

  testWidgets('history filters by exercise', (tester) async {
    await pumpApp(tester, phone);
    // Straight to History: nothing else has loaded the exercise lists yet.
    await tap(tester, tab('History'));
    await tap(tester, find.text('Exercise'));
    // The entries behind the sheet name their exercises too.
    expect(find.widgetWithText(ListTile, 'Bench press'), findsOneWidget);
    await tap(tester, find.widgetWithText(ListTile, 'Squat'));
    expect(find.text('Leg day'), findsOneWidget);
    expect(find.text('Push day'), findsNothing);

    // Reopened, it marks the choice and searches like Gym. Its height doesn't
    // follow the results.
    await tap(tester, find.widgetWithText(InputChip, 'Squat'));
    ListTile row(String name) =>
        tester.widget(find.widgetWithText(ListTile, name));
    expect(row('Squat').selected, isTrue);
    expect(row('Bench press').selected, isFalse);
    expect(tester.testTextInput.isVisible, isFalse);
    final sheet = find.byType(SearchPickerSheet);
    final height = tester.getSize(sheet).height;
    await tester.enterText(find.byType(TextField), 'bp');
    await settle(tester);
    expect(find.widgetWithText(ListTile, 'Bench press'), findsOneWidget);
    expect(find.widgetWithText(ListTile, 'Squat'), findsNothing);
    await tester.enterText(find.byType(TextField), 'zzz');
    await settle(tester);
    expect(find.text('No exercises match “zzz”'), findsOneWidget);
    expect(tester.getSize(sheet).height, height);
    // Dismissed, the filter stays.
    await back(tester);
    expect(find.text('Leg day'), findsOneWidget);

    // A pick lands even after a resize rebuilt the list behind the sheet.
    await tap(tester, find.widgetWithText(InputChip, 'Squat'));
    resize(tester, tablet);
    await settle(tester);
    await tap(tester, find.widgetWithText(ListTile, 'Bench press'));
    expect(find.widgetWithText(InputChip, 'Bench press'), findsOneWidget);
    expect(find.text('Push day'), findsOneWidget);
    expect(find.text('Leg day'), findsNothing);
    resize(tester, phone);
    await settle(tester);
    await tap(tester, find.widgetWithText(InputChip, 'Bench press'));
    await tap(tester, find.widgetWithText(ListTile, 'Squat'));

    // The filter doesn’t belong to the search and outlasts it.
    await tap(tester, find.byTooltip('Search'));
    await tester.enterText(find.byType(TextField), 'push');
    await settle(tester);
    expect(find.text('No matching workouts'), findsOneWidget);
    await tap(tester, find.byTooltip('Close search'));
    expect(find.text('Leg day'), findsOneWidget);
    expect(find.text('Push day'), findsNothing);
    await tap(tester, find.byTooltip('Clear Exercise'));
    expect(find.text('Push day'), findsOneWidget);
    await close(tester);
  });

  testWidgets('the exercise list searches, groups and sorts', (tester) async {
    // Before the app listens: a write here would wait for its streams.
    await tester.runAsync(() async {
      final repo = ExerciseRepository(db);
      for (final name in ['Back squat', 'Old squat']) {
        final e = await repo.create(
          name: name,
          muscleGroup: MuscleGroup.quads,
          trackingType: TrackingType.weights,
          equipment: Equipment.barbell,
        );
        await repo.setArchived(e.id, name == 'Old squat');
      }
    });
    await pumpApp(tester, phone);
    await tap(tester, tab('Gym'));
    double top(String text) => tester.getTopLeft(find.text(text)).dy;
    expect(find.text('CHEST'), findsOneWidget);
    expect(top('Back squat'), lessThan(top('Squat')));
    expect(find.text('Archived (1)'), findsOneWidget);
    expect(find.text('Old squat'), findsNothing);

    // By use: what was never logged comes last in its section.
    await tap(tester, find.byTooltip('Sort by'));
    await tap(tester, find.text('Last logged'));
    expect(top('Squat'), lessThan(top('Back squat')));
    expect(find.text('Weights · Today'), findsNWidgets(2));
    expect(find.text('Barbell · Never logged'), findsOneWidget);

    await tap(tester, find.byTooltip('Group by'));
    await tap(tester, find.text('Equipment'));
    expect(find.text('CHEST'), findsNothing);
    expect(top('BARBELL'), lessThan(top('NO EQUIPMENT')));
    // Read back from the database after the write.
    final stored = ProviderScope.containerOf(
      tester.element(find.byType(GymScreen)),
    ).read(settingsProvider);
    expect((stored.exerciseGrouping, stored.exerciseSort), (
      ExerciseGrouping.equipment,
      ExerciseSort.recent,
    ));

    // A search is one list, best match first, with the archived ones open.
    expect(find.byType(TextField), findsNothing);
    await tap(tester, find.byTooltip('Search'));
    await tester.enterText(find.byType(TextField), 'squat');
    await settle(tester);
    expect(find.text('Bench press'), findsNothing);
    expect(find.text('BARBELL'), findsNothing);
    expect(top('Squat'), lessThan(top('Back squat')));
    expect(find.text('Old squat'), findsOneWidget);

    // Covering the field closes the keyboard; the search stays.
    expect(tester.testTextInput.isVisible, isTrue);
    await tap(tester, find.text('Templates'));
    expect(tester.testTextInput.isVisible, isFalse);
    expect(find.byTooltip('Close search'), findsNothing);
    await tap(tester, find.text('Exercises'));
    for (final size in [tablet, phone]) {
      resize(tester, size);
      await settle(tester);
      expect(find.widgetWithText(TextField, 'squat'), findsOneWidget);
      expect(find.text('Bench press'), findsNothing);
    }

    // A new one is on offer below the matches, unless it is there already.
    await tester.enterText(find.byType(TextField), 'squa');
    await settle(tester);
    expect(find.text('Create “squa”'), findsOneWidget);
    // Common exercises can be added from here.
    await tester.enterText(find.byType(TextField), 'pullup');
    await settle(tester);
    expect(find.text('SUGGESTIONS'), findsOneWidget);
    expect(find.textContaining('Create'), findsNothing);
    await tap(tester, find.widgetWithText(ListTile, 'Pull-up'));
    expect(top('Pull-up'), lessThan(top('SUGGESTIONS')));
    await tap(tester, find.widgetWithText(ListTile, 'Pull-up'));
    expect(find.byType(ExerciseDetailScreen), findsOneWidget);
    await back(tester);

    await tester.enterText(find.byType(TextField), 'Zottman');
    await settle(tester);
    expect(find.text('No matching exercises'), findsOneWidget);
    await tap(tester, find.text('Create “Zottman”'));
    // It has its name already, so the next question is open.
    expect(find.text('What do you use?').hitTestable(), findsOneWidget);
    expect(find.text('Zottman').hitTestable(), findsOneWidget);
    await back(tester);
    await tap(tester, find.byTooltip('Close search'));
    expect(find.byType(TextField), findsNothing);
    expect(find.text('Bench press'), findsOneWidget);
    await close(tester);
  });

  testWidgets('a phone keeps the bottom bar and a single pane', (tester) async {
    await pumpApp(tester, phone);
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byType(NavigationRail), findsNothing);
    expect(tester.getSize(find.byType(HomeScreen)).width, phone.width);

    await tap(tester, tab('History'));
    expect(tester.getSize(find.byType(HistoryScreen)).width, phone.width);
    expect(find.byType(DetailPlaceholder), findsNothing);
    // Only the selected tab shows its label.
    double opacity(String text) => tester
        .widget<FadeTransition>(
          find
              .ancestor(
                of: find.descendant(
                  of: find.byType(NavigationBar),
                  matching: find.text(text),
                ),
                matching: find.byType(FadeTransition),
              )
              .first,
        )
        .opacity
        .value;
    double iconTop(AppIconData icon) => tester
        .getTopLeft(
          find.descendant(
            of: find.byType(NavigationBar),
            matching: find.byWidgetPredicate(
              (w) => w is AppIcon && w.icon == icon,
            ),
          ),
        )
        .dy;
    void expectLabel(String selected) {
      for (final tab in ['Home', 'History', 'Progress', 'Gym', 'Settings']) {
        expect(opacity(tab), tab == selected ? 1 : 0, reason: tab);
      }
    }

    expectLabel('History');
    // It fades in while the icon slides up to make room.
    final low = iconTop(AppIcons.progress);
    await tester.tap(tab('Progress'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    expect(opacity('Progress'), inExclusiveRange(0, 1));
    expect(opacity('History'), inExclusiveRange(0, 1));
    await settle(tester);
    expectLabel('Progress');
    expect(iconTop(AppIcons.progressSolid), lessThan(low));
    await tap(tester, tab('History'));
    expectLabel('History');

    await tap(tester, find.text('Push day'));
    expect(location(), '/history/1');
    expect(find.byType(WorkoutDetailScreen), findsOneWidget);
    expect(find.byType(HistoryScreen), findsNothing); // Covered.

    await back(tester);
    expect(location(), '/history');
    expect(find.byType(HistoryScreen), findsOneWidget);
    await back(tester);
    expect(location(), '/');

    await tap(tester, tab('Gym'));
    await tap(tester, find.text('Squat'));
    expect(location(), '/gym/exercise/2');
    expect(find.byType(GymScreen), findsNothing);
    // Tapping the current tab pops to its root.
    await tap(tester, tab('Gym'));
    expect(location(), '/gym');
    await close(tester);
  });

  testWidgets('a medium window swaps the bar for a rail', (tester) async {
    await pumpApp(tester, medium);
    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    // One readable column, not edge to edge.
    final rail = tester.getSize(find.byType(NavigationRail)).width;
    expect(tester.getSize(find.byType(HomeScreen)).width, medium.width - rail);

    for (final label in ['Progress', 'Settings', 'History']) {
      await tap(tester, tab(label));
      expect(location(), '/${label.toLowerCase()}');
    }
    // Still one pane: the detail covers the list.
    expect(find.byType(DetailPlaceholder), findsNothing);
    await tap(tester, find.text('Leg day'));
    expect(location(), '/history/2');
    expect(find.byType(WorkoutDetailScreen), findsOneWidget);
    expect(find.byType(HistoryScreen), findsNothing);

    await tap(tester, tab('History'));
    expect(location(), '/history');
    await back(tester);
    expect(location(), '/');
    await close(tester);
  });

  testWidgets('an expanded window shows history beside the workout', (
    tester,
  ) async {
    await pumpApp(tester, tablet);
    await tap(tester, tab('History'));
    expect(find.byType(HistoryScreen), findsOneWidget);
    expect(find.text('Select a workout'), findsOneWidget);
    expect(find.byType(WorkoutDetailScreen), findsNothing);

    bool selected(String name) => tester
        .widget<WorkoutSummaryCard>(
          find.widgetWithText(WorkoutSummaryCard, name),
        )
        .selected;
    expect(selected('Push day'), isFalse);

    await tap(tester, find.text('Push day'));
    expect(location(), '/history/1');
    expect(find.byType(HistoryScreen), findsOneWidget);
    expect(find.byType(WorkoutDetailScreen), findsOneWidget);
    expect(find.text('Select a workout'), findsNothing);
    expect(
      left(tester, HistoryScreen),
      lessThan(left(tester, WorkoutDetailScreen)),
    );
    expect(
      tester.getSize(find.byType(WorkoutDetailScreen)).width,
      kMaxContentWidth,
    );
    expect(selected('Push day'), isTrue);
    expect(selected('Leg day'), isFalse);

    // Another row swaps the detail in place.
    await tap(tester, find.widgetWithText(WorkoutSummaryCard, 'Leg day'));
    expect(location(), '/history/2');
    expect(selected('Leg day'), isTrue);
    expect(
      tester
          .widget<WorkoutDetailScreen>(find.byType(WorkoutDetailScreen))
          .workoutId,
      2,
    );

    // The workout links to its exercise inside the detail pane.
    await tap(
      tester,
      find.descendant(
        of: find.byType(WorkoutDetailScreen),
        matching: find.text('Squat'),
      ),
    );
    expect(location(), '/history/2/exercise/2');
    expect(find.byType(HistoryScreen), findsOneWidget);
    expect(find.byType(ExerciseDetailScreen), findsOneWidget);
    expect(selected('Leg day'), isTrue);
    await close(tester);
  });

  testWidgets('an expanded window shows exercises beside the exercise', (
    tester,
  ) async {
    await pumpApp(tester, tablet);
    await tap(tester, tab('Gym'));
    expect(find.byType(GymScreen), findsOneWidget);
    expect(find.text('Select an exercise'), findsOneWidget);

    ListTile row(String name) =>
        tester.widget(find.widgetWithText(ListTile, name));
    await tap(tester, find.text('Bench press'));
    expect(location(), '/gym/exercise/1');
    expect(find.byType(GymScreen), findsOneWidget);
    expect(find.byType(ExerciseDetailScreen), findsOneWidget);
    expect(
      left(tester, GymScreen),
      lessThan(left(tester, ExerciseDetailScreen)),
    );
    expect(row('Bench press').selected, isTrue);
    expect(row('Squat').selected, isFalse);

    // A session links to its workout, which stays in the detail pane.
    await tap(
      tester,
      find
          .descendant(
            of: find.byType(ExerciseDetailScreen),
            matching: find.byType(FlatCard),
          )
          .last,
    );
    expect(location(), '/gym/exercise/1/workout/1');
    expect(find.byType(GymScreen), findsOneWidget);
    expect(find.byType(WorkoutDetailScreen), findsOneWidget);
    expect(
      left(tester, GymScreen),
      lessThan(left(tester, WorkoutDetailScreen)),
    );
    expect(row('Bench press').selected, isTrue);

    await back(tester);
    expect(location(), '/gym/exercise/1');
    expect(find.byType(GymScreen), findsOneWidget);

    // Templates have no detail pane.
    await tap(tester, find.text('Templates'));
    expect(location(), '/gym?tab=templates');
    expect(find.byType(DetailPlaceholder), findsNothing);
    expect(tester.getSize(find.byType(GymScreen)).width, kMaxContentWidth);
    expect(find.text('No templates yet'), findsOneWidget);
    await tap(tester, find.text('Exercises'));
    expect(find.text('Select an exercise'), findsOneWidget);
    await close(tester);
  });

  testWidgets('home and progress details open over the tab', (tester) async {
    await pumpApp(tester, tablet);
    await go(tester, '/workouts/1');
    expect(find.byType(WorkoutDetailScreen), findsOneWidget);
    expect(find.byType(HomeScreen), findsNothing);
    expect(find.byType(DetailPlaceholder), findsNothing);

    await go(tester, '/progress/exercise/1/workout/1');
    expect(find.byType(WorkoutDetailScreen), findsOneWidget);
    await back(tester);
    expect(location(), '/progress/exercise/1');
    await close(tester);
  });

  testWidgets('back closes the detail, then the tab, on a wide window', (
    tester,
  ) async {
    await pumpApp(tester, tablet);
    await go(tester, '/history/1');
    expect(find.byType(WorkoutDetailScreen), findsOneWidget);

    // The list is still there, so the detail has no arrow back to it.
    expect(find.byType(BackButton), findsNothing);
    await back(tester);
    expect(location(), '/history');
    expect(find.text('Select a workout'), findsOneWidget);

    await go(tester, '/history/1/exercise/1');
    await back(tester);
    expect(location(), '/history/1');
    await back(tester);
    expect(location(), '/history');
    expect(find.byType(HistoryScreen), findsOneWidget);
    await back(tester);
    expect(location(), '/');
    expect(find.byType(HomeScreen), findsOneWidget);
    await close(tester);
  });

  testWidgets('a workout deleted from its editor closes without a word', (
    tester,
  ) async {
    await pumpApp(tester, phone);
    await go(tester, '/history/1');
    await tap(tester, find.byTooltip('Edit workout'));
    await tap(tester, find.byTooltip('Workout options').last);
    await tap(tester, find.text('Delete workout').last);
    await tester.tap(find.text('Delete').last);
    for (var i = 0; i < 40; i++) {
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump(const Duration(milliseconds: 25));
      expect(find.text('Workout not found'), findsNothing);
    }
    await settle(tester);
    expect(location(), '/history');
    await close(tester);
  });

  testWidgets('tabs start over once the data was replaced', (tester) async {
    await pumpApp(tester, phone);
    await go(tester, '/history/1');
    await tap(tester, tab('Settings'));
    await tap(tester, tab('History'));
    expect(location(), '/history/1');

    await tap(tester, tab('Settings'));
    ProviderScope.containerOf(tester.element(find.byType(AppShell)))
        .read(dataResetProvider.notifier)
        .bump();
    await settle(tester);
    await tap(tester, tab('History'));
    expect(location(), '/history');
    await close(tester);
  });

  for (final (name, size) in [('phone', phone), ('tablet', tablet)]) {
    testWidgets('back closes a search before the tab on a $name', (
      tester,
    ) async {
      await pumpApp(tester, size);
      for (final path in ['/history', '/gym']) {
        await go(tester, path);
        await tap(tester, find.byTooltip('Search'));
        expect(find.byType(SearchField), findsOneWidget);
        await back(tester);
        expect(find.byType(SearchField), findsNothing);
        expect(location(), path);
        await back(tester);
        expect(location(), '/');
      }
      // The templates don't show the search, so Back has nothing to close.
      await go(tester, '/gym');
      await tap(tester, find.byTooltip('Search'));
      await tap(tester, find.text('Templates'));
      await back(tester);
      expect(location(), '/');
      await close(tester);
    });
  }

  testWidgets('resizing across the breakpoints keeps the place', (
    tester,
  ) async {
    await pumpApp(tester, tablet);
    await go(tester, '/history/1');
    // List state that has to survive the switch between pane and page.
    await tap(tester, find.byTooltip('Search'));
    await tester.enterText(find.byType(TextField), 'day');
    await tester.pump();

    for (final size in [phone, tablet, medium, tablet]) {
      resize(tester, size);
      await settle(tester);
      expect(tester.takeException(), isNull, reason: '$size');
      expect(location(), '/history/1', reason: '$size');
      expect(find.byType(WorkoutDetailScreen), findsOneWidget);
      expect(
        find.byType(HistoryScreen),
        size == tablet ? findsOneWidget : findsNothing,
        reason: '$size',
      );
      expect(find.byType(HistoryScreen, skipOffstage: false), findsOneWidget);
      expect(
        find.widgetWithText(TextField, 'day', skipOffstage: false),
        findsOneWidget,
        reason: '$size',
      );
    }

    // And on the phone, back still leads to the list.
    resize(tester, phone);
    await settle(tester);
    await back(tester);
    expect(location(), '/history');
    expect(find.widgetWithText(TextField, 'day'), findsOneWidget);
    expect(find.byType(DetailPlaceholder), findsNothing);
    resize(tester, tablet);
    await settle(tester);
    expect(find.text('Select a workout'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'day'), findsOneWidget);
    await close(tester);
  });

  testWidgets('live exercise history opens above the same workout', (
    tester,
  ) async {
    await pumpApp(tester, tablet, live: true);
    await go(tester, '/workout');
    final workout = tester.element(find.byType(WorkoutScreen));
    await tap(tester, find.text('Bench press'));
    expect(location(), '/workout/exercise/1');
    expect(find.byType(ExerciseDetailScreen), findsOneWidget);
    expect(find.byType(NavigationRail), findsNothing);

    await tap(tester, find.text('Push day'));
    expect(location(), '/workout/exercise/1/workout/1');
    await back(tester);
    await back(tester);
    expect(location(), '/workout');
    expect(tester.element(find.byType(WorkoutScreen)), same(workout));
    expect(find.text('Bench press'), findsOneWidget);
    await close(tester);
  });

  testWidgets('a live workout survives a resize and shows beside the rail', (
    tester,
  ) async {
    await pumpApp(tester, phone, live: true);
    expect(find.text('Pull day'), findsWidgets);
    final bar = find.descendant(
      of: find.byType(AppShell),
      matching: find.textContaining('Rest').hitTestable(),
    );
    expect(bar, findsNothing);

    resize(tester, tablet);
    await settle(tester);
    expect(find.byType(NavigationRail), findsOneWidget);
    await tap(tester, tab('History'));
    // The bar sits under both panes, right of the rail.
    final live = find.text('Pull day');
    expect(live, findsOneWidget);
    expect(
      tester.getTopLeft(live).dx,
      greaterThan(tester.getSize(find.byType(NavigationRail)).width),
    );
    expect(
      tester.getTopLeft(live).dy,
      greaterThan(tester.getBottomLeft(find.byType(HistoryScreen)).dy),
    );

    await tap(tester, live);
    expect(location(), '/workout');
    expect(find.byType(WorkoutScreen), findsOneWidget);
    expect(tester.getSize(find.byType(WorkoutScreen)).width, kMaxContentWidth);

    resize(tester, phone);
    await settle(tester);
    expect(location(), '/workout');
    expect(find.byType(WorkoutScreen), findsOneWidget);
    await close(tester);
  });

  testWidgets('the rail layout keeps clear of the system insets', (
    tester,
  ) async {
    tester.view.padding = const FakeViewPadding(left: 40, top: 30, bottom: 20);
    addTearDown(tester.view.resetPadding);
    await pumpApp(tester, tablet, live: true);
    await tap(tester, tab('History'));

    // The rail starts after the cut-out and below the status bar.
    expect(tester.getTopLeft(tab('Home')).dx, greaterThan(40));
    expect(tester.getTopLeft(tab('Home')).dy, greaterThan(30));
    // The list's app bar clears the status bar; nothing sits in the gesture bar.
    expect(tester.getTopLeft(find.text('History').last).dy, greaterThan(30));
    expect(tester.getTopLeft(find.byType(HistoryScreen)).dy, 0);
    expect(
      tester.getBottomLeft(find.text('Pull day')).dy,
      lessThan(tablet.height - 20),
    );
    // The inset is used once: the list starts right after the rail.
    expect(
      tester.getTopLeft(find.byType(HistoryScreen)).dx,
      tester.getTopRight(find.byType(NavigationRail)).dx,
    );
    await close(tester);
  });

  for (final size in [tablet, const Size(840, 600), const Size(800, 360)]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets(
        'nothing overflows at ${size.width.round()}×${size.height.round()}, '
        'text scale $scale',
        (tester) async {
          await pumpApp(tester, size, textScale: scale, live: true);
          for (final path in [
            '/',
            '/history',
            '/history/1',
            '/history/1/exercise/1',
            '/progress',
            '/progress/workout/2',
            '/gym',
            '/gym/exercise/2',
            '/gym/exercise/2/workout/2',
            '/gym?tab=templates',
            '/settings',
            '/workout',
          ]) {
            await go(tester, path);
            expect(tester.takeException(), isNull, reason: path);
            expect(location(), path);
          }
          await close(tester);
        },
      );
    }
  }
}
