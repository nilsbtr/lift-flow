import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../data/database.dart';
import '../domain/equipment.dart';
import '../domain/units.dart';
import '../providers.dart';
import 'dialogs.dart';
import 'fields.dart';

/// Asks for the weight of the barbell or SZ bar and stores it.
Future<void> editBarWeight(
  BuildContext context,
  WidgetRef ref,
  Equipment equipment,
) async {
  final s = ref.read(settingsProvider);
  final settings = ref.read(settingsProvider.notifier);
  final sz = equipment == Equipment.szBar;
  final result = await showDialog<({double? kg})>(
    context: context,
    builder: (_) => _BarWeightDialog(
      title: sz ? 'SZ bar weight' : 'Bar weight',
      unit: s.weightUnit,
      barKg: settingsBarKg(equipment, s)!,
      custom: (sz ? s.szBarWeightKg : s.barWeightKg) != null,
    ),
  );
  if (result == null) return;
  await settings.update(
    sz
        ? AppSettingsCompanion(szBarWeightKg: Value(result.kg))
        : AppSettingsCompanion(barWeightKg: Value(result.kg)),
  );
}

/// Returns null on cancel and a null `kg` to go back to the default.
class _BarWeightDialog extends StatefulWidget {
  const _BarWeightDialog({
    required this.title,
    required this.unit,
    required this.barKg,
    required this.custom,
  });
  final String title;
  final WeightUnit unit;
  final double barKg;

  /// Whether the weight differs from the default.
  final bool custom;

  @override
  State<_BarWeightDialog> createState() => _BarWeightDialogState();
}

class _BarWeightDialogState extends State<_BarWeightDialog> {
  late final _ctrl = TextEditingController(
    text: fmtWeight(widget.barKg, widget.unit),
  );
  String? _error;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _submit() {
    final v = parseNumber(_ctrl.text);
    final kg = v == null ? null : unitToKg(v, widget.unit);
    if (kg == null || kg < 0 || kg > 100) {
      setState(() => _error = 'Enter a bar weight');
      return;
    }
    Navigator.pop(context, (kg: kg));
  }

  @override
  Widget build(BuildContext context) => InputDialog(
    title: widget.title,
    onSubmit: _submit,
    reset: widget.custom
        ? DialogAction(
            'Use default',
            onPressed: () => Navigator.pop(context, (kg: null)),
          )
        : null,
    children: [
      Semantics(
        label: widget.title,
        child: NumberField(
          controller: _ctrl,
          unit: widget.unit.label,
          error: _error,
          autofocus: true,
          onChanged: (_) => setState(() => _error = null),
          onSubmitted: _submit,
        ),
      ),
    ],
  );
}
