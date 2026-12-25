import 'package:material_ui/material_ui.dart';

import '../theme/app_icons.dart';
import '../theme/tokens.dart';

/// The field a tab's search icon opens above its list, also the search of a
/// picker.
class SearchField extends StatelessWidget {
  const SearchField({
    super.key,
    required this.controller,
    required this.hintText,
    required this.onChanged,
    this.onClose,
    this.autofocus = true,
    this.focusNode,
    this.textCapitalization = TextCapitalization.none,
  });
  final TextEditingController controller;
  final String hintText;
  final ValueChanged<String> onChanged;

  /// Closes a search that can be, from the clear button of an empty field.
  final VoidCallback? onClose;
  final bool autofocus;

  final FocusNode? focusNode;
  final TextCapitalization textCapitalization;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.sm),
    child: ValueListenableBuilder(
      valueListenable: controller,
      builder: (context, value, _) => TextField(
        controller: controller,
        focusNode: focusNode,
        autofocus: autofocus,
        textCapitalization: textCapitalization,
        textInputAction: TextInputAction.search,
        onChanged: onChanged,
        decoration: InputDecoration(
          hintText: hintText,
          prefixIcon: const AppIcon(AppIcons.search),
          suffixIcon: value.text.isEmpty && onClose == null
              ? null
              : IconButton(
                  tooltip: value.text.isEmpty ? 'Close search' : 'Clear search',
                  onPressed: value.text.isEmpty
                      ? onClose
                      : () {
                          controller.clear();
                          onChanged('');
                        },
                  icon: const AppIcon(AppIcons.close, size: IconSizes.sm),
                ),
        ),
      ),
    ),
  );
}
