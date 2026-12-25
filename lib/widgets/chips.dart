import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';

/// Chips that wrap with the same visible gap in both directions. Chips pad
/// themselves to [kMinTap], which at the normal text size is gap enough
/// between the runs.
class ChipWrap extends StatelessWidget {
  const ChipWrap({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final line = Theme.of(context).textTheme.labelLarge!;
    final height =
        MediaQuery.textScalerOf(context).scale(line.fontSize!) * line.height! +
        2 * Space.sm;
    final gap = math.max(0.0, kMinTap - height);
    return Wrap(
      spacing: Space.sm,
      runSpacing: math.max(0, Space.sm - gap),
      children: children,
    );
  }
}

/// Single-select chips.
class ChipChoice<T> extends StatelessWidget {
  const ChipChoice({
    super.key,
    required this.values,
    required this.selected,
    required this.label,
    required this.onSelected,
  });

  final List<T> values;
  final T selected;
  final String Function(T) label;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) => ChipWrap(
    children: [
      for (final v in values)
        ChoiceChip(
          label: Text(label(v)),
          selected: v == selected,
          onSelected: (_) {
            if (v != selected) onSelected(v);
          },
        ),
    ],
  );
}
