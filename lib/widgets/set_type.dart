import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../data/enums.dart';
import '../theme/app_icons.dart';
import '../theme/app_theme.dart';
import '../theme/tokens.dart';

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
///
/// Its target reaches [slop] past its column on each side, so it is [kMinTap]
/// wide at the normal text size. A row leaves that much of its padding before
/// it and puts no gap after it: the slop is the column gap.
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

  /// How far the target reaches past the column on each side.
  static const double slop = Space.sm;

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
      container: true,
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
        child: SizedBox(
          width: w + 2 * slop,
          height: kMinTap,
          child: Center(
            child: SizedBox(
              width: w,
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
      ),
    );
  }
}

/// The menu of one set, in a workout and in a template: the set as its
/// [title], the [choices] of type (see `setTypeChoices`), then [actions] such
/// as the note and delete. Picking a type pops the sheet with it.
class SetMenuSheet extends StatelessWidget {
  const SetMenuSheet({
    super.key,
    required this.title,
    required this.type,
    required this.choices,
    required this.tracking,
    this.planned = false,
    this.actions = const [],
  });

  final String title;
  final SetType type;
  final List<SetType> choices;

  /// What the sets of the exercise record, which the hints talk about.
  final TrackingType tracking;

  /// Whether the set is still to be done, as in a template.
  final bool planned;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: ListTileTheme.merge(
      contentPadding: const EdgeInsets.symmetric(horizontal: Space.lg),
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: Space.sm),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                Space.lg,
                0,
                Space.lg,
                Space.sm,
              ),
              child: Semantics(
                header: true,
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
            ),
            for (final v in choices)
              SetTypeTile(
                v,
                selected: v == type,
                planned: planned,
                tracking: tracking,
                onTap: () => Navigator.pop(context, v),
              ),
            if (actions.isNotEmpty) ...[const Divider(), ...actions],
          ],
        ),
      ),
    ),
  );
}

/// The leading box of the lines of a [SetMenuSheet]. Pills and icons get the
/// same width, so every title starts at the same place at any text size.
class _Lead extends StatelessWidget {
  const _Lead(this.child);
  final Widget child;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: math.max(
      MediaQuery.textScalerOf(context).scale(SetPill.width),
      IconSizes.md,
    ),
    child: Center(child: child),
  );
}

/// A set type to pick in a [SetMenuSheet].
class SetTypeTile extends StatelessWidget {
  const SetTypeTile(
    this.type, {
    super.key,
    required this.selected,
    required this.onTap,
    this.planned = false,
    this.tracking = TrackingType.weights,
  });

  final SetType type;
  final bool selected;
  final VoidCallback onTap;

  /// Whether the set is still to be done, as in a template.
  final bool planned;

  /// What the sets of the exercise record, which the hints talk about.
  final TrackingType tracking;

  String get _hint => switch (type) {
    SetType.normal => 'A regular working set',
    SetType.warmup => 'Left out of totals and records',
    SetType.drop => 'Lighter, right after the set above',
    SetType.failure => switch (tracking) {
      TrackingType.duration =>
        planned
            ? 'Hold for as long as possible'
            : 'Held for as long as possible',
      TrackingType.distance =>
        planned ? 'Go as far as possible' : 'Went as far as possible',
      _ =>
        planned
            ? 'Until no more reps are possible'
            : 'No more reps were possible',
    },
    // Only kept from before, so it can be changed back.
    SetType.amrap when !tracking.hasReps => 'Only for sets with reps',
    SetType.amrap => 'As many reps as possible',
  };

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Semantics(
      selected: selected,
      inMutuallyExclusiveGroup: true,
      child: ListTile(
        selected: selected,
        // Only a picture of the label: "1" would be read before the type.
        leading: ExcludeSemantics(
          child: _Lead(
            SetPill(type.letter.isEmpty ? '1' : type.letter, type: type),
          ),
        ),
        title: Text(type.label),
        subtitle: Text(_hint),
        trailing: selected
            ? AppIcon(
                AppIcons.checkSolid,
                color: Theme.of(context).colorScheme.primary,
              )
            : null,
        onTap: onTap,
      ),
    ),
  );
}

/// Any other line of a [SetMenuSheet], lined up with its types. A [danger]
/// line is red.
class SetMenuAction extends StatelessWidget {
  const SetMenuAction({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.onTap,
    this.danger = false,
  });

  final AppIconData icon;
  final String title;
  final Widget? subtitle;

  /// Null for a line that only shows something.
  final VoidCallback? onTap;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final color = danger ? Theme.of(context).colorScheme.error : null;
    return ListTile(
      leading: _Lead(AppIcon(icon, color: color)),
      title: Text(title, style: TextStyle(color: color)),
      subtitle: subtitle,
      onTap: onTap,
    );
  }
}

/// Typed sets show their letter, normal sets their number. Every set but a
/// warm-up counts, so a failure set after two normal ones is "F" and the set
/// after it is "4".
List<String> setLabels(Iterable<SetType> types) {
  var n = 0;
  final labels = <String>[];
  for (final t in types) {
    if (!t.isWarmup) n++;
    labels.add(t.letter.isEmpty ? '$n' : t.letter);
  }
  return labels;
}

/// Accent of a typed set: yellow for warm-ups, blue for the working types.
/// Null for normal sets.
Color? setTypeColor(BuildContext context, SetType type) => switch (type) {
  SetType.normal => null,
  SetType.warmup => LiftColors.of(context).rest,
  _ => Theme.of(context).colorScheme.primary,
};

/// Spoken name of a set, e.g. "Set 2" or "Warm-up".
String setSemantics(SetType type, String label) =>
    type == SetType.normal ? 'Set $label' : type.label;
