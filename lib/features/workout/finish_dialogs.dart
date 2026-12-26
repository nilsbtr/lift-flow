import 'package:material_ui/material_ui.dart';

import '../../domain/units.dart';
import '../../theme/tokens.dart';
import '../../widgets/common.dart';
import 'workout_controller.dart';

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
  final total = fmtCount(logged + open, 'set');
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
          scrollable: true,
          title: const Text('Finish workout?'),
          content: entered == 0 ? null : Text(kept),
          actions: [
            DialogAction('Cancel', onPressed: pop),
            DialogAction('Finish', onPressed: () => pop(UncheckedChoice.drop)),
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
      final back = live ? 'Keep training' : 'Keep editing';
      return AlertDialog(
        scrollable: true,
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
                FilledButton(onPressed: pop, child: Text(back)),
                if (fillable > 0) log,
                DialogAction(
                  live ? 'Discard workout' : 'Delete workout',
                  onPressed: () => pop(UncheckedChoice.discard),
                  danger: true,
                ),
              ] else ...[
                FilledButton(
                  onPressed: () => pop(UncheckedChoice.drop),
                  child: Text(
                    '${live ? 'Finish with' : 'Save'} '
                    '${fmtCount(logged, 'set')}',
                  ),
                ),
                if (fillable > 0) log,
                DialogAction(back, onPressed: pop),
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
  final at = fmtTime(context, lastSetAt);
  return showDialog<EndChoice>(
    context: context,
    builder: (ctx) => AlertDialog(
      scrollable: true,
      title: const Text('End at your last set?'),
      content: Text(
        'Your last set was ${fmtDuration(now.difference(lastSetAt))} ago, at '
        '$at. Ending then saves ${fmtDuration(lastSetAt.difference(startedAt))} '
        'instead of ${fmtDuration(now.difference(startedAt))}.',
      ),
      actions: [
        DialogAction('Cancel', onPressed: () => Navigator.pop(ctx)),
        DialogAction(
          'End now',
          onPressed: () => Navigator.pop(ctx, EndChoice.now),
        ),
        DialogAction(
          'End at $at',
          onPressed: () => Navigator.pop(ctx, EndChoice.lastSet),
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
  final at = lastSetAt == null ? null : fmtTime(context, lastSetAt);
  final last = at == null ? 'No sets are logged.' : 'Your last set was at $at.';
  return showDialog<ForgottenChoice>(
    context: context,
    builder: (ctx) => AlertDialog(
      scrollable: true,
      title: const Text('Still working out?'),
      content: Text(
        'This workout has been running for ${fmtDuration(running)}. $last',
      ),
      actions: [
        DialogAction(
          'Keep going',
          onPressed: () => Navigator.pop(ctx, ForgottenChoice.keepGoing),
        ),
        if (at != null)
          DialogAction(
            'End at $at',
            onPressed: () => Navigator.pop(ctx, ForgottenChoice.endAtLastSet),
          )
        else
          DialogAction(
            'Discard',
            onPressed: () => Navigator.pop(ctx, ForgottenChoice.discard),
            danger: true,
          ),
      ],
    ),
  );
}
