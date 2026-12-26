import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/database.dart';
import '../../data/exercise_repository.dart';
import '../../domain/loading.dart';
import '../../domain/units.dart';
import '../../providers.dart';
import '../../theme/app_icons.dart';
import '../../theme/tokens.dart';
import '../../widgets/common.dart';

/// Adds equipment, or edits or deletes [existing]. Returns what was saved.
Future<CustomEquipment?> showEquipmentSheet(
  BuildContext context, {
  CustomEquipment? existing,
}) => showAppSheet<CustomEquipment>(
  context,
  form: true,
  (_) => _EquipmentSheet(existing: existing),
);

/// Opens custom equipment, with its bar weight if it has one.
class EquipmentButton extends ConsumerWidget {
  const EquipmentButton(this.equipment, {super.key});
  final CustomEquipment equipment;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final q = equipment;
    final unit = ref.watch(settingsProvider.select((s) => s.weightUnit));
    final bar = q.barWeightKg ?? 0;
    return LinkButton(
      bar > 0
          ? '${q.name}: ${fmtWeight(bar, unit)} ${unit.label}'
          : 'Edit ${q.name}',
      icon: AppIcons.edit,
      onPressed: () => showEquipmentSheet(context, existing: q),
    );
  }
}

class _EquipmentSheet extends ConsumerStatefulWidget {
  const _EquipmentSheet({this.existing});
  final CustomEquipment? existing;

  @override
  ConsumerState<_EquipmentSheet> createState() => _EquipmentSheetState();
}

class _EquipmentSheetState extends ConsumerState<_EquipmentSheet> {
  late final _unit = ref.read(settingsProvider).weightUnit;
  late final _name = TextEditingController(text: widget.existing?.name);
  late final _bar = TextEditingController(
    text: _text(widget.existing?.barWeightKg),
  );
  late final _step = TextEditingController(
    text: _text(widget.existing?.stepKg),
  );
  final _nameFocus = FocusNode();
  final _weightFocus = FocusNode();
  late bool _plates = widget.existing?.barWeightKg != null;
  late final (String, bool, String) _initial;
  bool _saving = false;
  String? _nameError;
  String? _weightError;

  String _text(double? kg) => kg == null ? '' : fmtWeight(kg, _unit);

  (String, bool, String) get _entered =>
      (_name.text, _plates, (_plates ? _bar : _step).text);

  @override
  void initState() {
    super.initState();
    _initial = _entered;
  }

  @override
  void dispose() {
    _name.dispose();
    _bar.dispose();
    _step.dispose();
    _nameFocus.dispose();
    _weightFocus.dispose();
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
    if (name.isEmpty) return revealField(_nameFocus);
    if (!valid) return revealField(_weightFocus);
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
    } on Exception catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _nameError = e is DuplicateNameException
            ? 'You already have equipment with this name'
            : 'Couldn’t save it. Try again';
      });
      await revealField(_nameFocus);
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
          : '${fmtCount(n, 'exercise')} will show '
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
    final e = widget.existing;
    final usual = fmtWeight(loadStep(Equipment.other, _unit, const []), _unit);
    return DiscardGuard(
      dirty: () => _entered != _initial,
      saving: _saving,
      child: AppSheet(
        title: e == null ? 'New equipment' : 'Edit equipment',
        closable: true,
        inset: true,
        footer: SheetFooter(
          label: e == null ? 'Add' : 'Save',
          onPressed: _saving ? null : _save,
          secondary: e == null
              ? null
              : DialogAction(
                  'Delete equipment',
                  onPressed: () => _delete(e),
                  danger: true,
                ),
        ),
        children: [
          const SizedBox(height: Space.sm),
          Semantics(
            label: 'Equipment name',
            child: TextField(
              controller: _name,
              focusNode: _nameFocus,
              autofocus: e == null,
              textCapitalization: TextCapitalization.sentences,
              maxLength: 40,
              decoration: InputDecoration(
                hintText: 'Name, e.g. Trap bar or Smith machine',
                errorText: _nameError,
                counterText: '',
              ),
              onChanged: (_) => setState(() => _nameError = null),
            ),
          ),
          const SizedBox(height: Space.sm),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Loaded with plates'),
            subtitle: const Text('Shows which plates to load on each side.'),
            value: _plates,
            onChanged: (v) => setState(() {
              _plates = v;
              _weightError = null;
            }),
          ),
          const SizedBox(height: Space.sm),
          LabeledField(
            _plates
                ? 'Weight without plates'
                : 'Smallest weight step (optional)',
            field: NumberField(
              key: ValueKey(_plates),
              controller: _plates ? _bar : _step,
              focusNode: _weightFocus,
              unit: _unit.label,
              hint: _plates
                  ? 'E.g. ${_unit == WeightUnit.lb ? 45 : 20}'
                  : usual,
              error: _weightError,
              onChanged: (_) => setState(() => _weightError = null),
              onSubmitted: _save,
            ),
          ),
          HintText(
            _plates
                ? 'Part of the weight you log. Enter 0 if you only count the '
                      'plates.'
                : 'For suggested increases, $usual ${_unit.label} if empty.',
          ),
          const SizedBox(height: Space.sm),
        ],
      ),
    );
  }
}
