import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../providers.dart';
import '../../services/app_lock.dart';
import '../../widgets/common.dart';
import 'settings_section.dart';

/// The app lock.
class PrivacySettings extends ConsumerWidget {
  const PrivacySettings({super.key});

  Future<void> _setLock(BuildContext context, WidgetRef ref, bool on) async {
    final result = await ref.read(appLockProvider.notifier).setEnabled(on);
    if (!context.mounted || result != AuthResult.unavailable) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: const Text('Set a screen lock first'),
        content: const Text(
          'App lock unlocks with your phone’s fingerprint, PIN, pattern or '
          'password. Set one up in your phone’s settings, then try again.',
        ),
        actions: [DialogAction('OK', onPressed: () => Navigator.pop(ctx))],
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => SettingsSection(
    'Privacy',
    children: [
      SwitchListTile(
        title: const Text('App lock'),
        subtitle: const Text('Unlock with your fingerprint or screen lock'),
        value: ref.watch(settingsProvider.select((s) => s.appLock)),
        onChanged: (v) => _setLock(context, ref, v),
      ),
    ],
  );
}
