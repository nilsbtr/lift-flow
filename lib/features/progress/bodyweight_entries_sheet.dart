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
import '../../widgets/common.dart';
import '../../widgets/picker.dart';

class BodyweightEntriesSheet extends ConsumerStatefulWidget {
  const BodyweightEntriesSheet({super.key});

  @override
  ConsumerState<BodyweightEntriesSheet> createState() =>
      _BodyweightEntriesSheetState();
}

class _BodyweightEntriesSheetState
    extends ConsumerState<BodyweightEntriesSheet> {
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
    final loaded = ref.watch(bodyweightEntriesProvider).value;
    final entries = loaded ?? const [];
    final unit = ref.watch(settingsProvider.select((s) => s.weightUnit));
    final deleted = switch (_deleted) {
      // Its day has been taken since, and undo would overwrite that entry.
      final d? when entries.any((e) => e.date == d.date) => null,
      final d => d,
    };
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SheetHeader(
          'Body weight',
          message: entries.isEmpty ? null : 'Tap an entry to change it.',
        ),
        Flexible(
          child: ScrollEdge(
            top: true,
            bottom: deleted != null,
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: entries.length,
              itemBuilder: (context, i) {
                final e = entries[entries.length - 1 - i];
                return ListTile(
                  contentPadding: const EdgeInsets.only(
                    left: Space.lg,
                    right: Space.xs,
                  ),
                  title: Text(
                    '${fmtWeight(e.kg, unit)} ${unit.label}',
                    style: const TextStyle(fontFeatures: Fonts.tabular),
                  ),
                  subtitle: Text(fmtDay(e.date)),
                  onTap: () => _edit(e, entries),
                  trailing: IconButton(
                    tooltip: 'Delete ${fmtShortDate(e.date)}',
                    icon: AppIcon(
                      AppIcons.trash,
                      color: LiftColors.of(context).muted,
                    ),
                    onPressed: () => _delete(e),
                  ),
                );
              },
            ),
          ),
        ),
        if (loaded?.isEmpty ?? false) const PickerNote('No entries yet.'),
        if (deleted != null)
          PickerNote(
            'Deleted ${fmtShortDate(deleted.date)}',
            action: TextButton(
              onPressed: () => _undo(deleted),
              child: const Text('Undo'),
            ),
          ),
        const SizedBox(height: Space.sm),
      ],
    );
  }
}
