import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/database.dart';
import '../../domain/dates.dart';
import '../../domain/units.dart';
import '../../providers.dart';
import '../../theme/app_icons.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/bodyweight_dialog.dart';

class BodyweightEntriesSheet extends ConsumerStatefulWidget {
  const BodyweightEntriesSheet({super.key});

  @override
  ConsumerState<BodyweightEntriesSheet> createState() => _BodyweightEntriesSheetState();
}

class _BodyweightEntriesSheetState extends ConsumerState<BodyweightEntriesSheet> {
  /// The last deleted entry, offered for undo.
  BodyweightEntry? _deleted;

  SettingsController get _ctrl => ref.read(settingsProvider.notifier);

  Future<void> _edit(BodyweightEntry e, List<BodyweightEntry> all) async {
    final w = await askBodyweight(
      context,
      unit: ref.read(settingsProvider).weightUnit,
      initialKg: e.kg,
      initialDate: e.date,
      editing: true,
      taken: {for (final o in all) o.date},
    );
    if (w != null) {
      await _ctrl.logBodyweight(w.kg, date: w.date, replacing: e.date);
    }
  }

  Future<void> _delete(BodyweightEntry e) async {
    setState(() => _deleted = e);
    await _ctrl.deleteBodyweightEntry(e.date);
  }

  Future<void> _undo(BodyweightEntry e) async {
    setState(() => _deleted = null);
    await _ctrl.logBodyweight(e.kg, date: e.date);
  }

  @override
  Widget build(BuildContext context) {
    final entries = ref.watch(bodyweightEntriesProvider).value ?? const [];
    final unit = ref.watch(settingsProvider.select((s) => s.weightUnit));
    final t = Theme.of(context).textTheme;
    final deleted = _deleted;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.sm),
          child: Text('Body weight', style: t.titleLarge),
        ),
        Flexible(
          child: ListView(
            shrinkWrap: true,
            children: [
              for (final e in entries.reversed)
                ListTile(
                  title: Text(
                    '${fmtWeight(e.kg, unit)} ${unit.label}',
                    style: const TextStyle(fontFeatures: Fonts.tabular),
                  ),
                  subtitle: Text(fmtDay(e.date)),
                  onTap: () => _edit(e, entries),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'Edit',
                        icon: const AppIcon(AppIcons.edit),
                        onPressed: () => _edit(e, entries),
                      ),
                      IconButton(
                        tooltip: 'Delete',
                        icon: const AppIcon(AppIcons.trash),
                        onPressed: () => _delete(e),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        if (deleted != null)
          ListTile(
            title: Text(
              'Deleted ${fmtShortDate(deleted.date)}',
              style: t.bodyMedium?.copyWith(
                color: LiftColors.of(context).muted,
              ),
            ),
            trailing: TextButton(
              onPressed: () => _undo(deleted),
              child: const Text('Undo'),
            ),
          ),
        const SizedBox(height: Space.sm),
      ],
    );
  }
}
