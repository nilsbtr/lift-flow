import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/database.dart';
import '../../domain/equipment.dart';
import '../../domain/loading.dart';
import '../../domain/units.dart';
import '../../providers.dart';
import '../../widgets/bar_weight_dialog.dart';
import '../gym/equipment_sheet.dart';
import 'plates_sheet.dart';
import 'setting_tile.dart';
import 'settings_section.dart';

/// Bar weights, own equipment and the plates there are.
class EquipmentSettings extends ConsumerWidget {
  const EquipmentSettings({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsProvider);
    final unit = s.weightUnit;
    final plates = parsePlates(s.plates, unit);
    return SettingsSection(
      'Equipment',
      children: [
        for (final (q, title, stored) in [
          (Equipment.barbell, 'Barbell weight', s.barWeightKg),
          (Equipment.szBar, 'EZ bar weight', s.szBarWeightKg),
        ])
          SettingTile(
            title: title,
            subtitle: stored == null ? 'Default' : null,
            value: '${fmtWeight(settingsBarKg(q, s)!, unit)} ${unit.label}',
            onTap: () => editBarWeight(context, ref, q),
          ),
        for (final q in ref.watch(customEquipmentProvider).values)
          SettingTile(
            title: q.name,
            subtitle: 'Added by you',
            value: q.barWeightKg == null
                ? null
                : '${fmtWeight(q.barWeightKg!, unit)} ${unit.label}',
            onTap: () => showEquipmentSheet(context, existing: q),
          ),
        SettingTile(
          title: 'Plates',
          subtitle: plates.isEmpty
              ? 'None'
              : '${plates.map((p) => fmtWeight(p, unit)).join(', ')} '
                    '${unit.label}',
          onTap: () => editPlates(context, ref),
        ),
      ],
    );
  }
}
