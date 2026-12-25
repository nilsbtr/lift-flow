import 'package:flutter/services.dart';

import '../domain/units.dart';

/// Puts the colons into a time as its digits are typed, see [hmsInput].
class HmsFormatter extends TextInputFormatter {
  const HmsFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final text = hmsInput(newValue.text);
    // What isn't a time, or is too long for one, is not taken at all.
    if (text.isEmpty
        ? newValue.text.contains(RegExp(r'[^\d:]'))
        : parseHms(text) == null && text.contains(RegExp('[1-9]'))) {
      return oldValue;
    }
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}
