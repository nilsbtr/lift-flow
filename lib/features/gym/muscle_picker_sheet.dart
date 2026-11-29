import 'package:material_ui/material_ui.dart';

import '../../data/enums.dart';
import '../../domain/muscles.dart';
import '../../theme/app_icons.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/common.dart';

/// Picks the main muscle: a tap chooses it and closes the sheet. Legacy groups
/// are offered only when they are in [current].
Future<MuscleGroup?> pickMainMuscle(
  BuildContext context, {
  MuscleGroup? selected,
  Iterable<MuscleGroup> current = const [],
}) => showAppSheet<MuscleGroup>(
  context,
  (ctx) => _MuscleSheet(
    title: 'Main muscle',
    message: 'The muscle that does most of the work.',
    groups: MuscleGroup.selectableWith(current),
    selected: {?selected},
    onTap: (g) => Navigator.pop(ctx, g),
  ),
);

/// Ticks the muscles that help besides [main]. [onChanged] gets every change.
Future<void> pickOtherMuscles(
  BuildContext context, {
  required MuscleGroup? main,
  required Set<MuscleGroup> selected,
  required ValueChanged<Set<MuscleGroup>> onChanged,
}) {
  var now = selected;
  return showAppSheet<void>(
    context,
    (_) => StatefulBuilder(
      builder: (_, setLocal) => _MuscleSheet(
        title: 'Also works',
        message: 'Muscles that help. Each counts as half a set in your stats.',
        groups: [
          for (final g in MuscleGroup.selectableWith(selected))
            if (g != main &&
                g != MuscleGroup.fullBody &&
                g != MuscleGroup.other)
              g,
        ],
        selected: now,
        multiple: true,
        onTap: (g) {
          setLocal(() {
            now = now.contains(g) ? now.difference({g}) : {...now, g};
          });
          onChanged(now);
        },
      ),
    ),
  );
}

class _MuscleSheet extends StatelessWidget {
  const _MuscleSheet({
    required this.title,
    required this.message,
    required this.groups,
    required this.selected,
    required this.onTap,
    this.multiple = false,
  });
  final String title;
  final String message;
  final List<MuscleGroup> groups;
  final Set<MuscleGroup> selected;
  final ValueChanged<MuscleGroup> onTap;
  final bool multiple;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final lift = LiftColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: Space.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Space.lg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: t.headlineSmall),
                      const SizedBox(height: Space.xs),
                      Text(
                        message,
                        style: t.bodyMedium?.copyWith(color: lift.muted),
                      ),
                    ],
                  ),
                ),
                for (final (region, all) in muscleRegions)
                  if (all.any(groups.contains)) ...[
                    SectionLabel(region),
                    for (final g in all)
                      if (groups.contains(g))
                        ListTile(
                          key: ValueKey(g),
                          title: Text(g.label),
                          subtitle: Text(muscleHint(g)),
                          selected: selected.contains(g),
                          selectedColor: scheme.primary,
                          trailing: selected.contains(g)
                              ? AppIcon(
                                  AppIcons.checkSolid,
                                  color: scheme.primary,
                                )
                              : multiple
                              ? AppIcon(AppIcons.box, color: lift.muted)
                              : null,
                          onTap: () => onTap(g),
                        ),
                  ],
              ],
            ),
          ),
        ),
        if (multiple)
          Padding(
            padding: const EdgeInsets.all(Space.lg),
            child: FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Done'),
            ),
          ),
      ],
    );
  }
}
