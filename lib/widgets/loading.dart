import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderBase;
import 'package:material_ui/material_ui.dart';

import '../theme/app_icons.dart';
import '../theme/app_theme.dart';
import '../theme/tokens.dart';
import 'empty_state.dart';

/// Stands in for a page while its data loads. The data is on the device and
/// usually there at once, so the outline only fades in when it takes longer.
class LoadingView extends StatefulWidget {
  const LoadingView({super.key});

  @override
  State<LoadingView> createState() => _LoadingViewState();
}

class _LoadingViewState extends State<LoadingView>
    with SingleTickerProviderStateMixin {
  // Without animations only the fade goes. The wait has to stay, or the
  // outline would flash.
  late final _wait = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
    animationBehavior: AnimationBehavior.preserve,
  );

  @override
  void initState() {
    super.initState();
    unawaited(_wait.forward());
  }

  @override
  void dispose() {
    _wait.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Loading',
    child: FadeTransition(
      opacity: _wait.drive(
        CurveTween(
          curve: MediaQuery.disableAnimationsOf(context)
              ? const Threshold(0.6)
              : const Interval(0.6, 1),
        ),
      ),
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

/// Builds with [value], and with the last one there was while the page leaves.
/// Otherwise a page whose workout was just deleted would say so on its way out.
class KeepWhileLeaving<T extends Object> extends StatefulWidget {
  const KeepWhileLeaving({
    super.key,
    required this.value,
    required this.builder,
  });
  final T? value;
  final Widget Function(BuildContext context, T? value) builder;

  @override
  State<KeepWhileLeaving<T>> createState() => _KeepWhileLeavingState<T>();
}

class _KeepWhileLeavingState<T extends Object>
    extends State<KeepWhileLeaving<T>> {
  T? _last;

  @override
  Widget build(BuildContext context) {
    final leaving = !(ModalRoute.of(context)?.isActive ?? true);
    if (widget.value != null || !leaving) _last = widget.value;
    return widget.builder(context, _last);
  }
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
