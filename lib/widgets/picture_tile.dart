import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/app_icons.dart';
import '../theme/app_theme.dart';
import '../theme/tokens.dart';
import 'drawing.dart';
import 'text_metrics.dart';

/// An answer shown as a picture. Put them into [PictureTiles].
class PictureTile extends StatelessWidget {
  const PictureTile({
    super.key,
    required this.drawing,
    required this.title,
    this.example,
    this.likely = false,
    this.selected = false,
    required this.onTap,
  }) : icon = null;

  /// An action between the answers, with an icon in place of the picture.
  const PictureTile.action({
    super.key,
    required AppIconData this.icon,
    required this.title,
    required this.onTap,
  }) : drawing = null,
       example = null,
       likely = false,
       selected = false;

  final AppDrawing? drawing;
  final AppIconData? icon;
  final String title;
  final String? example;

  /// Marks the usual answer.
  final bool likely;
  final bool selected;

  /// Null when the answer can't be given.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = CardText.of(context);
    final columns = _Columns.of(context);
    final wide = columns == 1;
    final large = textScaleOf(context) > 1.5;
    final height = columns == 2
        ? 72.0
        : large
        ? 36.0
        : 52.0;
    final enabled = onTap != null;
    final ground = selected ? scheme.primaryContainer : scheme.surface;
    final muted = LiftColors.of(context).muted;
    final tagged = likely && !selected;
    final align = wide ? TextAlign.start : TextAlign.center;
    final Widget picture = icon != null
        ? SizedBox(
            height: height,
            child: Center(
              child: AppIcon(icon!, size: IconSizes.md, color: scheme.primary),
            ),
          )
        : Drawing(drawing!, height: height, ground: ground, muted: !enabled);
    final name = Text(
      title,
      textAlign: align,
      style: text.item.copyWith(
        color: !enabled
            ? muted
            : selected || icon != null
            ? scheme.primary
            : null,
      ),
    );
    final words = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: wide
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.center,
      spacing: 2,
      children: [
        if (tagged && wide)
          Wrap(
            spacing: Space.sm,
            runSpacing: Space.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [name, const _Likely(Radii.pill)],
          )
        else
          name,
        if (example case final e?)
          Text(e, textAlign: align, style: text.caption),
      ],
    );
    return Semantics(
      container: true,
      button: true,
      selected: icon == null ? selected : null,
      enabled: enabled,
      label: [title, ?example, if (tagged) 'Likely'].join(', '),
      onTap: onTap,
      excludeSemantics: true,
      child: AnimatedContainer(
        duration: Motion.of(context, Motion.fast),
        curve: Motion.curve,
        clipBehavior: Clip.antiAlias,
        decoration: ShapeDecoration(
          color: ground,
          shape: RoundedRectangleBorder(
            borderRadius: Radii.mdAll,
            side: BorderSide(
              color: selected ? scheme.primary : scheme.outline,
              width: selected ? 1.5 : 1,
            ),
          ),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            child: Stack(
              fit: StackFit.passthrough,
              children: [
                Padding(
                  padding: wide
                      ? EdgeInsets.symmetric(
                          horizontal: large ? Space.md : Space.lg,
                          vertical: Space.md,
                        )
                      : EdgeInsets.fromLTRB(
                          Space.sm,
                          // Clear of the tag, which hangs from the top.
                          columns == 2 ? Space.xl + Space.xs : Space.xl,
                          Space.sm,
                          columns == 2 ? Space.lg : Space.md,
                        ),
                  child: wide
                      ? Row(
                          spacing: large ? Space.md : Space.lg,
                          children: [
                            SizedBox(
                              width: large ? 56 : 80,
                              child: Center(child: picture),
                            ),
                            Expanded(child: words),
                          ],
                        )
                      : Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          spacing: Space.sm,
                          children: [picture, words],
                        ),
                ),
                if (tagged && !wide)
                  const Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    child: Center(
                      heightFactor: 1,
                      child: _Likely(
                        BorderRadius.vertical(
                          bottom: Radius.circular(Radii.sm),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Hangs from the edge of a tile, clear of its picture, or follows the title.
class _Likely extends StatelessWidget {
  const _Likely(this.shape);
  final BorderRadius shape;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: Space.sm, vertical: 2),
      decoration: BoxDecoration(
        color: scheme.primaryContainer,
        borderRadius: shape,
      ),
      child: Text(
        'Likely',
        style: CardText.of(context).tag.copyWith(color: scheme.primary),
      ),
    );
  }
}

/// Tells the tiles how many of them share a row.
class _Columns extends InheritedWidget {
  const _Columns({required this.count, required super.child});
  final int count;

  static int of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_Columns>()?.count ?? 1;

  @override
  bool updateShouldNotify(_Columns old) => old.count != count;
}

/// [PictureTile]s in rows of [perRow], as tall as the tallest of their row.
/// Fewer share a row when the text is large, and each has its picture beside
/// the text once it has a row for itself.
class PictureTiles extends StatelessWidget {
  const PictureTiles({super.key, required this.perRow, required this.children});
  final int perRow;
  final List<Widget> children;

  /// A tile with a label below its picture takes at least this much.
  static const _minWidth = 96.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final min = _minWidth * textScaleOf(context);
      final fits = ((box.maxWidth + Space.sm) / (min + Space.sm)).floor();
      final count = math.max(1, math.min(perRow, fits));
      return _Columns(
        count: count,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: Space.sm,
          children: [
            for (var i = 0; i < children.length; i += count)
              if (count == 1)
                children[i]
              else
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: Space.sm,
                    children: [
                      for (var k = i; k < i + count; k++)
                        Expanded(
                          child: k < children.length
                              ? children[k]
                              : const SizedBox.shrink(),
                        ),
                    ],
                  ),
                ),
          ],
        ),
      );
    },
  );
}
