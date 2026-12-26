import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/stats.dart';
import '../../theme/tokens.dart';
import '../../widgets/common.dart';

/// Asks for the weekly sets band of the muscle balance chart. Returns
/// (min, max), or null when cancelled.
Future<(int, int)?> askBalanceBand(
  BuildContext context, {
  required int min,
  required int max,
}) => showDialog<(int, int)>(
  context: context,
  builder: (_) => _BalanceBandDialog((min, max)),
);

class _BalanceBandDialog extends StatefulWidget {
  const _BalanceBandDialog(this.initial);
  final (int, int) initial;

  @override
  State<_BalanceBandDialog> createState() => _BalanceBandDialogState();
}

class _BalanceBandDialogState extends State<_BalanceBandDialog> {
  late final _min = TextEditingController(text: '${widget.initial.$1}');
  late final _max = TextEditingController(text: '${widget.initial.$2}');
  String? _error;

  @override
  void dispose() {
    _min.dispose();
    _max.dispose();
    super.dispose();
  }

  void _submit() {
    final lo = int.tryParse(_min.text.trim());
    final hi = int.tryParse(_max.text.trim());
    final error = balanceBandError(lo, hi);
    if (error == null) return Navigator.pop(context, (lo!, hi!));
    setState(() => _error = error);
  }

  Widget _field(String label, TextEditingController ctrl) {
    final last = ctrl == _max;
    return Expanded(
      child: LabeledField(
        label,
        field: TextField(
          controller: ctrl,
          keyboardType: TextInputType.number,
          textInputAction: last ? TextInputAction.done : TextInputAction.next,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          onChanged: (_) => setState(() => _error = null),
          onSubmitted: last ? (_) => _submit() : null,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => InputDialog(
    title: 'Weekly target',
    message:
        'Working sets per muscle to aim for. Secondary muscles count half a '
        'set.',
    onSubmit: _submit,
    reset: widget.initial == kBalanceDefault
        ? null
        : DialogAction(
            'Use default',
            onPressed: () => Navigator.pop(context, kBalanceDefault),
          ),
    children: [
      Row(
        spacing: Space.md,
        children: [_field('Min', _min), _field('Max', _max)],
      ),
      if (_error case final e?)
        Padding(
          padding: const EdgeInsets.only(top: Space.sm),
          child: Semantics(
            liveRegion: true,
            child: Text(
              e,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: Theme.of(context).colorScheme.error),
            ),
          ),
        ),
    ],
  );
}
