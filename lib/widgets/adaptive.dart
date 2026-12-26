import 'package:material_ui/material_ui.dart';

import '../theme/app_icons.dart';
import '../theme/app_theme.dart';
import '../theme/tokens.dart';

/// Adaptive layout, by window width only (never device type or orientation).
///
/// - From [kMediumWidth] `AppShell` swaps the bottom bar for a rail.
/// - From [kExpandedWidth] a tab with a list shows it beside its detail. The
///   route tree is the same at every width: the tab's routes sit in a
///   `ShellRoute` whose builder is a [ListDetail], and the tab root is a
///   [ListRoot]. Wide, the list is built in the left pane instead of the root
///   page, and the nested navigator, now starting at a placeholder, fills the
///   right pane. The list is a new widget on each side of the breakpoint, so
///   state that should survive the crossing lives in a provider.
/// - Every route body is wrapped in [ReadableWidth], which caps it at
///   [kMaxContentWidth].
///
/// Everything else keeps its place in the widget tree at every width, so
/// crossing a breakpoint never rebuilds a detail or a full-screen route.
enum WindowSize {
  compact,
  medium,
  expanded;

  static WindowSize of(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    return width >= kExpandedWidth
        ? expanded
        : width >= kMediumWidth
        ? medium
        : compact;
  }

  /// Navigation rail instead of the bottom bar.
  bool get hasRail => this != compact;

  /// List and detail side by side.
  bool get twoPane => this == expanded;
}

const kMediumWidth = 600.0;
const kExpandedWidth = 840.0;

/// Widest a single column of content gets.
const kMaxContentWidth = 640.0;

/// Centers a screen and caps its width. Does nothing on a phone.
class ReadableWidth extends StatelessWidget {
  const ReadableWidth({
    super.key,
    this.alignment = Alignment.center,
    required this.child,
  });
  final Alignment alignment;
  final Widget child;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: Theme.of(context).scaffoldBackgroundColor,
    child: Align(
      alignment: alignment,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: kMaxContentWidth),
        child: child,
      ),
    ),
  );
}

/// Keeps app bars in the color of the page on a wide window, where they are no
/// wider than their pane and would stand out from the ground beside it once
/// something scrolls below. Goes above the navigator, because sheets, dialogs
/// and menus hold on to any theme they find below it.
///
/// On a narrow one it sets their color again: while the app fades from one
/// theme to another, only the color for a page that isn’t scrolled is left.
class AdaptiveTheme extends StatelessWidget {
  const AdaptiveTheme({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final page = theme.scaffoldBackgroundColor;
    return Theme(
      data: theme.copyWith(
        appBarTheme: theme.appBarTheme.copyWith(
          backgroundColor: WindowSize.of(context) == WindowSize.compact
              ? AppTheme.barColor(
                  page: page,
                  surface: theme.colorScheme.surface,
                )
              : page,
        ),
      ),
      child: child,
    );
  }
}

/// The color of an app bar with or without content scrolled below it, for what
/// belongs to it.
Color appBarColor(BuildContext context, {required bool scrolled}) {
  final theme = Theme.of(context);
  return WidgetStateProperty.resolveAs(
    theme.appBarTheme.backgroundColor ?? theme.scaffoldBackgroundColor,
    {if (scrolled) WidgetState.scrolledUnder},
  );
}

/// Tells whether a scrolling [child] has content hidden above it, for the
/// [appBarColor] of a header that can’t follow its list by itself.
class ScrolledListener extends StatelessWidget {
  const ScrolledListener({
    super.key,
    required this.onChanged,
    required this.child,
  });

  /// Called on every scroll, also while the answer stays the same.
  final ValueChanged<bool> onChanged;
  final Widget child;

  bool _update(int depth, ScrollMetrics m) {
    if (depth == 0 && m.axis == Axis.vertical) {
      final reversed = m.axisDirection == AxisDirection.up;
      onChanged((reversed ? m.extentAfter : m.extentBefore) > 0);
    }
    return false;
  }

  @override
  Widget build(BuildContext context) =>
      NotificationListener<ScrollMetricsNotification>(
        onNotification: (n) => _update(n.depth, n.metrics),
        child: NotificationListener<ScrollUpdateNotification>(
          onNotification: (n) => _update(n.depth, n.metrics),
          child: child,
        ),
      );
}

/// How wide the list of a [ListDetail] is.
double listPaneWidth(BuildContext context) =>
    (MediaQuery.sizeOf(context).width * 0.36).clamp(320, 400);

bool _twoPane(BuildContext context, bool enabled) =>
    enabled && WindowSize.of(context).twoPane;

/// Shell of a list tab: [list] beside [detail] (the nested navigator) on an
/// expanded window, [detail] alone otherwise. Turn it off with [enabled] where
/// the list leads to no detail.
class ListDetail extends StatelessWidget {
  const ListDetail({
    super.key,
    required this.list,
    required this.detail,
    this.enabled = true,
  });
  final Widget list;
  final Widget detail;
  final bool enabled;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      if (_twoPane(context, enabled)) ...[
        SizedBox(width: listPaneWidth(context), child: list),
        const VerticalDivider(),
      ],
      Expanded(child: detail),
    ],
  );
}

/// Root page of a list tab: the [list], or [placeholder] while a [ListDetail]
/// with the same [enabled] shows the list beside it. Without a detail the list
/// still starts where the pane would, so switching between the two moves
/// nothing.
class ListRoot extends StatelessWidget {
  const ListRoot({
    super.key,
    required this.list,
    required this.placeholder,
    this.enabled = true,
  });
  final Widget list;
  final Widget placeholder;
  final bool enabled;

  @override
  Widget build(BuildContext context) => _twoPane(context, enabled)
      ? placeholder
      : ReadableWidth(
          alignment: WindowSize.of(context).twoPane
              ? Alignment.centerLeft
              : Alignment.center,
          child: list,
        );
}

/// Fills the detail pane while nothing is selected.
class DetailPlaceholder extends StatelessWidget {
  const DetailPlaceholder({super.key, required this.icon, required this.text});
  final AppIconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final muted = LiftColors.of(context).muted;
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(Space.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AppIcon(icon, size: IconSizes.lg, color: muted),
              const SizedBox(height: Space.md),
              Text(
                text,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleMedium
                    ?.copyWith(color: muted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
