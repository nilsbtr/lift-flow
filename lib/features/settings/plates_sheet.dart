import 'dart:async';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/database.dart';
import '../../domain/loading.dart';
import '../../domain/units.dart';
import '../../providers.dart';
import '../../theme/tokens.dart';
import '../../widgets/common.dart';

/// Ticks the plates the plate calculator may use.
Future<void> editPlates(BuildContext context, WidgetRef ref) async {
  final s = ref.read(settingsProvider);
  final settings = ref.read(settingsProvider.notifier);
  final picked = await showAppSheet<List<double>>(
    context,
    (_) => _PlatesSheet(
      unit: s.weightUnit,
      initial: parsePlates(s.plates, s.weightUnit),
    ),
    form: true,
  );
  if (picked == null) return;
  final usual = parsePlates(null, s.weightUnit);
  await settings.update(
    AppSettingsCompanion(
      plates: Value(_same(picked, usual) ? null : encodePlates(picked)),
    ),
  );
}

bool _has(Iterable<double> plates, double kg) =>
    plates.any((p) => (p - kg).abs() < 1e-6);

bool _same(List<double> a, List<double> b) =>
    a.length == b.length && a.every((p) => _has(b, p));

/// Pops the plates in kg, heaviest first, or null when dismissed.
class _PlatesSheet extends StatefulWidget {
  const _PlatesSheet({required this.unit, required this.initial});
  final WeightUnit unit;
  final List<double> initial;

  @override
  State<_PlatesSheet> createState() => _PlatesSheetState();
}

class _PlatesSheetState extends State<_PlatesSheet> {
  late var _plates = widget.initial;

  /// Sizes on offer, which keep their place when they are unticked.
  late var _sizes = _sorted({...plateChoicesKg(widget.unit), ..._plates});
  final _other = TextEditingController();
  final _otherFocus = FocusNode();
  String? _error;

  @override
  void dispose() {
    _other.dispose();
    _otherFocus.dispose();
    super.dispose();
  }

  static List<double> _sorted(Iterable<double> plates) {
    final out = <double>[];
    for (final p in plates) {
      if (!_has(out, p)) out.add(p);
    }
    return out..sort((a, b) => b.compareTo(a));
  }

  void _tick(double kg, bool on) => setState(() {
    _plates = _sorted([
      for (final p in _plates)
        if (!_has([p], kg)) p,
      if (on) kg,
    ]);
  });

  /// Returns false when the typed size is no plate.
  bool _addOther() {
    final typed = parseNumber(_other.text) ?? 0;
    // As it will be shown, or two sizes could look the same.
    final v = (typed * 100).round() / 100;
    final kg = unitToKg(v, widget.unit);
    if (v < 0.1 || kg > 100) {
      return _reject(
        'Enter 0.1 to ${fmtWeight(100, widget.unit)} ${widget.unit.label}',
      );
    }
    if (_has(_plates, kg)) {
      return _reject(
        '${fmtWeight(kg, widget.unit)} ${widget.unit.label} is already there',
      );
    }
    _other.clear();
    _sizes = _sorted([..._sizes, kg]);
    _tick(kg, true);
    return true;
  }

  bool _reject(String error) {
    setState(() => _error = error);
    unawaited(revealField(_otherFocus));
    return false;
  }

  void _reset(List<double> usual) => setState(() {
    _plates = usual;
    _other.clear();
    _error = null;
  });

  /// A size still in the field counts as added.
  void _done() {
    if (_other.text.trim().isNotEmpty && !_addOther()) return;
    Navigator.pop(context, _plates);
  }

  @override
  Widget build(BuildContext context) {
    final unit = widget.unit;
    final usual = parsePlates(null, unit);
    return DiscardGuard(
      dirty: () =>
          _other.text.trim().isNotEmpty || !_same(_plates, widget.initial),
      child: AppSheet(
        title: 'Plates',
        message: 'Sizes you can load on each side, in ${unit.label}.',
        closable: true,
        inset: true,
        footer: SheetFooter(label: 'Done', onPressed: _done),
        children: [
          ChipWrap(
            children: [
              for (final p in _sizes)
                FilterChip(
                  // Wide enough for the whole target, so the runs line up.
                  label: ConstrainedBox(
                    constraints: const BoxConstraints(minWidth: Space.xl),
                    child: Text(
                      fmtWeight(p, unit),
                      textAlign: TextAlign.center,
                    ),
                  ),
                  selected: _has(_plates, p),
                  onSelected: (on) => _tick(p, on),
                ),
            ],
          ),
          const SizedBox(height: Space.md),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: Space.sm,
            children: [
              Expanded(
                child: Semantics(
                  label: 'Other plate size',
                  child: NumberField(
                    controller: _other,
                    focusNode: _otherFocus,
                    unit: unit.label,
                    hint: 'Other size',
                    error: _error,
                    onChanged: (_) => setState(() => _error = null),
                    onSubmitted: _addOther,
                  ),
                ),
              ),
              OutlinedButton(onPressed: _addOther, child: const Text('Add')),
            ],
          ),
          Reveal(
            child: _same(_plates, usual)
                ? null
                : LinkButton('Use default', onPressed: () => _reset(usual)),
          ),
          const SizedBox(height: Space.sm),
        ],
      ),
    );
  }
}
