import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:lift_flow/theme/app_icons.dart';
import 'package:lift_flow/theme/app_theme.dart';
import 'package:lift_flow/theme/tokens.dart';
import 'package:lift_flow/widgets/adaptive.dart';
import 'package:lift_flow/widgets/common.dart';
import 'package:lift_flow/widgets/control_tile.dart';
import 'package:lift_flow/widgets/text_metrics.dart';
import 'package:material_ui/material_ui.dart';

/// Doubles small text and leaves big text alone, like Android 14 and later.
class _Android14Scaler extends TextScaler {
  const _Android14Scaler();

  @override
  double scale(double fontSize) =>
      fontSize >= 100 ? fontSize : fontSize * (fontSize <= 14 ? 2 : 1.5);

  @override
  double get textScaleFactor => 2;
}

void main() {
  Future<void> pump(
    WidgetTester tester,
    Widget child, {
    Size size = const Size(400, 800),
    double scale = 1,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(body: child),
      ),
    );
  }

  Widget opener(Future<void> Function(BuildContext) open) => Builder(
    builder: (context) => TextButton(
      onPressed: () => unawaited(open(context)),
      child: const Text('open'),
    ),
  );

  testWidgets('the pickers switch modes with the icons of the app', (
    tester,
  ) async {
    Finder icon(AppIconData data) =>
        find.byWidgetPredicate((w) => w is AppIcon && w.icon == data);

    await pump(
      tester,
      opener(
        (context) => pickDate(
          context,
          initial: DateTime(2026, 5, 4),
          last: DateTime(2026, 5, 9),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(icon(AppIcons.edit));
    await tester.pumpAndSettle();
    expect(icon(AppIcons.calendar), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    await pump(
      tester,
      opener(
        (context) =>
            pickTime(context, initial: const TimeOfDay(hour: 7, minute: 30)),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(icon(AppIcons.keyboard));
    await tester.pumpAndSettle();
    expect(icon(AppIcons.history), findsOneWidget);
  });

  testWidgets('the rest stepper stops at its limits', (tester) async {
    Future<void> start(int seconds) => pump(
      tester,
      StatefulBuilder(
        key: UniqueKey(),
        builder: (_, set) => RestStepper(
          seconds: seconds,
          onChanged: (v) => set(() => seconds = v),
        ),
      ),
    );
    final more = find.byTooltip('More rest');
    final less = find.byTooltip('Less rest');
    IconButton button(Finder f) => tester.widget(
      find.ancestor(of: f, matching: find.byType(IconButton)).first,
    );
    await start(590);
    await tester.tap(more);
    await tester.pump();
    expect(find.text('10:00'), findsOneWidget);
    expect(button(more).onPressed, isNull);
    await start(20);
    await tester.tap(less);
    await tester.pump();
    expect(find.text('0:15'), findsOneWidget);
    expect(button(less).onPressed, isNull);
  });

  testWidgets('a name can’t be empty, a note can', (tester) async {
    final results = <String?>[];
    await pump(
      tester,
      Column(
        children: [
          opener(
            (c) async => results.add(
              await promptText(c, title: 'Name', action: 'Create'),
            ),
          ),
          Builder(
            builder: (c) => TextButton(
              onPressed: () async => results.add(
                await askNote(c, title: 'Note', hint: 'Hint', initial: 'Old'),
              ),
              child: const Text('note'),
            ),
          ),
        ],
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '   ');
    await tester.pump();
    await tester.tap(find.text('Create'));
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(results, isEmpty);
    await tester.enterText(find.byType(TextField), ' Push ');
    await tester.pump();
    await tester.tap(find.text('Create'));
    await tester.pumpAndSettle();
    expect(results, ['Push']);

    await tester.tap(find.text('note'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove note'));
    await tester.pumpAndSettle();
    expect(results, ['Push', '']);
  });

  testWidgets('a form can’t be changed or left while it saves', (tester) async {
    var taps = 0;
    await pump(
      tester,
      opener(
        (c) => showAppSheet<void>(
          c,
          (_) => DiscardGuard(
            dirty: () => false,
            saving: true,
            child: AppSheet(
              title: 'Form',
              closable: true,
              footer: SheetFooter(label: 'Save', onPressed: () => taps++),
              children: const [SizedBox(height: 100)],
            ),
          ),
          form: true,
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(CloseButton), warnIfMissed: false);
    await tester.tap(find.text('Save'), warnIfMissed: false);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Form'), findsOneWidget);
    expect(taps, 0);
  });

  testWidgets('a form asks before it drops changes', (tester) async {
    var dirty = false;
    await pump(
      tester,
      opener(
        (c) => showAppSheet<void>(
          c,
          (_) => DiscardGuard(
            dirty: () => dirty,
            child: AppSheet(
              title: 'Form',
              closable: true,
              footer: SheetFooter(label: 'Save', onPressed: () {}),
              children: const [SizedBox(height: 100)],
            ),
          ),
          form: true,
        ),
      ),
    );
    Future<void> open() async {
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.text('Form'), findsOneWidget);
    }

    await open();
    await tester.tap(find.byType(CloseButton));
    await tester.pumpAndSettle();
    expect(find.text('Form'), findsNothing);

    dirty = true;
    await open();
    // Neither a swipe nor a tap outside skips the question.
    await tester.drag(find.text('Form'), const Offset(0, 400));
    await tester.pumpAndSettle();
    expect(find.text('Form'), findsOneWidget);
    await tester.tapAt(const Offset(200, 20));
    await tester.pumpAndSettle();
    expect(find.text('Discard changes?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Form'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();
    expect(find.text('Form'), findsNothing);
  });

  testWidgets('a sheet keeps its button in sight and lets go in a tight one', (
    tester,
  ) async {
    Widget sheet() => AppSheet(
      title: 'Long',
      footer: SheetFooter(label: 'Done', onPressed: () {}),
      children: [for (var i = 0; i < 30; i++) ListTile(title: Text('Row $i'))],
    );
    await pump(tester, sheet());
    expect(find.text('Done').hitTestable(), findsOneWidget);
    // More rows wait below the edge.
    double line() => tester
        .widget<AnimatedOpacity>(
          find.descendant(
            of: find.byType(ScrollEdge),
            matching: find.byType(AnimatedOpacity),
          ),
        )
        .opacity;
    await tester.pumpAndSettle();
    expect(line(), 1);
    await tester.drag(
      find.byType(SingleChildScrollView),
      const Offset(0, -4000),
    );
    await tester.pumpAndSettle();
    expect(line(), 0);

    await pump(tester, sheet(), size: const Size(400, 260));
    await tester.pumpAndSettle();
    await tester.drag(
      find.byType(SingleChildScrollView),
      const Offset(0, 4000),
    );
    await tester.pumpAndSettle();
    expect(find.text('Done').hitTestable(), findsNothing);
  });

  testWidgets('a menu runs what was chosen', (tester) async {
    final ran = <String>[];
    await pump(
      tester,
      OverflowMenu(
        tooltip: 'Workout options',
        actions: [
          MenuAction('Do again', () => ran.add('again')),
          MenuAction('Delete workout', () => ran.add('delete'), danger: true),
        ],
      ),
    );
    await tester.tap(find.byTooltip('Workout options'));
    await tester.pumpAndSettle();
    final red = AppTheme.light().colorScheme.error;
    expect(tester.widget<Text>(find.text('Delete workout')).style?.color, red);
    expect(tester.widget<Text>(find.text('Do again')).style, isNull);
    await tester.tap(find.text('Do again'));
    await tester.pumpAndSettle();
    expect(ran, ['again']);
  });

  group('stat tiles', () {
    List<Rect> tiles(WidgetTester tester) => [
      for (final e in find.byType(StatTile).evaluate())
        tester.getRect(find.byWidget(e.widget)),
    ];

    testWidgets('are equal where they fit and share a row where they can', (
      tester,
    ) async {
      await pump(
        tester,
        const StatTiles([('1', 'Sets'), ('2', 'Reps'), ('3', 'Time')]),
      );
      var r = tiles(tester);
      expect({for (final t in r) t.width.round()}, hasLength(1));
      expect({for (final t in r) t.top}, hasLength(1));

      // Too long for equal thirds, but not for one row.
      await pump(
        tester,
        const StatTiles([('1234567', 'A'), ('1', 'B'), ('12', 'C')]),
      );
      r = tiles(tester);
      expect({for (final t in r) t.top}, hasLength(1));
      expect(r[0].width, greaterThan(r[1].width));
      expect(r.last.right, moreOrLessEquals(400));
      expect(tester.takeException(), isNull);
    });

    testWidgets('move to more rows with large text', (tester) async {
      await pump(
        tester,
        const StatTiles([
          ('106.1 kg', 'Best e1RM'),
          ('83.75 kg', 'Heaviest'),
          ('15', 'Sessions'),
        ]),
        size: const Size(320, 640),
        scale: 2,
      );
      final r = tiles(tester);
      expect({for (final t in r) t.top}.length, greaterThan(1));
      expect(r.every((t) => t.right <= 320), isTrue);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('rows of a scroll view open and close step by step', (
    tester,
  ) async {
    Widget list({required bool open}) => CustomScrollView(
      slivers: [
        SliverReveal(
          open: open,
          sliver: SliverList.list(
            children: [for (var i = 0; i < 4; i++) const SizedBox(height: 50)],
          ),
        ),
        const SliverToBoxAdapter(child: Text('below')),
      ],
    );
    double below() => tester.getTopLeft(find.text('below')).dy;

    await pump(tester, list(open: false));
    expect(below(), 0);
    await pump(tester, list(open: true));
    await tester.pump(const Duration(milliseconds: 60));
    expect(below(), inExclusiveRange(0, 200));
    await tester.pumpAndSettle();
    expect(below(), 200);
    await pump(tester, list(open: false));
    await tester.pump(const Duration(milliseconds: 60));
    expect(below(), inExclusiveRange(0, 200));
    await tester.pumpAndSettle();
    expect(below(), 0);
  });

  testWidgets('a scroll edge shows where a reversed list is cut off', (
    tester,
  ) async {
    await pump(
      tester,
      ScrollEdge(
        top: true,
        child: ListView(
          reverse: true,
          children: [for (var i = 0; i < 40; i++) Text('Row $i')],
        ),
      ),
      size: const Size(400, 300),
    );
    await tester.pumpAndSettle();
    List<double> lines() => [
      for (final o in tester.widgetList<AnimatedOpacity>(
        find.byType(AnimatedOpacity),
      ))
        o.opacity,
    ];
    // Starts at the bottom, so the rest is above.
    expect(lines(), [1, 0]);
    await tester.drag(find.byType(ListView), const Offset(0, 5000));
    await tester.pumpAndSettle();
    expect(lines(), [0, 1]);
  });

  testWidgets('the icon of a link button is in line with the text above', (
    tester,
  ) async {
    await pump(
      tester,
      Padding(
        padding: const EdgeInsets.all(Space.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Above'),
            LinkButton('Add note', icon: AppIcons.note, onPressed: () {}),
          ],
        ),
      ),
    );
    expect(
      tester.getTopLeft(find.byType(AppIcon)).dx,
      tester.getTopLeft(find.text('Above')).dx,
    );
  });

  testWidgets('an undo toast brings back what was deleted', (tester) async {
    var undone = 0;
    await pump(
      tester,
      opener(
        (c) async => toastUndo(c, 'Exercise removed', onUndo: () => undone++),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Exercise removed'), findsOneWidget);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(undone, 1);
    expect(find.text('Exercise removed'), findsNothing);
  });

  testWidgets('a page title gets smaller before it is cut off', (tester) async {
    Future<Text> title(String text) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(appBar: PageBar(text)),
        ),
      );
      return tester.widget(find.text(text));
    }

    final sizes = [
      for (final t in ['Push', 'Incline dumbbell bench press on a low bench'])
        (await title(t)).style!.fontSize!,
    ];
    expect(sizes.first, greaterThan(sizes.last));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a section heading is read as written', (tester) async {
    final handle = tester.ensureSemantics();
    await pump(tester, const SectionLabel('Rest timer'));
    expect(find.bySemanticsLabel('Rest timer'), findsOneWidget);
    expect(find.text('REST TIMER'), findsOneWidget);
    expect(
      tester
          .getSemantics(find.bySemanticsLabel('Rest timer'))
          .flagsCollection
          .isHeader,
      isTrue,
    );
    handle.dispose();
  });

  testWidgets('what closes stays to be seen, but not to be used', (
    tester,
  ) async {
    var open = true;
    late StateSetter set;
    var taps = 0;
    await pump(
      tester,
      StatefulBuilder(
        builder: (_, s) {
          set = s;
          return Column(
            children: [
              Reveal(
                child: !open
                    ? null
                    : TextButton(
                        onPressed: () => taps++,
                        child: const Text('Inside'),
                      ),
              ),
              const Text('Below'),
            ],
          );
        },
      ),
    );
    double below() => tester.getTopLeft(find.text('Below')).dy;
    final full = below();
    set(() => open = false);
    await tester.pump();
    await tester.pump(Motion.medium ~/ 4);
    expect(find.text('Inside'), findsOneWidget);
    expect(below(), inExclusiveRange(0, full));
    await tester.tap(find.text('Inside'), warnIfMissed: false);
    expect(taps, 0);

    // Turning back halfway goes on from there.
    set(() => open = true);
    await tester.pumpAndSettle();
    expect(below(), full);

    set(() => open = false);
    await tester.pumpAndSettle();
    expect(find.text('Inside'), findsNothing);
    expect(below(), 0);
  });

  testWidgets('an open sheet follows the theme', (tester) async {
    Widget app(ThemeMode mode) => MaterialApp(
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: mode,
      builder: (_, child) => AdaptiveTheme(child: child!),
      home: ReadableWidth(
        child: Scaffold(
          body: opener(
            (c) => showAppSheet<void>(c, (_) => const Text('In the sheet')),
          ),
        ),
      ),
    );
    await tester.pumpWidget(app(ThemeMode.light));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.pumpWidget(app(ThemeMode.dark));
    await tester.pumpAndSettle();
    final sheet = tester.element(find.text('In the sheet'));
    expect(Theme.of(sheet).brightness, Brightness.dark);
  });

  testWidgets('widths grow with the text as Android 14 scales it', (
    tester,
  ) async {
    late double scale;
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(textScaler: _Android14Scaler()),
        child: Builder(
          builder: (context) {
            scale = textScaleOf(context);
            return const SizedBox();
          },
        ),
      ),
    );
    expect(scale, 2);
  });

  testWidgets('a search closes from the field once it is empty', (
    tester,
  ) async {
    final query = TextEditingController(text: 'bench');
    addTearDown(query.dispose);
    final typed = <String>[];
    var closed = 0;
    Widget search({VoidCallback? onClose}) => SearchField(
      controller: query,
      hintText: 'Search',
      onChanged: typed.add,
      onClose: onClose,
    );
    await pump(tester, search(onClose: () => closed++));
    await tester.tap(find.byTooltip('Clear search'));
    await tester.pump();
    expect(query.text, isEmpty);
    expect(typed, ['']);
    expect(closed, 0);
    await tester.tap(find.byTooltip('Close search'));
    expect(closed, 1);
    // One that is always there, as in a picker, has nothing to close.
    await pump(tester, search());
    expect(find.byType(IconButton), findsNothing);
  });

  testWidgets('a decimal field takes one number', (tester) async {
    final value = TextEditingController();
    addTearDown(value.dispose);
    await pump(
      tester,
      NumberField(controller: value, unit: 'kg', onSubmitted: () {}),
    );
    for (final (typed, taken) in [
      ('82,5', '82,5'),
      ('82,5.', '82,5'),
      ('-3', '82,5'),
      ('NaN', '82,5'),
      ('.5', '.5'),
      ('10000', '.5'),
      ('', ''),
    ]) {
      await tester.enterText(find.byType(TextField), typed);
      expect(value.text, taken, reason: typed);
    }
  });

  testWidgets('a rejected field comes into view while it has the focus', (
    tester,
  ) async {
    final focus = FocusNode();
    final scroll = ScrollController();
    addTearDown(focus.dispose);
    addTearDown(scroll.dispose);
    await pump(
      tester,
      SingleChildScrollView(
        controller: scroll,
        child: Column(
          children: [
            TextField(focusNode: focus, autofocus: true),
            const SizedBox(height: 2000),
          ],
        ),
      ),
    );
    await tester.pump();
    scroll.jumpTo(900);
    await tester.pump();
    expect(focus.hasFocus, isTrue);
    unawaited(revealField(focus));
    await tester.pumpAndSettle();
    expect(scroll.offset, lessThan(1));
  });

  testWidgets('a page keeps its content while it leaves', (tester) async {
    final value = ValueNotifier<String?>('Legs');
    addTearDown(value.dispose);
    await pump(
      tester,
      opener(
        (context) => Navigator.push<void>(
          context,
          MaterialPageRoute(
            builder: (_) => ValueListenableBuilder(
              valueListenable: value,
              builder: (_, name, _) => KeepWhileLeaving(
                value: name,
                builder: (_, name) => Scaffold(body: Text(name ?? 'Not found')),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    Navigator.pop(tester.element(find.text('Legs')));
    value.value = null;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Legs'), findsOneWidget);
    expect(find.text('Not found'), findsNothing);
    await tester.pumpAndSettle();

    // Gone while it stays open, it says so.
    value.value = 'Push';
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    value.value = null;
    await tester.pump();
    expect(find.text('Not found'), findsOneWidget);
  });

  testWidgets('rows on their way out can’t be tapped', (tester) async {
    var taps = 0;
    Widget list({required bool open}) => CustomScrollView(
      slivers: [
        SliverReveal(
          open: open,
          sliver: SliverToBoxAdapter(
            child: ListTile(title: const Text('Row'), onTap: () => taps++),
          ),
        ),
      ],
    );
    await pump(tester, list(open: true));
    await tester.tap(find.text('Row'));
    expect(taps, 1);
    await pump(tester, list(open: false));
    await tester.pump(const Duration(milliseconds: 20));
    await tester.tapAt(const Offset(40, 10));
    expect(taps, 1);
    await tester.pumpAndSettle();
    expect(find.text('Row'), findsNothing);
  });

  testWidgets('a page title stays above the cards at large text', (
    tester,
  ) async {
    await pump(
      tester,
      const Align(
        alignment: Alignment.topLeft,
        child: SizedBox(width: 300, child: PageTitle('Edit template')),
      ),
      scale: 1.6,
    );
    final title = find.text('Edit template');
    final size = tester.getBottomRight(title) - tester.getTopLeft(title);
    // One line, scaled down to the room there is.
    expect(size.dx, lessThanOrEqualTo(300));
    expect(size.dy, inInclusiveRange(22, 40));
  });

  testWidgets('a page title keeps clear of a filled button', (tester) async {
    await pump(
      tester,
      Scaffold(
        appBar: PageBar(
          'Edit template',
          actions: [FilledButton(onPressed: () {}, child: const Text('Save'))],
        ),
      ),
      size: const Size(360, 780),
      scale: 1.6,
    );
    expect(
      tester.getTopLeft(find.byType(FilledButton)).dx -
          tester.getBottomRight(find.text('Edit template')).dx,
      greaterThanOrEqualTo(Space.sm),
    );
  });

  testWidgets('loading shows late, also without animations', (tester) async {
    double opacity() => tester
        .widget<FadeTransition>(
          find.descendant(
            of: find.byType(LoadingView),
            matching: find.byType(FadeTransition),
          ),
        )
        .opacity
        .value;
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await pump(tester, const LoadingView());
    await tester.pump(const Duration(milliseconds: 500));
    expect(opacity(), 0);
    await tester.pump(const Duration(milliseconds: 100));
    expect(opacity(), 1);
    await tester.pumpAndSettle();
  });

  testWidgets('a stepper is in line with its title where it drops below', (
    tester,
  ) async {
    await pump(
      tester,
      ListView(
        children: [
          ControlTile(
            title: 'Rest after each set',
            controlInset: ValueStepper.inset,
            control: RestStepper(seconds: 90, onChanged: (_) {}),
          ),
        ],
      ),
      size: const Size(320, 640),
      scale: 1.6,
    );
    final title = tester.getRect(find.text('Rest after each set'));
    final icons = find.byType(AppIcon);
    expect(tester.getTopLeft(icons.first).dy, greaterThan(title.bottom));
    expect(tester.getTopLeft(icons.first).dx, title.left);
    expect(title.left, Space.lg);
  });
}
