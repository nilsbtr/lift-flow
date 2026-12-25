import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../data/enums.dart';
import '../domain/dates.dart';
import '../domain/stats.dart';
import '../domain/units.dart';
import '../providers.dart';
import '../theme/app_icons.dart';
import '../theme/tokens.dart';
import 'common.dart';

/// A body weight on a local day.
typedef Weighin = ({double kg, DateTime date});

/// Asks for a weigh-in and stores it.
Future<void> logBodyweight(BuildContext context, WidgetRef ref) async {
  final settings = ref.read(settingsProvider);
  final entries = await ref.read(bodyweightRepoProvider).watchAll().first;
  if (!context.mounted) return;
  final w = await askBodyweight(
    context,
    unit: settings.weightUnit,
    initialKg: settings.bodyweightKg,
    taken: {for (final e in entries) e.date},
  );
  if (w == null) return;
  await ref.read(settingsProvider.notifier).logBodyweight(w.kg, date: w.date);
}

/// Asks for a weigh-in, today by default and never in the future. Returns null
/// when cancelled. [taken] holds the days that already have an entry.
Future<Weighin?> askBodyweight(
  BuildContext context, {
  required WeightUnit unit,
  double? initialKg,
  DateTime? initialDate,
  bool editing = false,
  Set<DateTime> taken = const {},
}) => showDialog<Weighin>(
  context: context,
  builder: (_) => _BodyweightDialog(
    unit: unit,
    initialKg: initialKg,
    initialDate: initialDate == null ? null : dayOf(initialDate),
    editing: editing,
    taken: taken,
  ),
);

class _BodyweightDialog extends StatefulWidget {
  const _BodyweightDialog({
    required this.unit,
    required this.initialKg,
    required this.initialDate,
    required this.editing,
    required this.taken,
  });
  final WeightUnit unit;
  final double? initialKg;
  final DateTime? initialDate;
  final bool editing;
  final Set<DateTime> taken;

  @override
  State<_BodyweightDialog> createState() => _BodyweightDialogState();
}

class _BodyweightDialogState extends State<_BodyweightDialog> {
  late final _ctrl = TextEditingController(
    text: switch (widget.initialKg) {
      final kg? => fmtWeight(kg, widget.unit),
      _ => '',
    },
  );
  final _today = dayOf(DateTime.now());
  late var _date = widget.initialDate ?? _today;
  String? _error;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _submit() {
    final v = parseNumber(_ctrl.text);
    final kg = v == null ? null : unitToKg(v, widget.unit);
    if (kg == null || kg < 20 || kg > 400) {
      setState(() => _error = 'Enter a realistic body weight');
      return;
    }
    Navigator.pop(context, (kg: kg, date: _date));
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2000),
      lastDate: _today,
    );
    if (picked != null && mounted) setState(() => _date = dayOf(picked));
  }

  @override
  Widget build(BuildContext context) {
    final replaces =
        widget.taken.contains(_date) &&
        !(widget.editing && _date == widget.initialDate);
    return InputDialog(
      title: widget.editing ? 'Edit weigh-in' : 'Log body weight',
      message: 'Used for volume and e1RM of bodyweight exercises.',
      onSubmit: _submit,
      children: [
        NumberField(
          controller: _ctrl,
          unit: widget.unit.label,
          error: _error,
          autofocus: true,
          onChanged: (_) => setState(() => _error = null),
          onSubmitted: _submit,
        ),
        const SizedBox(height: Space.sm),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: _pickDate,
            icon: const AppIcon(AppIcons.calendar, size: IconSizes.sm),
            label: Text(_date == _today ? 'Today' : fmtDay(_date)),
          ),
        ),
        if (replaces) const HintText('Replaces the entry for this day.'),
      ],
    );
  }
}
