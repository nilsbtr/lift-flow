import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/common.dart';
import '../../widgets/text_metrics.dart';

/// A setting that opens a dialog, sheet or page: its current [value], if any,
/// and a chevron on the right. Switches, segments, steppers and direct actions
/// don't use it.
class SettingTile extends StatelessWidget {
  const SettingTile({
    super.key,
    required this.title,
    this.subtitle,
    this.value,
    this.valueMuted = false,
    this.enabled = true,
    required this.onTap,
  });

  final String title;
  final String? subtitle;
  final String? value;

  /// Shows [value] as a placeholder, like “Not set”.
  final bool valueMuted;
  final bool enabled;
  final VoidCallback onTap;

  /// The widest share of the row the value may take, so a long one wraps
  /// instead of squeezing out the title. Large text puts it below the title.
  static const maxValueShare = 0.4;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final muted = valueMuted || !enabled;
    final style = t.bodyLarge?.copyWith(
      color: muted ? LiftColors.of(context).muted : null,
      fontWeight: muted ? null : FontWeight.w600,
    );
    final below = textScaleOf(context) > 1.3;
    return LayoutBuilder(
      builder: (context, box) => ListTile(
        title: Text(title),
        subtitle: switch ((subtitle, value)) {
          (final s, final v?) when below => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [if (s != null) Text(s), Text(v, style: style)],
          ),
          (final s?, _) => Text(s),
          _ => null,
        },
        enabled: enabled,
        onTap: onTap,
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: Space.xs,
          children: [
            if (value case final v? when !below)
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: box.maxWidth * maxValueShare,
                ),
                child: Text(
                  v,
                  textAlign: TextAlign.end,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: style,
                ),
              ),
            const RowChevron(),
          ],
        ),
      ),
    );
  }
}
