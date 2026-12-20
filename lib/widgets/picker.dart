import 'package:material_ui/material_ui.dart';

import '../theme/app_icons.dart';
import '../theme/app_theme.dart';
import '../theme/tokens.dart';
import 'common.dart';

/// Title of a picker sheet, with an optional line below it.
class PickerHeader extends StatelessWidget {
  const PickerHeader(this.title, {super.key, this.message});
  final String title;
  final String? message;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: Space.xs,
        children: [
          Semantics(
            header: true,
            child: Text(
              title,
              style: t.titleLarge,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (message case final m?)
            Text(
              m,
              style: t.bodyMedium?.copyWith(
                color: LiftColors.of(context).muted,
              ),
            ),
        ],
      ),
    );
  }
}

/// One choice of a picker. The current choice is primary with a filled check;
/// in a multiple choice the others show an empty box.
class PickerTile extends StatelessWidget {
  const PickerTile({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.selected = false,
    this.multiple = false,
    required this.onTap,
  });
  final String title;
  final String? subtitle;
  final Widget? leading;
  final bool selected;

  /// Ticks instead of picking.
  final bool multiple;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final mark = selected
        ? AppIcon(
            AppIcons.checkSolid,
            key: const ValueKey(true),
            color: scheme.primary,
          )
        : multiple
        ? AppIcon(
            AppIcons.box,
            key: const ValueKey(false),
            color: LiftColors.of(context).muted,
          )
        : null;
    return Semantics(
      checked: multiple ? selected : null,
      child: ListTile(
        leading: leading,
        title: Text(title),
        subtitle: subtitle == null
            ? null
            : Text(subtitle!, maxLines: 2, overflow: TextOverflow.ellipsis),
        selected: selected,
        selectedColor: scheme.primary,
        trailing: multiple
            ? AnimatedSwitcher(
                duration: Motion.of(context, Motion.fast),
                child: mark,
              )
            : mark,
        onTap: onTap,
      ),
    );
  }
}

/// A row that does something instead of choosing, e.g. "New folder".
class PickerAction extends StatelessWidget {
  const PickerAction({
    super.key,
    required this.label,
    required this.onTap,
    this.icon = AppIcons.plus,
  });
  final String label;
  final VoidCallback onTap;
  final AppIconData icon;

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    return ListTile(
      leading: AppIcon(icon, color: primary),
      title: Text(label, style: TextStyle(color: primary)),
      onTap: onTap,
    );
  }
}

/// Says why a list is short or empty, with a way out if there is one.
class PickerNote extends StatelessWidget {
  const PickerNote(this.text, {super.key, this.action});
  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(
        Space.lg,
        Space.sm,
        Space.sm,
        Space.sm,
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              text,
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: LiftColors.of(context).muted),
            ),
          ),
          ?action,
        ],
      ),
    ),
  );
}

/// The button that confirms a multiple choice.
class PickerFooter extends StatelessWidget {
  const PickerFooter({super.key, required this.label, required this.onPressed});
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(Space.lg, Space.sm, Space.lg, Space.lg),
    child: SizedBox(
      width: double.infinity,
      child: FilledButton(onPressed: onPressed, child: Text(label)),
    ),
  );
}

/// A short picker: as tall as its rows, and scrolling where they don't fit.
class PickerSheet extends StatelessWidget {
  const PickerSheet({
    super.key,
    required this.title,
    this.message,
    required this.children,
    this.footer,
  });
  final String title;
  final String? message;
  final List<Widget> children;
  final Widget? footer;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: [
      Flexible(
        child: SingleChildScrollView(
          padding: EdgeInsets.only(bottom: footer == null ? Space.lg : 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [PickerHeader(title, message: message), ...children],
          ),
        ),
      ),
      ?footer,
    ],
  );
}

/// A picker with a search field. Its height doesn't follow the results, so it
/// stays put while typing. Where the keyboard leaves little room, the title
/// and the footer step aside for the list.
class SearchPickerSheet extends StatelessWidget {
  const SearchPickerSheet({
    super.key,
    required this.title,
    required this.search,
    required this.slivers,
    this.controller,
    this.footer,
  });
  final String title;
  final Widget search;
  final List<Widget> slivers;
  final ScrollController? controller;
  final Widget? footer;

  /// Below this height the list keeps the room the title would take.
  static const tightHeight = 300.0;

  @override
  Widget build(BuildContext context) {
    final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.85,
      child: LayoutBuilder(
        builder: (context, c) {
          final tight = c.maxHeight < tightHeight;
          // Keyed, so the focused field keeps its place when the rest goes.
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!tight) PickerHeader(title, key: const ValueKey('title')),
              KeyedSubtree(key: const ValueKey('search'), child: search),
              Expanded(
                key: const ValueKey('list'),
                child: CustomScrollView(
                  controller: controller,
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  slivers: [
                    ...slivers,
                    const SliverToBoxAdapter(child: SizedBox(height: Space.sm)),
                  ],
                ),
              ),
              if (footer case final f? when !(tight && keyboard)) f,
            ],
          );
        },
      ),
    );
  }
}

/// Picks one of [values]: a tap chooses it and closes the sheet. [selected]
/// marks the current choice; [empty] says why there is nothing to pick.
Future<T?> pickOption<T>(
  BuildContext context, {
  required String title,
  String? message,
  required List<T> values,
  required String Function(T) label,
  String? Function(T)? subtitle,
  bool Function(T)? selected,
  String empty = 'Nothing to choose from yet.',
}) => showAppSheet<T>(
  context,
  (ctx) => PickerSheet(
    title: title,
    message: message,
    children: [
      if (values.isEmpty) PickerNote(empty),
      for (final v in values)
        PickerTile(
          title: label(v),
          subtitle: subtitle?.call(v),
          selected: selected?.call(v) ?? false,
          onTap: () => Navigator.pop(ctx, v),
        ),
    ],
  ),
);
