
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/database.dart';
import '../../domain/equipment.dart';
import '../../domain/loading.dart';
import '../../domain/units.dart';
import '../../providers.dart';
import '../../widgets/bar_weight_dialog.dart';
import '../../widgets/common.dart';
import 'plates_sheet.dart';
import 'setting_tile.dart';



/// Settings rows for the bar weights and the plates of the plate calculator.
class BarbellSettings extends ConsumerWidget {
  const BarbellSettings({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsProvider);
    final unit = s.weightUnit;
    final plates = parsePlates(s.plates, unit);
    return Column(
      children: [
        for (final (q, title, stored) in [
          (Equipment.barbell, 'Bar weight', s.barWeightKg),
          (Equipment.szBar, 'SZ bar weight', s.szBarWeightKg),
        ])
          SettingTile(
            title: title,
            subtitle: stored == null ? 'Default' : null,
            value: '${fmtWeight(settingsBarKg(q, s)!, unit)} ${unit.label}',
            onTap: () => editBarWeight(context, ref, q),
          ),
        SettingTile(
          title: 'Plates',
          subtitle: plates.isEmpty
              ? 'None'
              : '${plates.map((p) => fmtWeight(p, unit)).join(', ')} '
                    '${unit.label}',
          onTap: () => showAppSheet<void>(context, (_) => const PlatesSheet()),
        ),
      ],
    );
  }
}
