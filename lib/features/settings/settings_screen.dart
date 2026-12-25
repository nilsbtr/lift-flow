import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/database.dart';
import '../../domain/units.dart';
import '../../providers.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/bodyweight_dialog.dart';
import '../../widgets/control_tile.dart';
import 'appearance_settings.dart';
import 'balance_band_dialog.dart';
import 'barbell_settings.dart';
import 'data_settings.dart';
import 'privacy_settings.dart';
import 'reminder_settings.dart';
import 'rest_settings.dart';
import 'setting_tile.dart';
import 'settings_section.dart';
import 'workout_settings.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _busy = false;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Settings')),
    body: AbsorbPointer(
      absorbing: _busy,
      child: ListView(
        padding: const EdgeInsets.only(bottom: Space.xxl),
        children: [
          const _BodySettings(),
          const RestSettings(),
          const WorkoutSettings(),
          const BarbellSettings(),
          const ReminderSettings(),
          const AppearanceSettings(),
          const _ProgressSettings(),
          const PrivacySettings(),
          DataSettings(
            onBusy: (v) {
              if (mounted) setState(() => _busy = v);
            },
          ),
          const _About(),
        ],
      ),
    ),
  );
}

class _BodySettings extends ConsumerWidget {
  const _BodySettings();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsProvider);
    final unit = s.weightUnit;
    final kg = s.bodyweightKg;
    return SettingsSection(
      'Units & body',
      children: [
        SegmentTile<WeightUnit>(
          title: 'Weight unit',
          values: WeightUnit.values,
          selected: unit,
          label: (v) => v.label,
          onChanged: (v) => ref
              .read(settingsProvider.notifier)
              .update(AppSettingsCompanion(weightUnit: Value(v))),
        ),
        SettingTile(
          title: 'Body weight',
          subtitle: 'Logged per day, charted in Progress',
          value: kg == null
              ? 'Not set'
              : '${fmtWeight(kg, unit)} ${unit.label}',
          valueMuted: kg == null,
          onTap: () => logBodyweight(context, ref),
        ),
      ],
    );
  }
}

class _ProgressSettings extends ConsumerWidget {
  const _ProgressSettings();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (min, max) = ref.watch(
      settingsProvider.select((s) => (s.balanceMin, s.balanceMax)),
    );

    Future<void> edit() async {
      final band = await askBalanceBand(context, min: min, max: max);
      if (band == null) return;
      await ref
          .read(settingsProvider.notifier)
          .update(
            AppSettingsCompanion(
              balanceMin: Value(band.$1),
              balanceMax: Value(band.$2),
            ),
          );
    }

    return SettingsSection(
      'Progress',
      children: [
        SettingTile(
          title: 'Muscle balance band',
          subtitle: 'Weekly sets per muscle on target',
          value: '$min–$max sets',
          onTap: edit,
        ),
      ],
    );
  }
}

class _About extends ConsumerWidget {
  const _About();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pkg = ref.watch(initialPackageInfoProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsSection(
          'About',
          children: [
            ListTile(
              title: const Text('Version'),
              trailing: Text('${pkg.version} (${pkg.buildNumber})'),
            ),
            SettingTile(
              title: 'Licenses',
              onTap: () => showLicensePage(
                context: context,
                applicationName: 'Lift Flow',
              ),
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.all(Space.lg),
          child: Text(
            'All data stays on this device.',
            textAlign: TextAlign.center,
            style: CardText.of(context).caption,
          ),
        ),
      ],
    );
  }
}
