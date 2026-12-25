
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/units.dart';
import '../../providers.dart';
import '../../theme/tokens.dart';
import 'workout_controller.dart';

class BodyweightField extends ConsumerStatefulWidget {
  const BodyweightField({super.key, required this.workoutId});
  final int workoutId;

  @override
  ConsumerState<BodyweightField> createState() => _BodyweightFieldState();
}

class _BodyweightFieldState extends ConsumerState<BodyweightField> {
  late final TextEditingController _ctrl;

  @override
  void initState() {
    super.initState();
    final unit = ref.read(settingsProvider).weightUnit;
    final kg = ref
        .read(workoutEditorProvider(widget.workoutId))
        .value
        ?.bodyweightKg;
    _ctrl = TextEditingController(text: kg == null ? '' : fmtWeight(kg, unit));
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final unit = ref.watch(settingsProvider.select((s) => s.weightUnit));
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.xs, 0, Space.xs, Space.md),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'Body weight for this workout',
              style: Theme.of(context).textTheme.bodyLarge,
            ),
          ),
          SizedBox(
            width: 110,
            child: TextField(
              controller: _ctrl,
              textAlign: TextAlign.center,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                hintText: '–',
                suffixText: unit.label,
              ),
              onChanged: (v) {
                final n = parseNumber(v);
                ref
                    .read(workoutEditorProvider(widget.workoutId).notifier)
                    .setBodyweight(n == null ? null : unitToKg(n, unit));
              },
            ),
          ),
        ],
      ),
    );
  }
}
