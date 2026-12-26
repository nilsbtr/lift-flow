import 'package:material_ui/material_ui.dart';

import '../../widgets/common.dart';

/// Settings that belong together, as rows below their heading.
class SettingsSection extends StatelessWidget {
  const SettingsSection(this.title, {super.key, required this.children});
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [SectionLabel(title), ...children],
  );
}
