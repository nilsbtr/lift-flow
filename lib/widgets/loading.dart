import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderBase;
import 'package:material_ui/material_ui.dart';

import '../theme/app_icons.dart';
import '../theme/app_theme.dart';
import '../theme/tokens.dart';
import 'empty_state.dart';

/// Stands in for a page while its data loads. The data is on the device and
/// usually there at once, so the outline only fades in when it takes longer.
class LoadingView extends StatelessWidget {
  const LoadingView({super.key});

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Loading',
    child: TweenAnimationBuilder(
      tween: Tween<double>(begin: 0, end: 1),
      duration: const Duration(milliseconds: 900),
      curve: const Interval(0.6, 1),
      builder: (_, opacity, child) => Opacity(opacity: opacity, child: child),
      child: ListView(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: Space.lg),
        children: [
          for (final height in const [72.0, 160.0, 120.0])
            Container(
              height: height,
              margin: const EdgeInsets.only(bottom: Space.md),
              decoration: BoxDecoration(
                color: LiftColors.of(context).raised,
                borderRadius: Radii.mdAll,
              ),
            ),
        ],
      ),
    ),
  );
}

/// Stands in for what [providers] load: a [LoadingView], or a way to try again
/// when one of them failed.
class PendingView extends ConsumerWidget {
  const PendingView(this.providers, {super.key});
  final List<ProviderBase<AsyncValue<Object?>>> providers;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final failed = [
      for (final p in providers)
        if (ref.watch(p) case AsyncValue(hasError: true, hasValue: false)) p,
    ];
    if (failed.isEmpty) return const LoadingView();
    return EmptyState(
      icon: AppIcons.info,
      title: 'Couldn’t load this',
      message: 'Your data is still on this phone.',
      action: OutlinedButton(
        onPressed: () => failed.forEach(ref.invalidate),
        child: const Text('Try again'),
      ),
    );
  }
}
