import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lift_flow/app.dart';
import 'package:lift_flow/data/database.dart';
import 'package:lift_flow/data/settings_repository.dart';
import 'package:lift_flow/features/settings/settings_screen.dart';
import 'package:lift_flow/providers.dart';
import 'package:lift_flow/router.dart';
import 'package:lift_flow/services/notifications.dart';
import 'package:material_ui/material_ui.dart';

class _NoNotifications extends NotificationService {
  @override
  Future<bool> canScheduleExact() async => true;
  @override
  Future<void> clear() async {}
}

/// The real app, whose theme fades when it changes.
void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  testWidgets('a tap in the settings leaves the header alone', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    // The two plugins whose absence the app doesn't expect.
    tester.binding.defaultBinaryMessenger
      ..setMockMethodCallHandler(
        const MethodChannel('home_widget/updates'),
        (_) async => null,
      )
      ..setMockMessageHandler(
        'dev.flutter.pigeon.wakelock_plus_platform_interface'
        '.WakelockPlusApi.toggle',
        (_) async => const StandardMessageCodec().encodeMessage([null]),
      );
    final db = AppDatabase(NativeDatabase.memory());
    final settings = (await tester.runAsync(
      () => SettingsRepository(db).get(),
    ))!;
    final container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        initialSettingsProvider.overrideWithValue(settings),
        notificationsProvider.overrideWithValue(_NoNotifications()),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const LiftFlowApp(),
      ),
    );
    await tester.pumpAndSettle();
    container.read(routerProvider).go('/settings');
    await tester.pumpAndSettle();

    final screen = find.byType(SettingsScreen);
    ThemeData theme() => Theme.of(tester.element(screen));
    Color? header() => tester
        .widget<Material>(
          find
              .descendant(
                of: find.descendant(of: screen, matching: find.byType(AppBar)),
                matching: find.byType(Material),
              )
              .first,
        )
        .color;
    Future<void> tapAndWatch(Finder control) async {
      await tester.tap(control);
      for (var i = 0; i < 15; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 2)),
        );
        await tester.pump(const Duration(milliseconds: 20));
        expect(header(), theme().colorScheme.surface, reason: 'frame $i');
      }
    }

    Future<void> scrollTo(String title) async {
      await tester.scrollUntilVisible(
        find.text(title),
        300,
        scrollable: find
            .descendant(of: screen, matching: find.byType(Scrollable))
            .first,
      );
      // Clear of the bars.
      await Scrollable.ensureVisible(
        tester.element(find.text(title)),
        alignment: 0.5,
      );
      await tester.pumpAndSettle();
    }

    expect(header(), theme().scaffoldBackgroundColor);
    await scrollTo('Keep screen on');
    expect(header(), theme().colorScheme.surface);
    expect(header(), isNot(theme().scaffoldBackgroundColor));

    final before = theme();
    await tapAndWatch(find.text('Keep screen on'));
    expect(theme(), before, reason: 'nothing to fade to');

    await scrollTo('Pure black');
    // Also while it fades to another theme.
    await tapAndWatch(find.text('Dark'));
    expect(theme().brightness, Brightness.dark);
    await tapAndWatch(find.text('Pure black'));
    expect(theme().scaffoldBackgroundColor, Colors.black);

    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    // Closing waits on stream cleanup that never runs in the test zone.
    await tester.pump(const Duration(seconds: 1));
  });
}
