import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/database.dart';
import '../../domain/equipment.dart';
import '../../domain/units.dart';
import '../../providers.dart';
import '../../theme/app_icons.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/bar_weight_dialog.dart';

/// Chips already pad themselves to the minimum tap height, so the runs need no
/// gap of their own.
class FormChips extends StatelessWidget {
  const FormChips(this.children, {super.key});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) =>
      Wrap(spacing: Space.sm, children: children);
}

/// Opens a picker and shows what was picked.
class FormPickerTile extends StatelessWidget {
  const FormPickerTile({
    super.key,
    required this.title,
    required this.value,
    required this.placeholder,
    required this.onTap,
    this.error = false,
  });
  final String title;
  final String? value;
  final String placeholder;
  final bool error;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = error
        ? scheme.error
        : value == null
        ? LiftColors.of(context).muted
        : scheme.primary;
    return ListTile(
      title: Text(title),
      subtitle: Text(value ?? placeholder, style: TextStyle(color: color)),
      trailing: const AppIcon(AppIcons.chevronRight),
      onTap: onTap,
    );
  }
}

class FormLinkButton extends StatelessWidget {
  const FormLinkButton({super.key, required this.label, required this.onPressed});
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: TextButton.icon(
      onPressed: onPressed,
      icon: const AppIcon(AppIcons.edit, size: IconSizes.sm),
      label: Text(label),
    ),
  );
}

/// The weight of the bar in the settings, with a way to change it.
class BarWeightButton extends ConsumerWidget {
  const BarWeightButton(this.equipment, {super.key});
  final Equipment equipment;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsProvider);
    final kg = settingsBarKg(equipment, s);
    if (kg == null) return const SizedBox.shrink();
    return FormLinkButton(
      label: 'Bar: ${fmtWeight(kg, s.weightUnit)} ${s.weightUnit.label}',
      onPressed: () => editBarWeight(context, ref, equipment),
    );
  }
}

class FormOption<T extends Object> extends StatelessWidget {
  const FormOption({
    super.key,
    required this.value,
    required this.title,
    required this.subtitle,
  });
  final T value;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) => RadioListTile<T>(
    contentPadding: EdgeInsets.zero,
    value: value,
    title: Text(title),
    subtitle: Text(subtitle),
  );
}

class FormLabel extends StatelessWidget {
  const FormLabel(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: Space.sm),
    child: Text(
      text.toUpperCase(),
      style: Theme.of(context).textTheme.labelMedium
          ?.copyWith(color: LiftColors.of(context).muted, letterSpacing: 0.8),
    ),
  );
}
