import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/database.dart';
import '../../providers.dart';
import '../../theme/app_icons.dart';
import '../../widgets/common.dart';
import '../../widgets/control_tile.dart';
import 'settings_section.dart';

/// Length, start and alerts of the rest timer.
class RestSettings extends ConsumerStatefulWidget {
  const RestSettings({super.key});

  @override
  ConsumerState<RestSettings> createState() => _RestSettingsState();
}

class _RestSettingsState extends ConsumerState<RestSettings>
    with WidgetsBindingObserver {
  /// Whether Android lets the app set exact alarms. Null until it is known.
  bool? _exact;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _checkExact();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// It is changed in the system settings.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _checkExact();
  }

  Future<void> _checkExact() async {
    final v = await ref.read(notificationsProvider).canScheduleExact();
    if (mounted) setState(() => _exact = v);
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(settingsProvider);
    final settings = ref.read(settingsProvider.notifier);
    return SettingsSection(
      'Rest timer',
      children: [
        ControlTile(
          title: 'Default rest',
          controlInset: ValueStepper.inset,
          control: RestStepper(
            label: 'Default rest',
            seconds: s.defaultRestSeconds,
            onChanged: (v) => settings.update(
              AppSettingsCompanion(defaultRestSeconds: Value(v)),
            ),
          ),
        ),
        SwitchListTile(
          title: const Text('Start rest after each set'),
          value: s.autoStartRest,
          onChanged: (v) =>
              settings.update(AppSettingsCompanion(autoStartRest: Value(v))),
        ),
        SwitchListTile(
          title: const Text('Alert when rest is over'),
          subtitle: const Text('Notification while the phone is locked'),
          value: s.restAlerts,
          onChanged: (v) async {
            if (v) await ref.read(notificationsProvider).requestPermission();
            await settings.update(AppSettingsCompanion(restAlerts: Value(v)));
          },
        ),
        if (s.restAlerts && _exact == false)
          ListTile(
            title: const Text('Allow precise alerts'),
            subtitle: const Text(
              'Without this, Android may deliver the alert a bit late.',
            ),
            trailing: const AppIcon(AppIcons.openExternal),
            onTap: () => ref.read(notificationsProvider).requestExactAlarms(),
          ),
        SwitchListTile(
          title: const Text('Sound when rest is over'),
          subtitle: const Text('While the app is open'),
          value: s.restSound,
          onChanged: (v) async {
            // The sound is a notification, so Android 13+ asks first.
            if (v) await ref.read(notificationsProvider).requestPermission();
            await settings.update(AppSettingsCompanion(restSound: Value(v)));
          },
        ),
      ],
    );
  }
}
