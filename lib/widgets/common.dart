import 'package:material_ui/material_ui.dart';

import '../data/enums.dart';
import '../theme/app_icons.dart';
import '../theme/app_theme.dart';
import '../theme/tokens.dart';

Future<T?> showAppSheet<T>(BuildContext context, WidgetBuilder builder) =>
    showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      useRootNavigator: true,
      builder: (ctx) {
        // Keep content clear of both the keyboard and the gesture bar.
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

Future<bool> confirm(
  BuildContext context, {
  required String title,
  String? message,
  required String action,
  bool destructive = false,
}) async {
  final scheme = Theme.of(context).colorScheme;
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: message == null ? null : Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(ctx, true),
          style: destructive
              ? TextButton.styleFrom(foregroundColor: scheme.error)
              : null,
          child: Text(action),
        ),
      ],
    ),
  );
  return result ?? false;
}

/// The time of day of [t] as the phone shows it: "17:30" or "5:30 PM".
String fmtTime(BuildContext context, DateTime t) =>
    TimeOfDay.fromDateTime(t).format(context);

void toast(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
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

class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key, this.trailing});
  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        Space.lg,
        Space.xl,
        Space.sm,
        Space.sm,
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              text.toUpperCase(),
              style: t.labelMedium?.copyWith(
                color: LiftColors.of(context).muted,
                letterSpacing: 0.8,
              ),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// The field a tab's search icon opens above its list, also the search of a
/// picker.
class SearchField extends StatelessWidget {
  const SearchField({
    super.key,
    required this.controller,
    required this.hintText,
    required this.onChanged,
    this.autofocus = true,
    this.focusNode,
    this.textCapitalization = TextCapitalization.none,
  });
  final TextEditingController controller;
  final String hintText;
  final ValueChanged<String> onChanged;
  final bool autofocus;
  final FocusNode? focusNode;
  final TextCapitalization textCapitalization;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.sm),
    child: TextField(
      controller: controller,
      focusNode: focusNode,
      autofocus: autofocus,
      textCapitalization: textCapitalization,
      textInputAction: TextInputAction.search,
      onChanged: onChanged,
      decoration: InputDecoration(
        hintText: hintText,
        prefixIcon: const AppIcon(AppIcons.search),
      ),
    ),
  );
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.action,
  });

  final AppIconData icon;
  final String title;
  final String? message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final muted = LiftColors.of(context).muted;
    // Scrolls where it doesn't fit, as on a phone in landscape.
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(Space.xxl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 88,
              height: 88,
              decoration: BoxDecoration(
                color: scheme.primaryContainer,
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: AppIcon(icon, size: 40, color: scheme.primary),
            ),
            const SizedBox(height: Space.lg),
            Text(title, style: t.titleLarge, textAlign: TextAlign.center),
            if (message != null) ...[
              const SizedBox(height: Space.sm),
              Text(
                message!,
                style: t.bodyMedium?.copyWith(color: muted),
                textAlign: TextAlign.center,
              ),
            ],
            if (action != null) ...[const SizedBox(height: Space.xl), action!],
          ],
        ),
      ),
    );
  }
}

/// Small flat badge, e.g. for PRs.
class Tag extends StatelessWidget {
  const Tag(this.label, {super.key, required this.color, this.icon});
  final String label;
  final Color color;
  final AppIconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: Space.sm, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: Radii.pill,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            AppIcon(icon!, size: IconSizes.xs, color: color),
            const SizedBox(width: Space.xs),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: CardText.of(context).tag.copyWith(color: color),
            ),
          ),
        ],
      ),
    );
  }
}

/// Title of a card with the lines below it.
class CardHeading extends StatelessWidget {
  const CardHeading(
    this.title, {
    super.key,
    this.support,
    this.supportLines,
    this.caption,
  });
  final String title;
  final String? support;

  /// Cuts [support] off after this many lines.
  final int? supportLines;
  final String? caption;

  @override
  Widget build(BuildContext context) {
    final text = CardText.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 2,
      children: [
        Text(title, style: text.title),
        if (support case final s?)
          Text(
            s,
            style: text.support,
            maxLines: supportLines,
            overflow: supportLines == null ? null : TextOverflow.ellipsis,
          ),
        if (caption case final c?) Text(c, style: text.caption),
      ],
    );
  }
}

/// A number with what it means below.
class StatText extends StatelessWidget {
  const StatText(this.value, {super.key, this.label, this.centered = false});
  final String value;
  final String? label;
  final bool centered;

  @override
  Widget build(BuildContext context) {
    final text = CardText.of(context);
    final align = centered ? TextAlign.center : null;
    return Column(
      crossAxisAlignment: centered
          ? CrossAxisAlignment.center
          : CrossAxisAlignment.start,
      children: [
        Text(value, style: text.stat, textAlign: align),
        if (label case final l?)
          Text(l, style: text.caption, textAlign: align),
      ],
    );
  }
}

/// [StatText] on a tile of its own, for a wrapping row of stats.
class StatTile extends StatelessWidget {
  const StatTile(
    this.value, {
    super.key,
    required this.label,
    this.minWidth = 100,
  });
  final String value;
  final String label;
  final double minWidth;

  @override
  Widget build(BuildContext context) => Container(
    constraints: BoxConstraints(minWidth: minWidth),
    padding: const EdgeInsets.all(Space.md),
    decoration: BoxDecoration(
      color: LiftColors.of(context).raised,
      borderRadius: Radii.mdAll,
    ),
    child: StatText(value, label: label),
  );
}

/// Joins two exercise cards of a superset. Goes between them, without a gap.
class SupersetLink extends StatelessWidget {
  const SupersetLink({super.key});

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: Container(
      margin: const EdgeInsets.only(left: Space.xl),
      width: 2,
      height: Space.md,
      color: Theme.of(context).colorScheme.primary,
    ),
  );
}

/// Flat surface card with outline and optional tap.
class FlatCard extends StatelessWidget {
  const FlatCard({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.padding = defaultPadding,
    this.color,
  });

  /// Less at the top and bottom, where the line height adds space of its own,
  /// so text looks evenly inset.
  static const defaultPadding = EdgeInsets.symmetric(
    horizontal: Space.lg,
    vertical: Space.md,
  );

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final EdgeInsetsGeometry padding;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: color ?? scheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: Radii.mdAll,
        side: BorderSide(color: scheme.outline),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}
