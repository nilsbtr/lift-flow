import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../data/enums.dart';
import '../theme/app_icons.dart';
import '../theme/app_theme.dart';
import '../theme/tokens.dart';
import 'common.dart';

/// The label of a set where it is only shown, see [setLabels]. Where it can be
/// tapped, it is a [SetTypeButton].
class SetPill extends StatelessWidget {
  const SetPill(this.label, {super.key, required this.type});

  /// Its width at the normal text size. Labels are at most two digits.
  static const double width = 26;

  final String label;
  final SetType type;

  @override
  Widget build(BuildContext context) {
    final lift = LiftColors.of(context);
    final color = setTypeColor(context, type);
    return Container(
      width: MediaQuery.textScalerOf(context).scale(width),
      padding: const EdgeInsets.symmetric(vertical: 2),
      decoration: BoxDecoration(
        color: color?.withValues(alpha: 0.14) ?? lift.raised,
        borderRadius: Radii.pill,
      ),
      child: Text(
        label,
        textAlign: TextAlign.center,
        maxLines: 1,
        style: CardText.of(context).tag.copyWith(color: color ?? lift.muted),
      ),
    );
  }
}

/// The label of a set that opens its menu. It has no ground, and its ink is a
/// circle around the label.
class SetTypeButton extends StatelessWidget {
  const SetTypeButton(
    this.label, {
    super.key,
    required this.type,
    required this.onTap,
    this.done = false,
    this.focusNode,
  });

  /// The width of its column at the normal text size. The ink goes beyond it.
  static const double width = 32;

  static double widthFor(double textScale) => width * textScale.clamp(1.0, 1.5);

  final String label;
  final SetType type;
  final VoidCallback onTap;

  /// Whether the set is completed.
  final bool done;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) {
    final lift = LiftColors.of(context);
    final scale = MediaQuery.textScalerOf(context).scale(100) / 100;
    final w = widthFor(scale);
    return Semantics(
      button: true,
      label: setSemantics(type, label),
      hint: 'Set options',
      excludeSemantics: true,
      onTap: onTap,
      child: InkResponse(
        focusNode: focusNode,
        onTap: onTap,
        onLongPress: onTap,
        radius: math.max(kCompactTap, w) / 2,
        // The tint of an icon button, so the label stays readable.
        overlayColor: WidgetStateProperty.resolveWith(
          (s) => s.isEmpty
              ? null
              : lift.muted.withValues(
                  alpha: s.contains(WidgetState.pressed) ? 0.1 : 0.08,
                ),
        ),
        child: SizedBox(
          width: w,
          height: kMinTap,
          child: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                textAlign: TextAlign.center,
                style: CardText.of(context).value.copyWith(
                  color:
                      setTypeColor(context, type) ??
                      (done ? lift.done : lift.muted),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A set type to pick in a set's menu.
class SetTypeTile extends StatelessWidget {
  const SetTypeTile(
    this.type, {
    super.key,
    required this.selected,
    required this.onTap,
    this.planned = false,
  });

  final SetType type;
  final bool selected;
  final VoidCallback onTap;

  /// Whether the set is still to be done, as in a template.
  final bool planned;

  String get _hint => switch (type) {
    SetType.normal => 'A regular working set',
    SetType.warmup => 'Left out of totals and records',
    SetType.drop => 'Lighter, right after the set above',
    SetType.failure when planned => 'Until no more reps are possible',
    SetType.failure => 'No more reps were possible',
    SetType.amrap => 'As many reps as possible',
  };

  @override
  Widget build(BuildContext context) => ListTile(
    selected: selected,
    leading: SetPill(type.letter.isEmpty ? '1' : type.letter, type: type),
    // Lines up with the icon tiles below.
    horizontalTitleGap: Space.lg + IconSizes.md - SetPill.width,
    title: Text(type.label),
    subtitle: Text(_hint),
    trailing: selected
        ? AppIcon(AppIcons.check, color: Theme.of(context).colorScheme.primary)
        : null,
    onTap: onTap,
  );
}
