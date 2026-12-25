import 'package:material_ui/material_ui.dart';

import '../../data/template_repository.dart';
import '../../domain/units.dart';
import '../../widgets/common.dart';
import '../../widgets/control_tile.dart';

/// What the item sheet changed: the item, and whether it is linked with the
/// next exercise.
class ItemEdit {
  const ItemEdit(this.item, {required this.link});
  final TemplateItem item;
  final bool link;
}

/// Result of [showTemplateItemSheet] when the exercise should be removed.
const removeItem = 'remove';

/// Rest and superset of one template exercise. Changes count however the sheet
/// is closed: returns the last [ItemEdit], [removeItem], or null when nothing
/// was touched.
Future<Object?> showTemplateItemSheet(
  BuildContext context, {
  required TemplateItem item,
  required bool canLink,
  required bool linked,
  required int defaultRest,
}) async {
  ItemEdit? edit;
  final result = await showAppSheet<Object>(
    context,
    (_) => _ItemSheet(
      item: item,
      canLink: canLink,
      linked: linked,
      defaultRest: defaultRest,
      onChanged: (e) => edit = e,
    ),
  );
  return result ?? edit;
}

class _ItemSheet extends StatefulWidget {
  const _ItemSheet({
    required this.item,
    required this.canLink,
    required this.linked,
    required this.defaultRest,
    required this.onChanged,
  });

  final TemplateItem item;
  final bool canLink;
  final bool linked;
  final int defaultRest;
  final ValueChanged<ItemEdit> onChanged;

  @override
  State<_ItemSheet> createState() => _ItemSheetState();
}

class _ItemSheetState extends State<_ItemSheet> {
  late int? _rest = widget.item.restSeconds;
  late bool _link = widget.linked;

  void _change(VoidCallback change) {
    setState(change);
    widget.onChanged(
      ItemEdit(
        widget.item.copyWith(restSeconds: () => _rest),
        link: _link && widget.canLink,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => AppSheet(
    title: widget.item.exercise.name,
    footer: SheetFooter(
      label: 'Done',
      onPressed: () => Navigator.pop(context),
      secondary: DialogAction(
        'Remove exercise',
        onPressed: () => Navigator.pop(context, removeItem),
        danger: true,
      ),
    ),
    children: [
      ControlTile(
        title: 'Rest after each set',
        subtitle: _rest == null
            ? 'Default from settings'
            : 'Default is ${fmtClock(widget.defaultRest)}',
        control: IntrinsicWidth(
          child: Column(
            children: [
              RestStepper(
                label: 'Rest after each set',
                seconds: _rest ?? widget.defaultRest,
                onChanged: (v) => _change(() => _rest = v),
                muted: _rest == null,
              ),
              Reveal(
                child: _rest == null
                    ? null
                    : Center(
                        heightFactor: 1,
                        child: DialogAction(
                          'Use default',
                          onPressed: () => _change(() => _rest = null),
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
      SwitchListTile(
        title: const Text('Superset with next'),
        subtitle: Text(
          widget.canLink
              ? 'Alternate sets with the exercise below'
              : 'Add an exercise below to link',
        ),
        value: _link && widget.canLink,
        onChanged: widget.canLink ? (v) => _change(() => _link = v) : null,
      ),
    ],
  );
}
