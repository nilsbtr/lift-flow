import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/database.dart';
import '../../providers.dart';
import '../../theme/tokens.dart';
import '../../widgets/charts/balance_bars.dart';
import '../../widgets/charts/chart_card.dart';
import 'balance_band_dialog.dart';
import 'progress_providers.dart';

class BalanceCard extends ConsumerWidget {
  const BalanceCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final balance = ref.watch(muscleBalanceProvider);
    if (balance == null || balance.sets.isEmpty) return const SizedBox.shrink();
    final (min, max) = ref.watch(
      settingsProvider.select((s) => (s.balanceMin, s.balanceMax)),
    );
    final weeks = balance.weeks;

    Future<void> editTarget() async {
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

    return Padding(
      padding: const EdgeInsets.only(bottom: Space.md),
      child: ChartCard(
        title: 'Muscle balance',
        action: CardLink('Edit target', onPressed: editTarget),
        caption:
            'Working sets per week over '
            '${weeks == 1 ? 'the last week' : 'the last $weeks weeks'}. '
            'The band marks your target of $min–$max.',
        child: BalanceBars(
          sets: balance.sets,
          low: min.toDouble(),
          high: max.toDouble(),
        ),
      ),
    );
  }
}
