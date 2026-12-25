import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/units.dart';
import '../../providers.dart';
import '../../theme/tokens.dart';
import '../../widgets/common.dart';
import '../../widgets/control_tile.dart';
import '../../widgets/text_metrics.dart';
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
      child: ControlTile(
        title: 'Body weight',
        subtitle: 'For this workout',
        inset: false,
        control: SizedBox(
          width: 110 * textScaleOf(context),
          child: Semantics(
            label: 'Body weight for this workout',
            child: NumberField(
              controller: _ctrl,
              unit: unit.label,
              hint: '–',
              onChanged: (v) {
                final n = parseNumber(v);
                ref
                    .read(workoutEditorProvider(widget.workoutId).notifier)
                    .setBodyweight(n == null ? null : unitToKg(n, unit));
              },
              onSubmitted: FocusScope.of(context).unfocus,
            ),
          ),
        ),
      ),
    );
  }
}
