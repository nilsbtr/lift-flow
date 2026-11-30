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
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}
