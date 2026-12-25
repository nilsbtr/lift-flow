import 'package:material_ui/material_ui.dart';

import '../../theme/tokens.dart';
import '../../widgets/common.dart';

/// Settings that belong together, on one card below their heading.
class SettingsSection extends StatelessWidget {
  const SettingsSection(this.title, {super.key, required this.children});
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SectionLabel(title),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.lg),
        child: FlatCard(
          padding: EdgeInsets.zero,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, child) in children.indexed) ...[
                if (i > 0) const Divider(indent: Space.lg, endIndent: Space.lg),
                child,
              ],
            ],
          ),
        ),
      ),
    ],
  );
}
