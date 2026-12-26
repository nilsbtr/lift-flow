import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/database.dart';
import '../../providers.dart';
import '../../widgets/common.dart';
import '../../widgets/control_tile.dart';
import 'settings_section.dart';

/// The weekly goal, the week, and how sets are logged.
class WorkoutSettings extends ConsumerWidget {
  const WorkoutSettings({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsProvider);
    final settings = ref.read(settingsProvider.notifier);
    final goal = s.weeklyGoal;
    return SettingsSection(
      'Workout',
      children: [
        ControlTile(
          title: 'Weekly goal',
          subtitle: 'Workouts per week',
          controlInset: ValueStepper.inset,
          control: ValueStepper(
            label: 'Weekly goal',
            value: goal?.toString() ?? 'Off',
            muted: goal == null,
            lessTooltip: 'Lower goal',
            moreTooltip: 'Higher goal',
            onLess: goal == null
                ? null
                : () => settings.setWeeklyGoal(goal == 1 ? null : goal - 1),
            onMore: (goal ?? 0) < 7
                ? () => settings.setWeeklyGoal((goal ?? 0) + 1)
                : null,
          ),
        ),
        SegmentTile<int>(
          title: 'First day of week',
          values: const [DateTime.monday, DateTime.sunday, DateTime.saturday],
          selected: s.firstDayOfWeek,
          label: (v) => switch (v) {
            DateTime.sunday => 'Sun',
            DateTime.saturday => 'Sat',
            _ => 'Mon',
          },
          onChanged: (v) =>
              settings.update(AppSettingsCompanion(firstDayOfWeek: Value(v))),
        ),
        SegmentTile<EffortMode>(
          title: 'Set effort',
          values: EffortMode.values,
          selected: s.effortMode,
          label: (v) => v.label,
          onChanged: (v) =>
              settings.update(AppSettingsCompanion(effortMode: Value(v))),
        ),
        SwitchListTile(
          title: const Text('Keep screen on'),
          subtitle: const Text('While a workout is running'),
          value: s.keepScreenOn,
          onChanged: (v) =>
              settings.update(AppSettingsCompanion(keepScreenOn: Value(v))),
        ),
      ],
    );
  }
}
