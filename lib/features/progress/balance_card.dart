import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../providers.dart';
import '../../theme/app_icons.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/charts/balance_bars.dart';
import '../../widgets/charts/chart_card.dart';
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
    return Padding(
      padding: const EdgeInsets.only(bottom: Space.md),
      child: ChartCard(
        title: 'Muscle balance',
        action: _InfoTip(
          'Aim for $min–$max working sets per muscle each week. Below is '
          'light, above is heavy. Secondary muscles count half a set. '
          'Change the band in Settings.',
        ),
        caption:
            'Working sets per week over '
            '${weeks == 1 ? 'the last week' : 'the last $weeks weeks'}. '
            'The band marks $min–$max sets.',
        child: BalanceBars(
          sets: balance.sets,
          low: min.toDouble(),
          high: max.toDouble(),
        ),
      ),
    );
  }
}

/// An info button that explains the card in a tooltip.
class _InfoTip extends StatefulWidget {
  const _InfoTip(this.message);
  final String message;

  @override
  State<_InfoTip> createState() => _InfoTipState();
}

class _InfoTipState extends State<_InfoTip> {
  final _tip = GlobalKey<TooltipState>();

  @override
  Widget build(BuildContext context) => Tooltip(
    key: _tip,
    message: widget.message,
    triggerMode: TooltipTriggerMode.manual,
    showDuration: const Duration(seconds: 6),
    child: Semantics(
      label: 'About this chart',
      child: IconButton(
        onPressed: () => _tip.currentState?.ensureTooltipVisible(),
        icon: AppIcon(
          AppIcons.info,
          size: IconSizes.sm,
          color: LiftColors.of(context).muted,
        ),
      ),
    ),
  );
}
