import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../domain/units.dart';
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

/// Takes a decimal number with one separator, so what is typed can always be
/// read. It has up to [whole] digits before that, 6 characters in all and is
/// not above [max].
List<TextInputFormatter> decimalInput({int whole = 4, double? max}) => [
  LengthLimitingTextInputFormatter(6),
  _DecimalFormatter(RegExp('^\\d{0,$whole}([.,]\\d*)?\$'), max),
];

class _DecimalFormatter extends TextInputFormatter {
  _DecimalFormatter(this._number, this._max);
  final RegExp _number;
  final double? _max;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) =>
      _number.hasMatch(newValue.text) &&
          (_max == null || (parseNumber(newValue.text) ?? 0) <= _max)
      ? newValue
      : oldValue;
}

/// Puts the cursor in a field that was rejected and scrolls to it, also when
/// it had the focus already.
Future<void> revealField(FocusNode focus) async {
  focus.requestFocus();
  final text = focus.context;
  if (text == null) return;
  // All of the field, not only its text.
  await revealContext(
    text.findAncestorStateOfType<State<TextField>>()?.context ?? text,
  );
}

/// Scrolls until what [context] builds can be seen.
Future<void> revealContext(BuildContext context) => Scrollable.ensureVisible(
  context,
  duration: Motion.of(context, Motion.medium),
  curve: Motion.curve,
  alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart,
);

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
    inputFormatters: decimalInput(),
    decoration: InputDecoration(
      hintText: hint,
      suffixText: unit,
      errorText: error,
    ),
    onChanged: onChanged,
    onSubmitted: (_) => onSubmitted(),
  );
}
