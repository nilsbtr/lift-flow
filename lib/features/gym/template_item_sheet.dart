import 'package:material_ui/material_ui.dart';

import '../../data/template_repository.dart';
import '../../domain/units.dart';
import '../../theme/app_icons.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/common.dart';

/// What the item sheet changed: the item, and whether it is linked with the
/// next exercise.
class ItemEdit {
  const ItemEdit(this.item, {required this.link});
  final TemplateItem item;
  final bool link;
}

/// Result of [showTemplateItemSheet] when the exercise should be removed.
const removeItem = 'remove';

const _restStep = 15;
const _restMin = 15;
const _restMax = 600;

/// Rest and superset of one template exercise. Pops an
/// [ItemEdit] on Done, [removeItem] on Remove, and null if dismissed.
Future<Object?> showTemplateItemSheet(
  BuildContext context, {
  required TemplateItem item,
  required bool canLink,
  required bool linked,
  required int defaultRest,
}) => showAppSheet<Object>(
  context,
  (_) => _ItemSheet(
    item: item,
    canLink: canLink,
    linked: linked,
    defaultRest: defaultRest,
  ),
);

class _ItemSheet extends StatefulWidget {
  const _ItemSheet({
    required this.item,
    required this.canLink,
    required this.linked,
    required this.defaultRest,
  });

  final TemplateItem item;
  final bool canLink;
  final bool linked;
  final int defaultRest;

  @override
  State<_ItemSheet> createState() => _ItemSheetState();
}

class _ItemSheetState extends State<_ItemSheet> {
  late int? _rest = widget.item.restSeconds;
  late bool _link = widget.linked;

  void _stepRest(int delta) => setState(
    () => _rest = ((_rest ?? widget.defaultRest) + delta).clamp(
      _restMin,
      _restMax,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final muted = LiftColors.of(context).muted;
    final scheme = Theme.of(context).colorScheme;
    final rest = _rest ?? widget.defaultRest;
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.item.exercise.name, style: t.headlineSmall),
            const SizedBox(height: Space.lg),
            Text('Rest after each set', style: t.labelLarge),
            Row(
              children: [
                IconButton(
                  tooltip: 'Less rest',
                  onPressed: rest > _restMin
                      ? () => _stepRest(-_restStep)
                      : null,
                  icon: const AppIcon(AppIcons.minus),
                ),
                Expanded(
                  child: Text(
                    fmtClock(rest),
                    textAlign: TextAlign.center,
                    style: t.titleMedium?.copyWith(
                      fontFeatures: Fonts.tabular,
                      color: _rest == null ? muted : null,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'More rest',
                  onPressed: rest < _restMax
                      ? () => _stepRest(_restStep)
                      : null,
                  icon: const AppIcon(AppIcons.plus),
                ),
              ],
            ),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  _rest == null
                      ? 'Default from settings'
                      : 'Default is ${fmtClock(widget.defaultRest)}',
                  style: t.bodySmall?.copyWith(color: muted),
                ),
                if (_rest != null)
                  TextButton(
                    onPressed: () => setState(() => _rest = null),
                    child: const Text('Use default'),
                  ),
              ],
            ),
            const SizedBox(height: Space.sm),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Superset with next'),
              subtitle: Text(
                widget.canLink
                    ? 'Alternate sets with the exercise below'
                    : 'Add an exercise below to link',
              ),
              value: _link && widget.canLink,
              onChanged: widget.canLink
                  ? (v) => setState(() => _link = v)
                  : null,
            ),
            const SizedBox(height: Space.sm),
            FilledButton(
              onPressed: () => Navigator.pop(
                context,
                ItemEdit(
                  widget.item.copyWith(restSeconds: () => _rest),
                  link: _link && widget.canLink,
                ),
              ),
              child: const Text('Done'),
            ),
            TextButton.icon(
              onPressed: () => Navigator.pop(context, removeItem),
              style: TextButton.styleFrom(foregroundColor: scheme.error),
              icon: const AppIcon(AppIcons.trash, size: IconSizes.sm),
              label: const Text('Remove exercise'),
            ),
          ],
        ),
      ),
    );
  }
}
