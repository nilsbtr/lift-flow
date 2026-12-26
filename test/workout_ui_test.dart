import 'dart:ui' show SemanticsAction;

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:lift_flow/data/database.dart';
import 'package:lift_flow/data/exercise_repository.dart';
import 'package:lift_flow/data/settings_repository.dart';
import 'package:lift_flow/data/template_repository.dart';
import 'package:lift_flow/data/workout_repository.dart';
import 'package:lift_flow/features/workout/finish_dialogs.dart';
import 'package:lift_flow/features/workout/rest_bar.dart';
import 'package:lift_flow/features/workout/trophy_burst.dart';
import 'package:lift_flow/features/workout/workout_controller.dart';
import 'package:lift_flow/features/workout/workout_screen.dart';
import 'package:lift_flow/providers.dart';
import 'package:lift_flow/services/notifications.dart';
import 'package:lift_flow/theme/app_theme.dart';
import 'package:lift_flow/widgets/format.dart';
import 'package:material_ui/material_ui.dart';

/// Rest persistence without a database.
class _MemoryRest implements RestRepository {
  RestStateRow? row;

  @override
  Future<RestStateRow?> get() async => row;

  @override
  Future<void> save(DateTime endsAt, int totalSeconds) async =>
      row = RestStateRow(id: 1, endsAt: endsAt, totalSeconds: totalSeconds);

  @override
  Future<void> clear() async => row = null;
}

class _SoundSpy extends NotificationService {
  int plays = 0;

  @override
  Future<void> playRestSound() async => plays++;
}

RestStateRow _ending(Duration after) =>
    RestStateRow(id: 1, endsAt: DateTime.now().add(after), totalSeconds: 60);

void main() {
  group('rest bar', () {
    late ProviderContainer container;
    late _MemoryRest memory;

    setUp(() {
      memory = _MemoryRest();
      container = ProviderContainer(
        overrides: [
          restRepoProvider.overrideWithValue(memory),
          initialRestProvider.overrideWithValue(
            _ending(const Duration(seconds: 60)),
          ),
        ],
      );
    });

    Future<void> pumpBar(WidgetTester tester, {double width = 360}) async {
      tester.view.physicalSize = Size(width, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.light(),
            home: const Scaffold(
              body: SizedBox.expand(),
              bottomNavigationBar: RestBar(),
            ),
          ),
        ),
      );
    }

    // The countdown is the first tappable thing in the bar.
    final countdown = find.byType(InkWell).first;

    Future<void> close(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      container.dispose();
    }

    for (final (width, scale) in [(320.0, 1.0), (320.0, 2.0), (360.0, 1.3)]) {
      testWidgets('fits $width dp at text scale $scale', (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await pumpBar(tester, width: width);
        expect(find.text('Skip'), findsOneWidget);
        expect(find.text('Custom'), findsNothing);

        await tester.tap(countdown);
        await tester.pumpAndSettle();
        for (final t in ['1:00', '1:30', '2:00', '3:00', 'Custom']) {
          expect(find.text(t), findsWidgets, reason: t);
        }

        await tester.tap(countdown);
        await tester.pumpAndSettle();
        expect(find.text('Custom'), findsNothing);
        await close(tester);
      });
    }

    testWidgets('a preset restarts the countdown with that total', (
      tester,
    ) async {
      await pumpBar(tester);
      await tester.tap(countdown);
      await tester.pumpAndSettle();
      expect(container.read(restTimerProvider)!.totalSeconds, 60);

      await tester.tap(find.text('2:00'));
      await tester.pump();
      var rest = container.read(restTimerProvider)!;
      expect(rest.totalSeconds, 120);
      expect(rest.remainingSeconds(), inInclusiveRange(119, 120));

      // Kept in sync with what the notification actions read.
      await tester.tap(find.text('3:00'));
      await tester.pump();
      rest = container.read(restTimerProvider)!;
      expect(rest.totalSeconds, 180);
      expect(memory.row!.endsAt, rest.endsAt);
      expect(memory.row!.totalSeconds, 180);
      await close(tester);
    });

    testWidgets('holding the countdown or a preset sets a custom time', (
      tester,
    ) async {
      await pumpBar(tester);

      await tester.longPress(countdown);
      await tester.pumpAndSettle();
      expect(find.text('Custom rest'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '1:15');
      await tester.pump();
      await tester.tap(find.text('Start'));
      await tester.pumpAndSettle();
      expect(container.read(restTimerProvider)!.totalSeconds, 75);

      await tester.tap(countdown);
      await tester.pumpAndSettle();
      await tester.longPress(find.text('2:00'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '0:00');
      await tester.pump();
      expect(find.text('Between 0:01 and 60:00'), findsOneWidget);
      final start = find.widgetWithText(TextButton, 'Start');
      expect(tester.widget<TextButton>(start).onPressed, isNull);
      await tester.enterText(find.byType(TextField), '90');
      await tester.pump();
      await tester.tap(find.text('Start'));
      await tester.pumpAndSettle();
      expect(container.read(restTimerProvider)!.totalSeconds, 90);
      await close(tester);
    });

    testWidgets('screen readers get the presets and the long press', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpBar(tester);

      final label = find.bySemanticsLabel(RegExp('^Rest, '));
      final node = tester.getSemantics(label);
      final data = node.getSemanticsData();
      expect(data.hasAction(SemanticsAction.tap), isTrue);
      expect(data.hasAction(SemanticsAction.longPress), isTrue);
      expect(node.hintOverrides?.onTapHint, 'Show rest presets');
      expect(node.hintOverrides?.onLongPressHint, 'Set a custom rest time');

      await tester.tap(countdown);
      await tester.pumpAndSettle();
      final preset = tester.getSemantics(find.bySemanticsLabel('Rest 2 min'));
      expect(
        preset.getSemanticsData().hasAction(SemanticsAction.longPress),
        isTrue,
      );
      expect(preset.hintOverrides?.onLongPressHint, 'Set a custom rest time');
      expect(find.bySemanticsLabel('Rest 1 min 30 s'), findsOneWidget);
      expect(find.bySemanticsLabel('Custom rest time'), findsOneWidget);
      await close(tester);
      handle.dispose();
    });
  });

  group('rest sound', () {
    late AppDatabase db;
    late _SoundSpy spy;

    setUpAll(TestWidgetsFlutterBinding.ensureInitialized);
    setUp(() {
      db = AppDatabase(NativeDatabase.memory());
      spy = _SoundSpy();
      // The end of a rest also buzzes the phone.
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (_) async => null);
    });
    tearDown(() async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null);
      TestWidgetsFlutterBinding.instance.handleAppLifecycleStateChanged(
        AppLifecycleState.resumed,
      );
      await db.close();
    });

    Future<ProviderContainer> endingRest({bool sound = true}) async {
      await SettingsRepository(db)
          .write(AppSettingsCompanion(restSound: Value(sound)));
      final c = ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(db),
          notificationsProvider.overrideWithValue(spy),
          initialSettingsProvider.overrideWithValue(
            await SettingsRepository(db).get(),
          ),
          initialRestProvider.overrideWithValue(
            _ending(const Duration(milliseconds: 200)),
          ),
        ],
      );
      addTearDown(c.dispose);
      expect(c.read(restTimerProvider), isNotNull);
      return c;
    }

    Future<void> pastEnd(ProviderContainer c) async {
      await Future<void>.delayed(const Duration(milliseconds: 600));
      expect(c.read(restTimerProvider), isNull);
    }

    test('plays once when the rest ends with the app open', () async {
      final c = await endingRest();
      await pastEnd(c);
      expect(spy.plays, 1);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(spy.plays, 1);
    });

    test('stays quiet when switched off', () async {
      final c = await endingRest(sound: false);
      await pastEnd(c);
      expect(spy.plays, 0);
    });

    test('stays quiet in the background, where the alert fires', () async {
      TestWidgetsFlutterBinding.instance.handleAppLifecycleStateChanged(
        AppLifecycleState.hidden,
      );
      final c = await endingRest();
      await pastEnd(c);
      expect(spy.plays, 0);
    });

    test('skipping does not play it', () async {
      final c = await endingRest();
      c.read(restTimerProvider.notifier).skip();
      await Future<void>.delayed(const Duration(milliseconds: 600));
      expect(spy.plays, 0);
    });

    test('a restart plays for the new end only', () async {
      final c = await endingRest();
      c.read(restTimerProvider.notifier).start(1);
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(spy.plays, 0);
      expect(c.read(restTimerProvider), isNotNull);
      await Future<void>.delayed(const Duration(milliseconds: 1300));
      expect(spy.plays, 1);
      expect(c.read(restTimerProvider), isNull);
    });

    test('starting caps the rest at an hour', () async {
      final c = await endingRest();
      c.read(restTimerProvider.notifier).start(99999);
      expect(c.read(restTimerProvider)!.totalSeconds, 3600);
    });
  });

  group('finish dialog', () {
    testWidgets('says what is dropped and changes nothing itself', (
      tester,
    ) async {
      late AppDatabase db;
      late ProviderContainer container;
      late int id;
      await tester.runAsync(() async {
        db = AppDatabase(NativeDatabase.memory());
        final exercises = ExerciseRepository(db);
        final bench = await exercises.create(
          name: 'Bench press',
          muscleGroup: MuscleGroup.chest,
          trackingType: TrackingType.weights,
        );
        final squat = await exercises.create(
          name: 'Squat',
          muscleGroup: MuscleGroup.quads,
          trackingType: TrackingType.weights,
        );
        final repo = WorkoutRepository(db);
        id = await repo.start();
        final (_, b) = await repo.addExercise(
          id,
          bench.id,
          position: 0,
          sets: 2,
        );
        await repo.addExercise(id, squat.id, position: 1, sets: 1);
        await repo.writeSets([
          b[0].copyWith(
            loadKg: const Value(80),
            reps: const Value(5),
            isCompleted: true,
          ),
        ]);
        container = ProviderContainer(
          overrides: [
            databaseProvider.overrideWithValue(db),
            initialSettingsProvider.overrideWithValue(
              await SettingsRepository(db).get(),
            ),
          ],
        );
        await container.read(workoutEditorProvider(id).future);
      });

      UncheckedChoice? result;
      WorkoutDraft draft() =>
          container.read(workoutEditorProvider(id)).requireValue;
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.light(),
            home: Builder(
              builder: (context) => TextButton(
                onPressed: () async =>
                    result = await showFinishDialog(context, draft()),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining(
          '1 of 3 sets is logged. The other 2 won’t be saved. '
          'Logging more fills in the suggested numbers.',
        ),
        findsOneWidget,
      );
      expect(find.text('Finish with 1 set'), findsOneWidget);
      // The squat has nothing to fill in, so only one more can be logged.
      await tester.tap(find.text('Log 1 more and finish'));
      await tester.pumpAndSettle();
      expect(result, UncheckedChoice.log);
      expect(draft().completedSets, 1);

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Keep training'));
      await tester.pumpAndSettle();
      expect(result, isNull);

      // With nothing logged it offers to log the plan or to discard.
      final editor = container.read(workoutEditorProvider(id).notifier);
      editor.toggleDone(draft().exercises.first.id, 1);
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.text('No sets logged yet'), findsOneWidget);
      expect(find.textContaining('Finish with'), findsNothing);
      expect(find.text('Log 2 more and finish'), findsOneWidget);
      // Going back is the safe choice, so it comes first.
      expect(
        find.widgetWithText(FilledButton, 'Keep training'),
        findsOneWidget,
      );
      expect(
        tester.getTopLeft(find.text('Discard workout')).dy,
        greaterThan(tester.getTopLeft(find.text('Keep training')).dy),
      );
      await tester.tap(find.text('Discard workout'));
      await tester.pumpAndSettle();
      expect(result, UncheckedChoice.discard);

      // A set with its numbers typed counts and is said to have no ✓.
      final first = draft().exercises.first;
      editor.setReps(first.id, first.sets[0].id, 6);
      result = null;
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining(
          '1 of 3 sets has your numbers but no ✓ and will be saved. '
          'The other 2 won’t be saved.',
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Finish with 1 set'));
      await tester.pumpAndSettle();
      expect(result, UncheckedChoice.drop);

      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpWidget(const SizedBox());
      container.dispose();
      await tester.runAsync(db.close);
    });
  });

  group('live workout screen', () {
    late AppDatabase db;
    late WorkoutRepository repo;
    late ProviderContainer container;
    late GoRouter router;
    late int id;
    late DateTime lastSet;

    /// A live workout that started [ago], with a set done [lastSetAgo] and
    /// [unchecked] more sets to do.
    Future<void> pump(
      WidgetTester tester, {
      required Duration ago,
      Duration lastSetAgo = const Duration(hours: 4),
      bool logged = true,
      int unchecked = 0,
      bool fromTemplate = false,
    }) async {
      // The database keeps whole seconds.
      lastSet = DateTime.fromMillisecondsSinceEpoch(
        DateTime.now().subtract(lastSetAgo).millisecondsSinceEpoch ~/
            1000 *
            1000,
      );
      await tester.runAsync(() async {
        db = AppDatabase(NativeDatabase.memory());
        repo = WorkoutRepository(db);
        final bench = await ExerciseRepository(db).create(
          name: 'Bench press',
          muscleGroup: MuscleGroup.chest,
          trackingType: TrackingType.weights,
        );
        final template = fromTemplate
            ? await TemplateRepository(db).save(name: 'Push', items: const [])
            : null;
        id = await repo.start(templateId: template);
        await (db.update(db.workouts)..where((w) => w.id.equals(id))).write(
          // Not from the clock again: a second could pass in between.
          WorkoutsCompanion(
            startedAt: Value(lastSet.subtract(ago - lastSetAgo)),
          ),
        );
        final (_, sets) = await repo.addExercise(
          id,
          bench.id,
          position: 0,
          sets: 1 + unchecked,
        );
        if (logged) {
          await repo.writeSets([
            sets[0].copyWith(
              loadKg: const Value(80),
              reps: const Value(5),
              isCompleted: true,
              completedAt: Value(lastSet),
            ),
          ]);
        }
        container = ProviderContainer(
          overrides: [
            databaseProvider.overrideWithValue(db),
            initialSettingsProvider.overrideWithValue(
              await SettingsRepository(db).get(),
            ),
            liveWorkoutProvider.overrideWithValue(await repo.getLive()),
          ],
        );
      });
      router = GoRouter(
        initialLocation: '/workout',
        routes: [
          GoRoute(path: '/', builder: (_, _) => const Text('home')),
          GoRoute(
            path: '/workout',
            builder: (_, _) => const LiveWorkoutRoute(),
          ),
        ],
      );
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(
            theme: AppTheme.light(),
            routerConfig: router,
          ),
        ),
      );
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();
    }

    Future<void> close(WidgetTester tester) async {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpWidget(const SizedBox());
      router.dispose();
      container.dispose();
      await tester.runAsync(db.close);
    }

    testWidgets('asks once per session and can keep going', (tester) async {
      await pump(tester, ago: const Duration(hours: 6));
      expect(find.text('Still working out?'), findsOneWidget);
      expect(find.textContaining('running for 6 h'), findsOneWidget);
      expect(find.text('Discard'), findsNothing);
      await tester.tap(find.text('Keep going'));
      await tester.pumpAndSettle();
      expect(find.text('Still working out?'), findsNothing);

      // Opening the workout again in the same session doesn't ask again.
      router.go('/');
      await tester.pumpAndSettle();
      router.go('/workout');
      await tester.pumpAndSettle();
      expect(find.text('Still working out?'), findsNothing);
      expect(find.text('Bench press'), findsOneWidget);
      await close(tester);
    });

    testWidgets('ends at the last set', (tester) async {
      await pump(tester, ago: const Duration(hours: 6));
      final clock = fmtTime(tester.element(find.byType(AlertDialog)), lastSet);
      await tester.tap(find.text('End at $clock'));
      await tester.pumpAndSettle();
      expect(find.text('home'), findsOneWidget);
      final w = await tester.runAsync(() => repo.load(id));
      expect(w!.workout.endedAt, lastSet);
      await close(tester);
    });

    testWidgets('offers to discard when nothing is logged', (tester) async {
      await pump(tester, ago: const Duration(hours: 6), logged: false);
      expect(find.textContaining('No sets are logged'), findsOneWidget);
      expect(find.textContaining('End at'), findsNothing);
      await tester.tap(find.text('Discard'));
      await tester.pumpAndSettle();
      expect(find.text('home'), findsOneWidget);
      expect(await tester.runAsync(() => repo.load(id)), isNull);
      await close(tester);
    });

    Future<void> startFinishing(WidgetTester tester) async {
      await tester.tap(find.widgetWithText(FilledButton, 'Finish'));
      await tester.pumpAndSettle();
      expect(find.text('Finish workout?'), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, 'Finish'));
      await tester.pumpAndSettle();
    }

    testWidgets('finishing late offers to end at the last set', (tester) async {
      await pump(tester, ago: const Duration(hours: 5), unchecked: 1);
      await tester.tap(find.text('Keep going'));
      await tester.pumpAndSettle();

      Future<void> logAll() async {
        await tester.tap(find.widgetWithText(FilledButton, 'Finish'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Log all 2 and finish'));
        await tester.pumpAndSettle();
      }

      await logAll();
      expect(find.text('End at your last set?'), findsOneWidget);
      expect(find.textContaining('saves 1 h instead of 5 h'), findsOneWidget);
      // Backing out here leaves the open set open.
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.textContaining('1 / 2 sets'), findsOneWidget);

      await logAll();
      final clock = fmtTime(tester.element(find.byType(AlertDialog)), lastSet);
      await tester.tap(find.text('End at $clock'));
      await tester.pumpAndSettle();
      expect(find.text('home'), findsOneWidget);

      final w = (await tester.runAsync(() => repo.load(id)))!;
      expect(w.workout.endedAt, lastSet);
      expect(w.workout.totalSets, 2);
      expect(w.workout.name, 'Chest');
      await close(tester);
    });

    testWidgets('the end can stay at now', (tester) async {
      await pump(tester, ago: const Duration(hours: 5));
      await tester.tap(find.text('Keep going'));
      await tester.pumpAndSettle();
      await startFinishing(tester);
      await tester.tap(find.text('End now'));
      await tester.pumpAndSettle();
      final w = (await tester.runAsync(() => repo.load(id)))!;
      final off = w.workout.endedAt!.difference(DateTime.now()).inSeconds;
      expect(off.abs(), lessThan(5));
      await close(tester);
    });

    testWidgets('dismissing the end offer keeps the workout running', (
      tester,
    ) async {
      await pump(tester, ago: const Duration(hours: 5));
      await tester.tap(find.text('Keep going'));
      await tester.pumpAndSettle();
      await startFinishing(tester);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('home'), findsNothing);
      final w = (await tester.runAsync(() => repo.load(id)))!;
      expect(w.workout.endedAt, isNull);
      await close(tester);
    });

    testWidgets('a recent last set finishes straight away', (tester) async {
      await pump(
        tester,
        ago: const Duration(hours: 1),
        lastSetAgo: const Duration(minutes: 20),
      );
      // An open-ended workout asks first, there is no way back.
      await startFinishing(tester);
      expect(find.text('End at your last set?'), findsNothing);
      expect(find.text('home'), findsOneWidget);
      await close(tester);
    });

    testWidgets('the timer button starts rest and shows it over the keyboard', (
      tester,
    ) async {
      await pump(tester, ago: const Duration(hours: 1), unchecked: 1);
      expect(find.text('Skip'), findsNothing);
      await tester.tap(find.byTooltip('Start rest timer'));
      await tester.pumpAndSettle();
      expect(container.read(restTimerProvider)!.totalSeconds, 90);
      expect(find.text('Skip'), findsOneWidget);
      // The bar has the timer now, so nothing up here restarts it.
      expect(find.byTooltip('Start rest timer'), findsNothing);
      expect(find.byTooltip('Show rest timer'), findsNothing);

      await tester.showKeyboard(find.byType(TextField).last);
      tester.view.viewInsets = const FakeViewPadding(bottom: 900);
      addTearDown(tester.view.resetViewInsets);
      await tester.pump();
      final endsAt = container.read(restTimerProvider)!.endsAt;
      await tester.tap(find.byTooltip('Show rest timer'));
      await tester.pump();
      expect(tester.testTextInput.isVisible, isFalse);
      expect(container.read(restTimerProvider)!.endsAt, endsAt);
      await close(tester);
    });

    testWidgets('a finished plan is saved without a question', (tester) async {
      await pump(tester, ago: const Duration(hours: 1), fromTemplate: true);
      await tester.tap(find.widgetWithText(FilledButton, 'Finish'));
      await tester.pumpAndSettle();
      expect(find.text('Finish workout?'), findsNothing);
      expect(find.text('home'), findsOneWidget);
      await close(tester);
    });

    testWidgets('leaves a recent workout alone', (tester) async {
      await pump(tester, ago: const Duration(hours: 3));
      expect(find.text('Still working out?'), findsNothing);
      expect(find.text('Bench press'), findsOneWidget);
      await close(tester);
    });
  });

  group('past workout', () {
    late AppDatabase db;
    late WorkoutRepository repo;
    late ProviderContainer container;
    late GoRouter router;
    late int bench;

    Future<void> settle(WidgetTester tester) async {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();
    }

    /// Opens a past workout with [reps] typed and [done] sets checked.
    Future<int> pump(
      WidgetTester tester, {
      List<int?> reps = const [],
      int done = 0,
      bool saved = false,
    }) async {
      late int id;
      await tester.runAsync(() async {
        db = AppDatabase(NativeDatabase.memory());
        repo = WorkoutRepository(db);
        bench = (await ExerciseRepository(db).create(
          name: 'Bench press',
          muscleGroup: MuscleGroup.chest,
          trackingType: TrackingType.weights,
        )).id;
        id = await repo.createPast(
          DateTime(2025, 1, 1, 10),
          DateTime(2025, 1, 1, 11),
        );
        if (reps.isNotEmpty) {
          final (_, sets) = await repo.addExercise(
            id,
            bench,
            position: 0,
            sets: reps.length,
          );
          await repo.writeSets([
            for (final (i, s) in sets.indexed)
              s.copyWith(
                loadKg: Value(reps[i] == null ? null : 80),
                reps: Value(reps[i]),
                isCompleted: i < done,
              ),
          ]);
        }
        if (saved) {
          await repo.finish(id, bodyweightKg: null, keepEndedAt: true);
        }
        container = ProviderContainer(
          overrides: [
            databaseProvider.overrideWithValue(db),
            initialSettingsProvider.overrideWithValue(
              await SettingsRepository(db).get(),
            ),
            // Its query would wait for the test clock.
            templatesProvider.overrideWith((ref) => Stream.value(const [])),
          ],
        );
      });
      router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) => const Text('home'),
            routes: [
              GoRoute(
                path: 'edit',
                builder: (_, _) => WorkoutScreen(workoutId: id),
              ),
            ],
          ),
        ],
      );
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(
            theme: AppTheme.light(),
            routerConfig: router,
          ),
        ),
      );
      router.go('/edit');
      await tester.pumpAndSettle();
      await settle(tester);
      return id;
    }

    Future<void> close(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      router.dispose();
      container.dispose();
      await tester.runAsync(db.close);
    }

    Future<void> back(WidgetTester tester) async {
      await tester.binding.handlePopRoute();
      await settle(tester);
    }

    testWidgets('back saves edits and their totals', (tester) async {
      final id = await pump(tester, reps: [5, 5], done: 2, saved: true);
      expect(find.text('Done'), findsOneWidget);
      expect(find.text('Body weight for this workout'), findsNothing);
      await tester.enterText(find.byType(TextField).at(1), '10');
      await back(tester);
      expect(find.text('home'), findsOneWidget);
      final w = (await tester.runAsync(() => repo.load(id)))!.workout;
      expect(w.totalVolumeKg, 80 * 15);
      expect(w.name, 'Chest');
      await close(tester);
    });

    testWidgets('typed sets without a ✓ are not lost silently', (tester) async {
      final id = await pump(tester, reps: [5, 6, null]);
      await back(tester);
      expect(find.text('Save workout?'), findsOneWidget);
      expect(
        find.textContaining('2 of 3 sets have your numbers but no ✓'),
        findsOneWidget,
      );
      await tester.tap(find.text('Keep editing'));
      await settle(tester);
      expect(find.text('Bench press'), findsOneWidget);

      await tester.tap(find.text('Done'));
      await settle(tester);
      await tester.tap(find.text('Log all 3 and save'));
      await settle(tester);
      expect(find.text('home'), findsOneWidget);
      final w = (await tester.runAsync(() => repo.load(id)))!;
      expect(w.workout.totalSets, 3);
      await close(tester);
    });

    testWidgets('typed sets are saved without a question', (tester) async {
      final id = await pump(tester, reps: [5, 6]);
      await back(tester);
      expect(find.text('home'), findsOneWidget);
      final w = (await tester.runAsync(() => repo.load(id)))!;
      expect(w.workout.totalSets, 2);
      await close(tester);
    });

    testWidgets('without a number it says why there is nothing to save', (
      tester,
    ) async {
      final id = await pump(tester, reps: [null, null]);
      await tester.tap(find.text('Done'));
      await settle(tester);
      expect(find.text('Nothing logged yet'), findsOneWidget);
      expect(
        find.text('Tick a set to log it. Delete this workout?'),
        findsOneWidget,
      );
      await tester.tap(find.text('Cancel'));
      await settle(tester);
      expect(await tester.runAsync(() => repo.load(id)), isNotNull);
      await close(tester);
    });

    testWidgets('losing its last exercise is no reason to drop it silently', (
      tester,
    ) async {
      final id = await pump(tester, reps: [5], done: 1, saved: true);
      await tester.tap(find.byTooltip('Exercise options'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remove exercise'));
      await tester.pump();
      expect(find.text('Undo'), findsOneWidget);
      await back(tester);
      expect(find.text('Delete workout?'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Add your first exercise'), findsOneWidget);
      expect(await tester.runAsync(() => repo.load(id)), isNotNull);
      await close(tester);
    });

    testWidgets('an empty new one is dropped', (tester) async {
      final id = await pump(tester);
      await back(tester);
      expect(find.text('home'), findsOneWidget);
      expect(await tester.runAsync(() => repo.load(id)), isNull);
      await close(tester);
    });
  });

  group('trophy burst', () {
    Widget host() => MaterialApp(
      theme: AppTheme.light(),
      home: const Scaffold(body: Center(child: TrophyBurst())),
    );

    testWidgets('plays once and settles', (tester) async {
      await tester.pumpWidget(host());
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.hasRunningAnimations, isTrue);
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pumpAndSettle();
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('is still when animations are off', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(host());
      expect(tester.hasRunningAnimations, isFalse);
      expect(find.bySemanticsLabel('New record'), findsOneWidget);
      handle.dispose();
    });
  });
}
