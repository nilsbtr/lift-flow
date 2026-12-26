import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import '../theme/tokens.dart';

/// Uppercase heading of a section of a page.
class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key, this.trailing});
  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(Space.lg, Space.xl, Space.sm, Space.sm),
    child: Row(
      children: [
        Expanded(child: _Uppercase(text)),
        ?trailing,
      ],
    ),
  );
}

/// A group of fields of a form under an uppercase heading.
class FormSection extends StatelessWidget {
  const FormSection(this.label, {super.key, required this.children});
  final String label;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SizedBox(height: Space.lg),
      _Uppercase(label),
      const SizedBox(height: Space.sm),
      ...children,
    ],
  );
}

class _Uppercase extends StatelessWidget {
  const _Uppercase(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    header: true,
    label: text,
    excludeSemantics: true,
    child: Text(
      text.toUpperCase(),
      style: Theme.of(context).textTheme.labelMedium
          ?.copyWith(color: LiftColors.of(context).muted, letterSpacing: 0.8),
    ),
  );
}

/// Explains the field or control above it. A [notice] asks for attention.
class HintText extends StatelessWidget {
  const HintText(this.text, {super.key, this.notice = false});
  final String text;
  final bool notice;

  @override
  Widget build(BuildContext context) {
    final lift = LiftColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: Space.xs),
      child: Text(
        text,
        style: Theme.of(context).textTheme.bodySmall
            ?.copyWith(color: notice ? lift.rest : lift.muted),
      ),
    );
  }
}
