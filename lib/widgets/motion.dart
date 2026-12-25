import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_icons.dart';
import '../theme/app_theme.dart';
import '../theme/tokens.dart';

/// Opens, closes and resizes its [child] from the top, the one way content
/// comes and goes inside a page. A null child takes no room; the last one stays
/// to be seen, but not to be used, until it has closed.
class Reveal extends StatefulWidget {
  const Reveal({super.key, required this.child});
  final Widget? child;

  @override
  State<Reveal> createState() => _RevealState();
}

class _RevealState extends State<Reveal> with SingleTickerProviderStateMixin {
  late Widget? _shown = widget.child;
  late final _share =
      AnimationController(vsync: this, value: _shown == null ? 0 : 1)
        ..addStatusListener((status) {
          if (status.isDismissed) setState(() => _shown = null);
        });

  @override
  void didUpdateWidget(Reveal old) {
    super.didUpdateWidget(old);
    final child = widget.child;
    if (child != null) _shown = child;
    if ((child == null) == (old.child == null)) return;
    _share.duration = Motion.of(context, Motion.medium);
    unawaited(child == null ? _share.reverse() : _share.forward());
  }

  @override
  void dispose() {
    _share.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final closing = widget.child == null;
    return AnimatedBuilder(
      animation: _share,
      builder: (_, child) =>
          _BoxShare(share: Motion.curve.transform(_share.value), child: child),
      child: IgnorePointer(
        ignoring: closing,
        child: ExcludeFocus(
          excluding: closing,
          child: ExcludeSemantics(
            excluding: closing,
            child: _shown == null
                ? const SizedBox(width: double.infinity)
                : AnimatedSize(
                    duration: Motion.of(context, Motion.medium),
                    curve: Motion.curve,
                    alignment: Alignment.topCenter,
                    child: _shown,
                  ),
          ),
        ),
      ),
    );
  }
}

class _BoxShare extends SingleChildRenderObjectWidget {
  const _BoxShare({required this.share, super.child});
  final double share;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderBoxShare(share);

  @override
  void updateRenderObject(BuildContext context, _RenderBoxShare object) =>
      object.share = share;
}

/// Takes only the first [share] of its child's height and clips the rest.
class _RenderBoxShare extends RenderProxyBox {
  _RenderBoxShare(this._share);

  double _share;
  set share(double value) {
    if (value == _share) return;
    _share = value;
    markNeedsLayout();
  }

  Size _part(BoxConstraints constraints, Size full) =>
      constraints.constrain(Size(full.width, full.height * _share));

  @override
  void performLayout() {
    child!.layout(constraints, parentUsesSize: true);
    size = _part(constraints, child!.size);
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) =>
      _part(constraints, child!.getDryLayout(constraints));

  @override
  double computeMinIntrinsicHeight(double width) =>
      super.computeMinIntrinsicHeight(width) * _share;

  @override
  double computeMaxIntrinsicHeight(double width) =>
      super.computeMaxIntrinsicHeight(width) * _share;

  @override
  void paint(PaintingContext context, Offset offset) {
    if (_share == 0) return;
    if (_share == 1) return super.paint(context, offset);
    context.pushClipRect(
      needsCompositing,
      offset,
      Offset.zero & size,
      super.paint,
    );
  }
}

/// [Reveal] for the rows of a scroll view.
class SliverReveal extends StatelessWidget {
  const SliverReveal({super.key, required this.open, required this.sliver});
  final bool open;
  final Widget sliver;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder(
    tween: Tween<double>(end: open ? 1 : 0),
    duration: Motion.of(context, Motion.medium),
    curve: Motion.curve,
    builder: (_, share, child) => share == 0
        ? const SliverToBoxAdapter()
        : _SliverShare(share: share, child: child),
    // On its way out it is only there to be seen, like in a [Reveal].
    child: SliverIgnorePointer(ignoring: !open, sliver: sliver),
  );
}

class _SliverShare extends SingleChildRenderObjectWidget {
  const _SliverShare({required this.share, super.child});
  final double share;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderSliverShare(share);

  @override
  void updateRenderObject(BuildContext context, _RenderSliverShare object) =>
      object.share = share;
}

/// Takes only the first [share] of its child's extent and clips the rest.
class _RenderSliverShare extends RenderProxySliver {
  _RenderSliverShare(this._share);

  double _share;
  set share(double value) {
    if (value == _share) return;
    _share = value;
    markNeedsLayout();
  }

  @override
  void performLayout() {
    child!.layout(constraints, parentUsesSize: true);
    final full = child!.geometry!;
    if (_share == 1 || full.scrollOffsetCorrection != null) {
      geometry = full;
      return;
    }
    final extent = full.scrollExtent * _share;
    geometry = SliverGeometry(
      scrollExtent: extent,
      paintExtent: math.min(
        full.paintExtent,
        calculatePaintOffset(constraints, from: 0, to: extent),
      ),
      maxPaintExtent: extent,
      cacheExtent: calculateCacheOffset(constraints, from: 0, to: extent),
      hasVisualOverflow: true,
    );
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (_share == 1) return super.paint(context, offset);
    context.pushClipRect(
      needsCompositing,
      offset,
      Offset.zero & getAbsoluteSize(),
      super.paint,
    );
  }
}

/// Points right and turns down when [open].
class ExpandChevron extends StatelessWidget {
  const ExpandChevron({super.key, required this.open});
  final bool open;

  @override
  Widget build(BuildContext context) => AnimatedRotation(
    turns: open ? 0.25 : 0,
    duration: Motion.of(context, Motion.fast),
    child: const RowChevron(),
  );
}

/// The chevron at the end of a row or card that opens something.
class RowChevron extends StatelessWidget {
  const RowChevron({super.key});

  @override
  Widget build(BuildContext context) => AppIcon(
    AppIcons.chevronRight,
    size: IconSizes.sm,
    color: LiftColors.of(context).muted,
  );
}

/// Drags the row or card at [index] of a reorderable list.
class DragHandle extends StatelessWidget {
  const DragHandle({super.key, required this.index});
  final int index;

  @override
  Widget build(BuildContext context) => ReorderableDragStartListener(
    index: index,
    child: Padding(
      padding: const EdgeInsets.all(Space.md),
      child: AppIcon(AppIcons.drag, color: LiftColors.of(context).muted),
    ),
  );
}

/// How a row or card looks while it is dragged: slightly larger, without the
/// default ground, which would cover the edges of its neighbors. [ground] is
/// for rows that have none of their own.
Widget dragProxy(Widget child, Animation<double> animation, {Color? ground}) =>
    ScaleTransition(
      scale: animation
          .drive(CurveTween(curve: Motion.curve))
          .drive(Tween(begin: 1, end: 1.02)),
      child: Material(
        type: ground == null ? MaterialType.transparency : MaterialType.canvas,
        color: ground,
        borderRadius: ground == null ? null : Radii.smAll,
        child: child,
      ),
    );

/// Felt when a drag starts.
void dragStarted(int _) => HapticFeedback.selectionClick();

/// Swipes a row away to the left. The row stays put while not [enabled].
class SwipeToDelete extends StatelessWidget {
  const SwipeToDelete({
    required super.key,
    this.enabled = true,
    required this.onDelete,
    required this.child,
  });
  final bool enabled;
  final VoidCallback onDelete;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Dismissible(
      key: key!,
      direction: enabled ? DismissDirection.endToStart : DismissDirection.none,
      background: Container(
        color: scheme.error,
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: Space.xl),
        child: AppIcon(AppIcons.trash, color: scheme.onError),
      ),
      onDismissed: (_) => onDelete(),
      child: child,
    );
  }
}
