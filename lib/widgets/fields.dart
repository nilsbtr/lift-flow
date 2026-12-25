import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';

/// A [field] with its name above it. The fields have no outline, so a floating
/// label would straddle their edge.
class LabeledField extends StatelessWidget {
  const LabeledField(this.label, {super.key, required this.field});
  final String label;
  final Widget field;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    spacing: Space.sm,
    children: [
      ExcludeSemantics(
        child: Text(label, style: Theme.of(context).textTheme.labelLarge),
      ),
      Semantics(label: label, child: field),
    ],
  );
}

/// A decimal number with its [unit] behind it.
class NumberField extends StatelessWidget {
  const NumberField({
    super.key,
    required this.controller,
    required this.unit,
    this.hint,
    this.error,
    this.focusNode,
    this.autofocus = false,
    this.onChanged,
    required this.onSubmitted,
  });
  final TextEditingController controller;
  final String unit;
  final String? hint;
  final String? error;
  final FocusNode? focusNode;
  final bool autofocus;
  final ValueChanged<String>? onChanged;
  final VoidCallback onSubmitted;

  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    focusNode: focusNode,
    autofocus: autofocus,
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    decoration: InputDecoration(
      hintText: hint,
      suffixText: unit,
      errorText: error,
    ),
    onChanged: onChanged,
    onSubmitted: (_) => onSubmitted(),
  );
}
