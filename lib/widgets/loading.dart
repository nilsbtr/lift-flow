import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import '../theme/tokens.dart';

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
