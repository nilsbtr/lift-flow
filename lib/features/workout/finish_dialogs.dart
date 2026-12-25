import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';

import '../../domain/units.dart';
import '../../theme/tokens.dart';
import 'workout_controller.dart';

final _clock = DateFormat('HH:mm');

String _sets(int n) => '$n ${n == 1 ? 'set' : 'sets'}';

/// What happens to the open sets ([WorkoutDraft.openSets]) when a workout is
/// finished or saved.
enum UncheckedChoice { drop, log, discard }

/// The question before finishing a live workout or saving a past one. It
/// changes nothing itself. Null when the user goes back to the workout.
Future<UncheckedChoice?> showFinishDialog(
  BuildContext context,
  WorkoutDraft draft,
) {
  final live = draft.isLive;
  final done = draft.completedSets;
  final entered = draft.enteredSets;
  final logged = draft.loggedSets;
  final open = draft.openSets;
  final fillable = draft.markableSets - entered;
  final total = _sets(logged + open);
  // Sets that were only typed are kept, so it says so. The count of the others
  // is the one in the app bar.
  final kept = entered == 0
      ? '$done of $total ${done == 1 ? 'is' : 'are'} logged.'
      : done == 0
      ? '$entered of $total ${entered == 1 ? 'has' : 'have'} your numbers but '
            'no ✓ and will be saved.'
      : '$done of $total ${done == 1 ? 'is' : 'are'} logged, plus $entered '
            'with your numbers but no ✓.';
  return showDialog<UncheckedChoice>(
    context: context,
    builder: (ctx) {
      void pop([UncheckedChoice? choice]) => Navigator.pop(ctx, choice);
      if (open == 0) {
        return AlertDialog(
          title: const Text('Finish workout?'),
          content: entered == 0 ? null : Text(kept),
          actions: [
            TextButton(onPressed: pop, child: const Text('Cancel')),
            TextButton(
              onPressed: () => pop(UncheckedChoice.drop),
              child: const Text('Finish'),
            ),
          ],
        );
      }
      final some = fillable < open;
      final log = OutlinedButton(
        onPressed: () => pop(UncheckedChoice.log),
        child: Text(
          '${some ? 'Log $fillable more' : 'Log all ${logged + open}'} '
          'and ${live ? 'finish' : 'save'}',
        ),
      );
      final back = Text(live ? 'Keep training' : 'Keep editing');
      return AlertDialog(
        title: Text(
          logged == 0
              ? 'No sets logged yet'
              : live
              ? 'Finish workout?'
              : 'Save workout?',
        ),
        content: Text(
          [
            if (logged == 0)
              'Tick a set to log it.'
            else
              '$kept The ${open == 1 ? 'other one' : 'other $open'} won’t be '
                  'saved.',
            if (fillable > 0)
              'Logging ${some ? 'more' : 'all'} fills in the suggested numbers.',
          ].join(' '),
        ),
        actions: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: Space.sm,
            children: [
              // With nothing logged, Finish was most likely a slip.
              if (logged == 0) ...[
                FilledButton(onPressed: pop, child: back),
                if (fillable > 0) log,
                TextButton(
                  onPressed: () => pop(UncheckedChoice.discard),
                  style: TextButton.styleFrom(
                    foregroundColor: Theme.of(ctx).colorScheme.error,
                  ),
                  child: Text(live ? 'Discard workout' : 'Delete workout'),
                ),
              ] else ...[
                FilledButton(
                  onPressed: () => pop(UncheckedChoice.drop),
                  child: Text(
                    '${live ? 'Finish with' : 'Save'} ${_sets(logged)}',
                  ),
                ),
                if (fillable > 0) log,
                TextButton(onPressed: pop, child: back),
              ],
            ],
          ),
        ],
      );
    },
  );
}

enum EndChoice { lastSet, now }

/// Offers to end the workout at [lastSetAt] when finishing long after it.
/// Null if dismissed.
Future<EndChoice?> askEndTime(
  BuildContext context, {
  required DateTime startedAt,
  required DateTime lastSetAt,
  required DateTime now,
}) {
  final at = _clock.format(lastSetAt);
  return showDialog<EndChoice>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('End at your last set?'),
      content: Text(
        'Your last set was ${fmtDuration(now.difference(lastSetAt))} ago, at '
        '$at. Ending then saves ${fmtDuration(lastSetAt.difference(startedAt))} '
        'instead of ${fmtDuration(now.difference(startedAt))}.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(ctx, EndChoice.now),
          child: const Text('End now'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(ctx, EndChoice.lastSet),
          child: Text('End at $at'),
        ),
      ],
    ),
  );
}

enum ForgottenChoice { endAtLastSet, keepGoing, discard }

/// Asks whether a workout running for [running] was forgotten. Ends at
/// [lastSetAt] when there is one, else offers to discard. Null if dismissed.
Future<ForgottenChoice?> askForgotten(
  BuildContext context, {
  required Duration running,
  required DateTime? lastSetAt,
}) {
  final last = lastSetAt == null
      ? 'No sets are logged.'
      : 'Your last set was at ${_clock.format(lastSetAt)}.';
  return showDialog<ForgottenChoice>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Still working out?'),
      content: Text(
        'This workout has been running for ${fmtDuration(running)}. $last',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, ForgottenChoice.keepGoing),
          child: const Text('Keep going'),
        ),
        if (lastSetAt != null)
          TextButton(
            onPressed: () => Navigator.pop(ctx, ForgottenChoice.endAtLastSet),
            child: Text('End at ${_clock.format(lastSetAt)}'),
          )
        else
          TextButton(
            onPressed: () => Navigator.pop(ctx, ForgottenChoice.discard),
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(ctx).colorScheme.error,
            ),
            child: const Text('Discard'),
          ),
      ],
    ),
  );
}
