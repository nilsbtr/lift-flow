import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lift_flow/data/database.dart';
import 'package:lift_flow/data/exercise_repository.dart';
import 'package:lift_flow/data/settings_repository.dart';
import 'package:lift_flow/data/template_repository.dart';
import 'package:lift_flow/data/workout_repository.dart';
import 'package:lift_flow/features/home/home_screen.dart';
import 'package:lift_flow/features/settings/settings_screen.dart';
import 'package:lift_flow/providers.dart';
import 'package:lift_flow/services/notifications.dart';
import 'package:lift_flow/theme/app_icons.dart';
import 'package:lift_flow/theme/app_theme.dart';
import 'package:material_ui/material_ui.dart';

/// Settings asks the plugin about exact alarms when it opens.
class _NoNotifications extends NotificationService {
  @override
  Future<bool> canScheduleExact() async => true;
}

final _chevron = find.byWidgetPredicate(
  (w) => w is AppIcon && w.icon == AppIcons.chevronRight,
);

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  group('last done caption', () {
    final now = DateTime(2026, 12, 20, 18);

    test('keeps today and yesterday lowercase in the sentence', () {
      expect(
        lastDoneCaption(DateTime(2026, 12, 20, 9), now),
        'Last done today',
      );
      expect(
        lastDoneCaption(DateTime(2026, 12, 19, 23), now),
        'Last done yesterday',
      );
      expect(
        lastDoneCaption(DateTime(2026, 12, 17), now),
        'Last done 3 days ago',
      );
    });

    test('keeps the month name capitalized', () {
      expect(lastDoneCaption(DateTime(2026, 11, 28), now), 'Last done 28 Nov');
      expect(
        lastDoneCaption(DateTime(2025, 11, 28), now),
        'Last done 28 Nov 2025',
      );
    });
  });

  group('settings rows', () {
    late AppDatabase db;
    setUp(() => db = AppDatabase(NativeDatabase.memory()));
    tearDown(() => db.close());

    Future<void> pump(
      WidgetTester tester, {
      double width = 400,
      double textScale = 1,
    }) async {
      tester.view.physicalSize = Size(width, 6000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final settings = (await tester.runAsync(
        () => SettingsRepository(db).get(),
      ))!;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            initialSettingsProvider.overrideWithValue(settings),
            dynamicSchemesProvider.overrideWithValue(null),
            notificationsProvider.overrideWithValue(_NoNotifications()),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(textScale)),
              child: child!,
            ),
            home: const SettingsScreen(),
          ),
        ),
      );
      await tester.pump();
    }

    Finder row(String title) =>
        find.ancestor(of: find.text(title), matching: find.byType(ListTile));

    Future<void> close(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      // Closing waits on stream cleanup that never runs in the test zone.
      await tester.pump(const Duration(seconds: 1));
    }

    testWidgets('rows that open a dialog, sheet or page end in a chevron', (
      tester,
    ) async {
      await pump(tester);
      for (final title in [
        'Body weight',
        'Bar weight',
        'SZ bar weight',
        'Plates',
        'Reminder time',
        'Muscle balance band',
        'Licenses',
      ]) {
        expect(
          find.descendant(of: row(title), matching: _chevron),
          findsOneWidget,
          reason: title,
        );
      }
      // Values stay next to their chevron.
      expect(
        find.descendant(of: row('Body weight'), matching: find.text('Not set')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: row('Muscle balance band'),
          matching: find.text('10–20 sets'),
        ),
        findsOneWidget,
      );

      // Switches, steppers, segments and direct actions don't get one.
      for (final title in [
        'Keep screen on',
        'App lock',
        'Default rest',
        'Weekly goal',
        'Export backup',
        'Export sets as CSV',
        'Import backup',
        'Delete all data',
        'Version',
      ]) {
        expect(
          find.descendant(of: row(title), matching: _chevron),
          findsNothing,
          reason: title,
        );
      }
      expect(_chevron, findsNWidgets(7));

      // A chevron row still opens its dialog.
      await tester.tap(row('Muscle balance band'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      await close(tester);
    });

    testWidgets('fits 320 dp at twice the text size', (tester) async {
      await pump(tester, width: 320, textScale: 2);
      expect(tester.takeException(), isNull);
      // The title keeps room next to its value.
      final title = tester.getSize(find.text('Muscle balance band'));
      expect(title.width, greaterThan(60));
      // Segments that don't fit drop below their title.
      final theme = tester.getTopLeft(find.text('Theme'));
      final segments = tester.getTopLeft(
        find.byType(SegmentedButton<ThemePref>),
      );
      expect(segments.dy, greaterThan(theme.dy));
      await close(tester);
    });
  });

  group('home templates', () {
    late AppDatabase db;
    setUp(() => db = AppDatabase(NativeDatabase.memory()));
    tearDown(() => db.close());

    testWidgets('leads with the template that is up next', (tester) async {
      tester.view.physicalSize = const Size(400, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final handle = tester.ensureSemantics();
      final templates = TemplateRepository(db);
      final settings = (await tester.runAsync(
        () => SettingsRepository(db).get(),
      ))!;
      Workout? live;
      Future<void> settle() async {
        for (var i = 0; i < 2; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 100)),
          );
          await tester.pump();
        }
      }

      // Nothing may watch the database while the test writes to it.
      Future<void> open({Future<void> Function()? after}) async {
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 1));
        if (after != null) await tester.runAsync(after);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              databaseProvider.overrideWithValue(db),
              initialSettingsProvider.overrideWithValue(settings),
              liveWorkoutProvider.overrideWithValue(live),
            ],
            child: MaterialApp(
              theme: AppTheme.light(),
              home: const HomeScreen(),
            ),
          ),
        );
        await settle();
      }

      await open();
      expect(find.text('Start workout'), findsOneWidget);
      expect(find.text('Manage'), findsNothing);

      await open(
        after: () async {
          final push = await templates.save(name: 'Push', items: const []);
          await templates.save(name: 'Pull', items: const []);
          final wid = await WorkoutRepository(db).start(templateId: push);
          await (db.update(db.workouts)..where((w) => w.id.equals(wid))).write(
            WorkoutsCompanion(endedAt: Value(DateTime.now())),
          );
        },
      );
      expect(find.widgetWithText(FilledButton, 'Start Pull'), findsOneWidget);
      expect(find.text('Start empty workout'), findsOneWidget);
      // A trained day opens for a screen reader too.
      expect(
        tester.getSemantics(find.bySemanticsLabel(RegExp(', trained'))),
        isSemantics(isButton: true, hasTapAction: true),
      );

      // The live bar resumes a running workout, so Home doesn’t offer another.
      await open(
        after: () async {
          await WorkoutRepository(db).start();
          live = await WorkoutRepository(db).getLive();
        },
      );
      expect(find.byType(FilledButton), findsNothing);
      expect(find.text('Start empty workout'), findsNothing);
      handle.dispose();
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('the card previews and the play button starts', (tester) async {
      tester.view.physicalSize = const Size(400, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final handle = tester.ensureSemantics();
      final settings = (await tester.runAsync(() async {
        final id = await TemplateRepository(db)
            .save(name: 'Push', items: const []);
        final ex = await ExerciseRepository(db).create(
          name: 'Bench press',
          muscleGroup: MuscleGroup.chest,
          trackingType: TrackingType.weights,
        );
        final repo = WorkoutRepository(db);
        final wid = await repo.start(templateId: id);
        final (_, sets) = await repo.addExercise(
          wid,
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
        await repo.finish(wid, bodyweightKg: null);
        return SettingsRepository(db).get();
      }))!;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            initialSettingsProvider.overrideWithValue(settings),
          ],
          child: MaterialApp(theme: AppTheme.light(), home: const HomeScreen()),
        ),
      );
      for (var i = 0; i < 2; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pump();
      }

      expect(find.text('Last done today'), findsOneWidget);
      expect(find.byTooltip('Start Push'), findsOneWidget);
      // Screen readers announce the card’s tap as a preview, apart from the
      // start button.
      final card = tester.getSemantics(
        find.byWidgetPredicate(
          (w) =>
              w is Semantics && w.properties.hintOverrides?.onTapHint != null,
        ),
      );
      expect(card, isSemantics(onTapHint: 'Preview', hasTapAction: true));
      expect(card.label, contains('Last done today'));
      expect(
        tester.getSemantics(find.byTooltip('Start Push')),
        isSemantics(isButton: true, tooltip: 'Start Push'),
      );

      await tester.tap(find.text('Last done today'));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.widgetWithText(FilledButton, 'Start Push'),
        ),
        findsOneWidget,
      );
      handle.dispose();
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    });
  });
}
