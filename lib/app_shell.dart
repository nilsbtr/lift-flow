import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'domain/units.dart';
import 'providers.dart';
import 'theme/app_icons.dart';
import 'theme/app_theme.dart';
import 'theme/tokens.dart';
import 'widgets/adaptive.dart';
import 'widgets/periodic_builder.dart';

const _tabs = [
  (AppIcons.home, AppIcons.homeSolid, 'Home'),
  (AppIcons.history, AppIcons.historySolid, 'History'),
  (AppIcons.progress, AppIcons.progressSolid, 'Progress'),
  (AppIcons.dumbbell, AppIcons.dumbbellSolid, 'Gym'),
  (AppIcons.settings, AppIcons.settingsSolid, 'Settings'),
];

/// Tabs with a bottom bar on a phone and a rail from [kMediumWidth], where the
/// live workout bar moves under the content. See [WindowSize] for the layout.
class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key, required this.shell});
  final StatefulNavigationShell shell;

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  StatefulNavigationShell get shell => widget.shell;

  /// Tabs that may still show a record from before an import or a reset. They
  /// start over when they are opened.
  final _stale = <int>{};

  void _select(int i) => shell.goBranch(
    i,
    initialLocation: _stale.remove(i) || i == shell.currentIndex,
  );

  @override
  Widget build(BuildContext context) {
    ref.listen(dataResetProvider, (_, _) {
      _stale.addAll(Iterable.generate(_tabs.length));
    });
    final rail = WindowSize.of(context).hasRail;
    // Back from another tab's root returns to Home before leaving the app.
    return PopScope(
      canPop: shell.currentIndex == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _select(0);
      },
      child: Scaffold(
        body: Row(
          children: [
            if (rail) _Rail(index: shell.currentIndex, onSelect: _select),
            // The rail has taken the left inset; without a bottom bar the
            // content has to clear the gesture bar itself.
            Expanded(
              // The body's own context: the Scaffold has already made room
              // for the keyboard, and the tab screens' Scaffolds must not
              // make room again, or their content is squeezed out of reach.
              child: Builder(
                builder: (context) => MediaQuery.removePadding(
                  context: context,
                  removeLeft: rail,
                  removeBottom: rail,
                  child: Column(
                    children: [
                      Expanded(
                        child: SafeArea(
                          top: false,
                          left: false,
                          right: rail,
                          bottom: false,
                          child: shell,
                        ),
                      ),
                      // Reaches the edge of the window.
                      if (rail)
                        _LiveBar(inset: MediaQuery.paddingOf(context).bottom),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
        bottomNavigationBar: rail
            ? null
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const _LiveBar(),
                  // Labels are fixed-height; cap their scaling so they stay on one line.
                  MediaQuery.withClampedTextScaling(
                    maxScaleFactor: 1.15,
                    child: NavigationBar(
                      selectedIndex: shell.currentIndex,
                      onDestinationSelected: _select,
                      destinations: [
                        for (final (icon, selected, label) in _tabs)
                          NavigationDestination(
                            icon: AppIcon(icon),
                            selectedIcon: AppIcon(selected),
                            label: label,
                          ),
                      ],
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

/// The bottom bar's destinations as a rail. Scrolls when a landscape phone is
/// too short for all five.
class _Rail extends StatelessWidget {
  const _Rail({required this.index, required this.onSelect});
  final int index;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) => MediaQuery.withClampedTextScaling(
    maxScaleFactor: 1.15,
    child: NavigationRail(
      selectedIndex: index,
      onDestinationSelected: onSelect,
      scrollable: true,
      destinations: [
        for (final (icon, selected, label) in _tabs)
          NavigationRailDestination(
            icon: AppIcon(icon),
            selectedIcon: AppIcon(selected),
            label: Text(label),
          ),
      ],
    ),
  );
}

/// Compact bar above the bottom bar, or under the content beside the rail,
/// showing the running workout.
class _LiveBar extends ConsumerWidget {
  const _LiveBar({this.inset = 0});

  /// Room for the gesture bar below, which is there without a workout too.
  final double inset;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final live = ref.watch(liveWorkoutProvider);
    final rest = ref.watch(restTimerProvider);
    final colors = LiftColors.of(context);
    final t = Theme.of(context).textTheme;
    final onLive = Theme.of(context).colorScheme.onSecondary;

    final bar = AnimatedSize(
      duration: Motion.of(context, Motion.medium),
      curve: Motion.curve,
      alignment: Alignment.bottomCenter,
      child: live == null
          ? const SizedBox(width: double.infinity)
          : Material(
              color: colors.done,
              child: InkWell(
                onTap: () => context.go('/workout'),
                child: SafeArea(
                  top: false,
                  bottom: false,
                  child: Center(
                    heightFactor: 1,
                    child: Container(
                      // As wide as the content above it.
                      constraints: const BoxConstraints(
                        minHeight: kMinTap,
                        maxWidth: kMaxContentWidth,
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: Space.lg,
                        vertical: Space.md,
                      ),
                      child: DefaultTextStyle.merge(
                        style: t.titleSmall?.copyWith(color: onLive),
                        child: IconTheme.merge(
                          data: IconThemeData(
                            color: onLive,
                            size: IconSizes.sm,
                          ),
                          child: Row(
                            children: [
                              const AppIcon(AppIcons.playSolid),
                              const SizedBox(width: Space.sm),
                              Expanded(
                                child: Text(
                                  live.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (rest != null)
                                PeriodicBuilder(
                                  period: const Duration(seconds: 1),
                                  anchor: rest.endsAt,
                                  builder: (_) => Text(
                                    'Rest ${fmtClock(rest.remainingSeconds())}',
                                    style: const TextStyle(
                                      fontFeatures: Fonts.tabular,
                                    ),
                                  ),
                                )
                              else
                                PeriodicBuilder(
                                  period: const Duration(minutes: 1),
                                  anchor: live.startedAt,
                                  builder: (_) => Text(
                                    fmtDuration(
                                      DateTime.now().difference(live.startedAt),
                                    ),
                                  ),
                                ),
                              const SizedBox(width: Space.xs),
                              const AppIcon(AppIcons.chevronRight),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
    );
    return Column(
      children: [
        bar,
        AnimatedContainer(
          duration: Motion.of(context, Motion.medium),
          height: inset,
          color: live == null ? Colors.transparent : colors.done,
        ),
      ],
    );
  }
}
