import 'package:material_ui/material_ui.dart';

import '../theme/app_icons.dart';
import '../theme/tokens.dart';

/// The app bar button that opens and closes a [SearchField] above a list.
class SearchToggle extends StatelessWidget {
  const SearchToggle({
    super.key,
    required this.isOpen,
    required this.onPressed,
  });
  final bool isOpen;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: isOpen ? 'Close search' : 'Search',
    onPressed: onPressed,
    isSelected: isOpen,
    // The app bar colors its buttons and would hide the selection.
    color: isOpen ? Theme.of(context).colorScheme.primary : null,
    icon: const AppIcon(AppIcons.search),
  );
}

/// Lets Back close an open search above a list before it leaves the tab.
class SearchBack extends StatelessWidget {
  const SearchBack({
    super.key,
    required this.isOpen,
    required this.onClose,
    required this.child,
  });
  final bool isOpen;
  final VoidCallback onClose;
  final Widget child;

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !isOpen,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) onClose();
    },
    child: child,
  );
}

/// The field a [SearchToggle] opens, also the search of a picker.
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
      // The hint names the field only while it is empty.
      builder: (context, value, _) => Semantics(
        label: value.text.isEmpty ? null : hintText,
        child: TextField(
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
                    tooltip: value.text.isEmpty
                        ? 'Close search'
                        : 'Clear search',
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
    ),
  );
}
