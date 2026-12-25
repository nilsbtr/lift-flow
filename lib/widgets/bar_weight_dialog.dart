import 'dart:async';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../data/database.dart';
import '../domain/equipment.dart';
import '../domain/units.dart';
import '../providers.dart';

/// Asks for the weight of the barbell or SZ bar and stores it.
Future<void> editBarWeight(
  BuildContext context,
  WidgetRef ref,
  Equipment equipment,
) async {
  final s = ref.read(settingsProvider);
  final settings = ref.read(settingsProvider.notifier);
  final sz = equipment == Equipment.szBar;
  final result = await _askBar(
    context,
    title: sz ? 'SZ bar weight' : 'Bar weight',
    unit: s.weightUnit,
    barKg: settingsBarKg(equipment, s)!,
    custom: (sz ? s.szBarWeightKg : s.barWeightKg) != null,
  );
  if (result == null) return;
  await settings.update(
    sz
        ? AppSettingsCompanion(szBarWeightKg: Value(result.kg))
        : AppSettingsCompanion(barWeightKg: Value(result.kg)),
  );
}

/// Asks for the bar weight. Returns null on cancel and a null `kg` to go back
/// to the default.
Future<({double? kg})?> _askBar(
  BuildContext context, {
  required String title,
  required WeightUnit unit,
  required double barKg,
  required bool custom,
}) {
  final ctrl = TextEditingController(text: fmtWeight(barKg, unit));
  return showDialog<({double? kg})>(
    context: context,
    builder: (ctx) {
      String? error;
      return StatefulBuilder(
        builder: (ctx, setLocal) {
          void submit() {
            final v = parseNumber(ctrl.text);
            final kg = v == null ? null : unitToKg(v, unit);
            if (kg == null || kg < 0 || kg > 100) {
              setLocal(() => error = 'Enter a bar weight');
              return;
            }
            Navigator.pop(ctx, (kg: kg));
          }

          return AlertDialog(
            title: Text(title),
            content: TextField(
              controller: ctrl,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                suffixText: unit.label,
                errorText: error,
              ),
              onSubmitted: (_) => submit(),
            ),
            actions: [
              if (custom)
                TextButton(
                  onPressed: () => Navigator.pop(ctx, (kg: null)),
                  child: const Text('Use default'),
                ),
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel'),
              ),
              TextButton(onPressed: submit, child: const Text('Save')),
            ],
          );
        },
      );
    },
  );
}
