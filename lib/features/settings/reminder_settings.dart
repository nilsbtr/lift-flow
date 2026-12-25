import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/dates.dart';
import '../../domain/reminders.dart';
import '../../providers.dart';
import '../../theme/tokens.dart';
import '../../widgets/common.dart';
import 'setting_tile.dart';
import 'settings_section.dart';

/// Training days and the time of their reminders.
class ReminderSettings extends ConsumerWidget {
  const ReminderSettings({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsProvider);
    final settings = ref.read(settingsProvider.notifier);
    final time = TimeOfDay(
      hour: s.reminderMinutes ~/ 60,
      minute: s.reminderMinutes % 60,
    );

    Future<void> toggleDay(int weekday) async {
      final days = toggleReminderDay(s.reminderDays, weekday);
      if (s.reminderDays == 0 &&
          !await ref.read(notificationsProvider).requestPermission()) {
        if (context.mounted) {
          toast(
            context,
            'Allow notifications in system settings for reminders',
          );
        }
        return;
      }
      await settings.setReminders(days: days);
    }

    Future<void> editTime() async {
      final t = await showTimePicker(context: context, initialTime: time);
      if (t == null) return;
      await settings.setReminders(minutes: t.hour * 60 + t.minute);
    }

    return SettingsSection(
      'Reminders',
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            Space.lg,
            Space.md,
            Space.lg,
            Space.sm,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: Space.xs,
            children: [
              Text(
                'Training days',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              ChipWrap(
                children: [
                  for (var i = 0; i < 7; i++)
                    if ((s.firstDayOfWeek - 1 + i) % 7 + 1 case final day)
                      FilterChip(
                        // A Monday was the first of that month.
                        label: Text(fmtWeekdayName(DateTime(2024, 1, day))),
                        showCheckmark: false,
                        selected: reminderOn(s.reminderDays, day),
                        onSelected: (_) => toggleDay(day),
                      ),
                ],
              ),
            ],
          ),
        ),
        SettingTile(
          title: 'Reminder time',
          subtitle: s.reminderDays == 0
              ? 'Pick a training day first'
              : 'Local time, repeats weekly',
          value: time.format(context),
          enabled: s.reminderDays != 0,
          onTap: editTime,
        ),
      ],
    );
  }
}
