import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/database.dart';
import '../../providers.dart';
import '../../theme/app_icons.dart';
import '../../theme/tokens.dart';
import '../../widgets/common.dart';
import 'balance_card.dart';
import 'bodyweight_card.dart';
import 'consistency_card.dart';
import 'lifetime_card.dart';
import 'records_card.dart';
import 'top_lifts_card.dart';
import 'weekly_card.dart';



class ProgressScreen extends ConsumerWidget {
  const ProgressScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final history = ref.watch(historyProvider).value ?? const <Workout>[];
    final weights = ref.watch(bodyweightEntriesProvider).value;

    if (history.isEmpty && (weights?.isEmpty ?? true)) {
      return Scaffold(
        appBar: AppBar(title: const Text('Progress')),
        body: const EmptyState(
          icon: AppIcons.progress,
          title: 'No progress yet',
          message: 'Finish a workout to see your trends here.',
        ),
      );
    }

    const gap = SizedBox(height: Space.md);
    return Scaffold(
      appBar: AppBar(title: const Text('Progress')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.xxl),
        children: [
          if (history.isNotEmpty) ...[
            ConsistencyCard(history),
            gap,
            WeeklyCard(history),
            gap,
            const BalanceCard(),
            const TopLiftsCard(),
            const RecordsCard(),
            LifetimeCard(history),
          ],
          BodyweightCard(weights ?? const []),
        ],
      ),
    );
  }
}
