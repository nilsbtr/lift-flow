import 'dart:async';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/database.dart';
import '../../providers.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';

/// One-time pointer to the set menu, which has no visible button of its own.
class SetMenuHint extends ConsumerWidget {
  const SetMenuHint({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(settingsProvider.select((s) => s.setMenuHintSeen))) {
      return const SizedBox.shrink();
    }
    final lift = LiftColors.of(context);
    return Container(
      margin: const EdgeInsets.fromLTRB(Space.md, Space.xs, Space.md, Space.sm),
      padding: const EdgeInsets.only(left: Space.md),
      decoration: BoxDecoration(color: lift.raised, borderRadius: Radii.smAll),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'Tap a set number to change its type, add a note or delete it.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
          TextButton(
            onPressed: () => markSetMenuHintSeen(ref),
            child: const Text('Got it'),
          ),
        ],
      ),
    );
  }
}

void markSetMenuHintSeen(WidgetRef ref) {
  if (ref.read(settingsProvider).setMenuHintSeen) return;
  unawaited(
    ref
        .read(settingsProvider.notifier)
        .update(const AppSettingsCompanion(setMenuHintSeen: Value(true))),
  );
}
