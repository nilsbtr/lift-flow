import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import '../theme/tokens.dart';
import 'dialogs.dart';

/// Opens a sheet clear of the keyboard and the gesture bar.
///
/// A [form] can't be swiped away, because a swipe would skip its
/// [DiscardGuard]. It has a close button in its [SheetHeader] instead of the
/// drag handle.
Future<T?> showAppSheet<T>(
  BuildContext context,
  WidgetBuilder builder, {
  bool form = false,
}) => showModalBottomSheet<T>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  useRootNavigator: true,
  enableDrag: !form,
  showDragHandle: !form,
  builder: (ctx) {
    final inset = MediaQuery.viewInsetsOf(ctx).bottom;
    final safe = MediaQuery.paddingOf(ctx).bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: inset > safe ? inset : safe),
      child: MediaQuery.removePadding(
        context: ctx,
        removeBottom: true,
        child: Builder(builder: builder),
      ),
    );
  },
);

/// Asks before back, the close button or a tap outside throws away changes.
/// Needs a sheet opened as a form, or a page.
class DiscardGuard extends StatelessWidget {
  const DiscardGuard({
    super.key,
    required this.dirty,
    this.canPop = false,
    this.saving = false,
    this.onDiscard,
    required this.child,
  });

  /// Whether there is something to lose, asked on the way out.
  final ValueGetter<bool> dirty;

  /// True while there is nothing to lose, on a page that rebuilds when that
  /// changes. It keeps the preview of Android’s back gesture.
  final bool canPop;

  /// Until the save is through, nothing can be changed or closed.
  final bool saving;
  final VoidCallback? onDiscard;
  final Widget child;

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: canPop && !saving,
    onPopInvokedWithResult: (didPop, _) async {
      if (didPop || saving) return;
      if (dirty()) {
        if (!await confirmDiscard(context)) return;
        onDiscard?.call();
      }
      if (context.mounted) Navigator.pop(context);
    },
    child: AbsorbPointer(absorbing: saving, child: child),
  );
}

/// Title of a sheet, with an optional line below it.
class SheetHeader extends StatelessWidget {
  const SheetHeader(
    this.title, {
    super.key,
    this.message,
    this.closable = false,
  });
  final String title;
  final String? message;

  /// Shows the close button of a form.
  final bool closable;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final heading = Semantics(
      container: true,
      header: true,
      child: Text(
        title,
        style: t.titleLarge,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
    );
    return Padding(
      padding: EdgeInsets.fromLTRB(
        Space.lg,
        closable ? Space.sm : 0,
        closable ? Space.xs : Space.lg,
        closable && message == null ? 0 : Space.sm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: closable ? 0 : Space.xs,
        children: [
          if (closable)
            Row(
              children: [
                Expanded(child: heading),
                const CloseButton(),
              ],
            )
          else
            heading,
          if (message case final m?)
            Padding(
              // Only the button goes out to the edge.
              padding: EdgeInsets.only(right: closable ? Space.md : 0),
              child: Text(
                m,
                style: t.bodyMedium?.copyWith(
                  color: LiftColors.of(context).muted,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// The button that completes a sheet. It stays put while the sheet scrolls.
class SheetFooter extends StatelessWidget {
  const SheetFooter({
    super.key,
    required this.label,
    required this.onPressed,
    this.secondary,
  });
  final String label;
  final VoidCallback? onPressed;

  /// A quieter way out below the button, e.g. "Remove exercise".
  final Widget? secondary;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(
      Space.lg,
      Space.sm,
      Space.lg,
      secondary == null ? Space.lg : Space.sm,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        FilledButton(onPressed: onPressed, child: Text(label)),
        ?secondary,
      ],
    ),
  );
}

/// A sheet as tall as its content. The [footer] and the title of a form stay
/// put while the rest scrolls, unless the keyboard leaves too little room.
class AppSheet extends StatelessWidget {
  const AppSheet({
    super.key,
    required this.title,
    this.message,
    this.closable = false,
    this.inset = false,
    required this.children,
    this.footer,
  });
  final String title;
  final String? message;

  /// See [SheetHeader.closable].
  final bool closable;

  /// Gives [children] the side padding that rows already bring.
  final bool inset;
  final List<Widget> children;
  final Widget? footer;

  /// Below this height nothing is pinned, so the content keeps the room.
  static const tightHeight = 300.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final tight = box.maxHeight < tightHeight;
      final header = SheetHeader(title, message: message, closable: closable);
      final pinHeader = closable && !tight;
      // Keyed, so a focused field keeps its place when the rest moves.
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (pinHeader) header,
          Flexible(
            key: const ValueKey('body'),
            child: ScrollEdge(
              top: pinHeader,
              bottom: footer != null && !tight,
              child: SingleChildScrollView(
                padding: EdgeInsets.only(bottom: footer == null ? Space.lg : 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (!pinHeader) header,
                    Padding(
                      key: const ValueKey('content'),
                      padding: EdgeInsets.symmetric(
                        horizontal: inset ? Space.lg : 0,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: children,
                      ),
                    ),
                    if (tight) ?footer,
                  ],
                ),
              ),
            ),
          ),
          if (!tight) ?footer,
        ],
      );
    },
  );
}

/// Draws a hairline where a scrolling [child] is cut off, while more of it is
/// hidden there: above it at the [top], below it at the [bottom].
class ScrollEdge extends StatefulWidget {
  const ScrollEdge({
    super.key,
    this.top = false,
    this.bottom = true,
    required this.child,
  });
  final bool top;
  final bool bottom;
  final Widget child;

  @override
  State<ScrollEdge> createState() => _ScrollEdgeState();
}

class _ScrollEdgeState extends State<ScrollEdge> {
  bool _above = false;
  bool _below = false;

  bool _update(ScrollMetrics m) {
    if (m.axis != Axis.vertical) return false;
    final before = m.extentBefore > 0.5;
    final after = m.extentAfter > 0.5;
    final reversed = m.axisDirection == AxisDirection.up;
    final (above, below) = reversed ? (after, before) : (before, after);
    if (above != _above || below != _below) {
      setState(() {
        _above = above;
        _below = below;
      });
    }
    return false;
  }

  Widget _line({required bool shown}) => AnimatedOpacity(
    opacity: shown ? 1 : 0,
    duration: Motion.of(context, Motion.fast),
    child: const Divider(),
  );

  @override
  Widget build(BuildContext context) =>
      NotificationListener<ScrollMetricsNotification>(
        onNotification: (n) => n.depth == 0 && _update(n.metrics),
        child: NotificationListener<ScrollUpdateNotification>(
          onNotification: (n) => n.depth == 0 && _update(n.metrics),
          child: Stack(
            fit: StackFit.passthrough,
            children: [
              widget.child,
              if (widget.top)
                Positioned(
                  left: 0,
                  right: 0,
                  top: 0,
                  child: _line(shown: _above),
                ),
              if (widget.bottom)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: _line(shown: _below),
                ),
            ],
          ),
        ),
      );
}
