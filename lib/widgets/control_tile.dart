import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import '../theme/tokens.dart';
import 'text_metrics.dart';

/// A row with a [control] at its end, such as segments or a stepper. The
/// control drops below the title when both don't fit on one line.
class ControlTile extends StatelessWidget {
  const ControlTile({
    super.key,
    required this.title,
    this.subtitle,
    required this.control,
    this.inset = true,
    this.controlInset = 0,
  });
  final String title;
  final String? subtitle;
  final Widget control;

  /// Brings its own side padding, like a [ListTile].
  final bool inset;

  /// Empty space at the sides of the [control], which reaches into the padding
  /// so that what can be seen is in line with the rest.
  final double controlInset;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 56),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: inset ? Space.lg - controlInset : 0,
          // The control may have dropped below the title.
          vertical: textScaleOf(context) > 1.2 ? Space.sm : Space.xs,
        ),
        child: SizedBox(
          width: double.infinity,
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: Space.md,
            runSpacing: Space.xs,
            children: [
              Padding(
                padding: EdgeInsets.only(left: controlInset),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: t.titleMedium),
                    if (subtitle case final s?)
                      Text(
                        s,
                        style: t.bodyMedium?.copyWith(
                          color: LiftColors.of(context).muted,
                        ),
                      ),
                  ],
                ),
              ),
              control,
            ],
          ),
        ),
      ),
    );
  }
}

/// A [ControlTile] with segments: one tap picks one of a few short [values].
class SegmentTile<T> extends StatelessWidget {
  const SegmentTile({
    super.key,
    required this.title,
    required this.values,
    required this.selected,
    required this.label,
    required this.onChanged,
  });

  final String title;
  final List<T> values;
  final T selected;
  final String Function(T) label;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) => ControlTile(
    title: title,
    control: SegmentedButton<T>(
      showSelectedIcon: false,
      segments: [
        for (final v in values)
          ButtonSegment(value: v, label: SegmentLabel(label(v))),
      ],
      selected: {selected},
      onSelectionChanged: (s) => onChanged(s.first),
    ),
  );
}

/// The label of a segment. It shrinks, as a segment has no second line.
class SegmentLabel extends StatelessWidget {
  const SegmentLabel(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) =>
      FittedBox(
        fit: BoxFit.scaleDown,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: Space.xs),
          child: Text(text, softWrap: false),
        ),
      );
}
