import 'package:material_ui/material_ui.dart';

import '../../theme/app_icons.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';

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

  /// The widest share of the row the value may take, so a long value or a
  /// large text size wraps it instead of squeezing out the title.
  static const maxValueShare = 0.4;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final muted = valueMuted || !enabled;
    return ListTile(
      title: Text(title),
      subtitle: subtitle == null ? null : Text(subtitle!),
      enabled: enabled,
      onTap: onTap,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (value case final v?) ...[
            Flexible(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: MediaQuery.sizeOf(context).width * maxValueShare,
                ),
                child: Text(
                  v,
                  textAlign: TextAlign.end,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: t.bodyLarge?.copyWith(
                    color: muted ? LiftColors.of(context).muted : null,
                    fontWeight: muted ? null : FontWeight.w600,
                  ),
                ),
              ),
            ),
            const SizedBox(width: Space.xs),
          ],
          const AppIcon(AppIcons.chevronRight, size: IconSizes.sm),
        ],
      ),
    );
  }
}
