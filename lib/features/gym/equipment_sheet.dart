import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/database.dart';
import '../../data/exercise_repository.dart';
import '../../domain/loading.dart';
import '../../domain/units.dart';
import '../../providers.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/common.dart';

/// Adds equipment, or edits or deletes [existing]. Returns what was saved.
Future<CustomEquipment?> showEquipmentSheet(
  BuildContext context, {
  CustomEquipment? existing,
}) => showAppSheet<CustomEquipment>(
  context,
  (_) => _EquipmentSheet(existing: existing),
);

class _EquipmentSheet extends ConsumerStatefulWidget {
  const _EquipmentSheet({this.existing});
  final CustomEquipment? existing;

  @override
  ConsumerState<_EquipmentSheet> createState() => _EquipmentSheetState();
}

class _EquipmentSheetState extends ConsumerState<_EquipmentSheet> {
  late final WeightUnit _unit;
  late final TextEditingController _name;
  late final TextEditingController _bar;
  late final TextEditingController _step;
  late bool _plates;
  bool _saving = false;
  String? _nameError;
  String? _weightError;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _unit = ref.read(settingsProvider).weightUnit;
    String text(double? kg) => kg == null ? '' : fmtWeight(kg, _unit);
    _name = TextEditingController(text: e?.name);
    _bar = TextEditingController(text: text(e?.barWeightKg));
    _step = TextEditingController(text: text(e?.stepKg));
    _plates = e?.barWeightKg != null;
  }

  @override
  void dispose() {
    _name.dispose();
    _bar.dispose();
    _step.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    final name = ExerciseRepository.normalizeName(_name.text);
    final entered = (_plates ? _bar : _step).text.trim();
    final old = _plates
        ? widget.existing?.barWeightKg
        : widget.existing?.stepKg;
    final value = parseNumber(entered);
    // An unchanged weight keeps its exact kg value.
    final kg = old != null && entered == fmtWeight(old, _unit)
        ? old
        : value == null
        ? null
        : unitToKg(value, _unit);
    final valid = entered.isEmpty
        ? !_plates
        : kg != null && kg <= 500 && kg >= (_plates ? 0 : 0.01);
    setState(() {
      _nameError = name.isEmpty ? 'Give it a name' : null;
      _weightError = valid ? null : 'Enter a weight';
    });
    if (name.isEmpty || !valid) return;
    setState(() => _saving = true);
    try {
      final saved = await ref
          .read(customEquipmentProvider.notifier)
          .save(
            id: widget.existing?.id,
            name: name,
            barWeightKg: _plates ? kg : null,
            stepKg: _plates ? null : kg,
          );
      if (mounted) Navigator.pop(context, saved);
    } on DuplicateNameException {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _nameError = 'You already have equipment with this name';
      });
    }
  }

  Future<void> _delete(CustomEquipment e) async {
    final n = await ref.read(equipmentRepoProvider).usage(e.id);
    if (!mounted) return;
    final ok = await confirm(
      context,
      title: 'Delete ${e.name}?',
      message: n == 0
          ? 'No exercise uses it.'
          : '${n == 1 ? '1 exercise' : '$n exercises'} will show '
                '“${Equipment.other.label}” instead. Your logged sets stay.',
      action: 'Delete',
      destructive: true,
    );
    if (!ok || !mounted) return;
    await ref.read(customEquipmentProvider.notifier).delete(e.id);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final e = widget.existing;
    final usual = fmtWeight(loadStep(Equipment.other, _unit, const []), _unit);

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            e == null ? 'New equipment' : 'Edit equipment',
            style: t.headlineSmall,
          ),
          const SizedBox(height: Space.lg),
          TextField(
            controller: _name,
            autofocus: e == null,
            textCapitalization: TextCapitalization.sentences,
            maxLength: 40,
            decoration: InputDecoration(
              hintText: 'Name, e.g. Trap bar',
              errorText: _nameError,
              counterText: '',
            ),
          ),
          const SizedBox(height: Space.sm),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Takes plates'),
            subtitle: const Text('Shows which plates to load on each side.'),
            value: _plates,
            onChanged: (v) => setState(() {
              _plates = v;
              _weightError = null;
            }),
          ),
          const SizedBox(height: Space.sm),
          Text(_plates ? 'Weight without plates' : 'Smallest weight step'),
          const SizedBox(height: Space.sm),
          TextField(
            key: ValueKey(_plates),
            controller: _plates ? _bar : _step,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              hintText: _plates ? 'E.g. 20' : usual,
              suffixText: _unit.label,
              errorText: _weightError,
            ),
            onSubmitted: (_) => _save(),
          ),
          const SizedBox(height: Space.xs),
          Text(
            _plates
                ? 'Part of the weight you log. Enter 0 if you only count the '
                      'plates.'
                : 'For suggested increases. Leave it empty for '
                      '$usual ${_unit.label}.',
            style: t.bodySmall?.copyWith(color: LiftColors.of(context).muted),
          ),
          const SizedBox(height: Space.lg),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: Text(e == null ? 'Add' : 'Save'),
          ),
          if (e != null) ...[
            const SizedBox(height: Space.sm),
            TextButton(
              onPressed: () => _delete(e),
              style: TextButton.styleFrom(
                foregroundColor: Theme.of(context).colorScheme.error,
              ),
              child: const Text('Delete'),
            ),
          ],
        ],
      ),
    );
  }
}
