import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/database.dart';
import '../../providers.dart';
import '../../widgets/control_tile.dart';
import 'settings_section.dart';

/// Theme and colors.
class AppearanceSettings extends ConsumerWidget {
  const AppearanceSettings({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsProvider);
    final settings = ref.read(settingsProvider.notifier);
    final dark =
        s.themeMode == ThemePref.dark ||
        (s.themeMode == ThemePref.system &&
            MediaQuery.platformBrightnessOf(context) == Brightness.dark);
    return SettingsSection(
      'Appearance',
      children: [
        SegmentTile<ThemePref>(
          title: 'Theme',
          values: ThemePref.values,
          selected: s.themeMode,
          label: (v) => v.label,
          onChanged: (v) =>
              settings.update(AppSettingsCompanion(themeMode: Value(v))),
        ),
        if (ref.watch(dynamicSchemesProvider) != null)
          SwitchListTile(
            title: const Text('Material You'),
            subtitle: const Text('Use your wallpaper colors'),
            value: s.dynamicColor,
            onChanged: (v) =>
                settings.update(AppSettingsCompanion(dynamicColor: Value(v))),
          ),
        SwitchListTile(
          title: const Text('Pure black'),
          subtitle: const Text('Dark theme on a black background'),
          value: s.pureBlack,
          onChanged: dark
              ? (v) =>
                    settings.update(AppSettingsCompanion(pureBlack: Value(v)))
              : null,
        ),
      ],
    );
  }
}
