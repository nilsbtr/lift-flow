import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:material_ui/material_ui.dart';

import '../../data/database.dart';
import '../../data/template_repository.dart';
import '../../domain/backup_nudge.dart';
import '../../domain/dates.dart';
import '../../domain/stats.dart';
import '../../domain/supersets.dart';
import '../../domain/template_sections.dart';

import '../../providers.dart';
import '../../theme/app_icons.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/common.dart';
import '../../widgets/plan_list.dart';
import '../../widgets/text_metrics.dart';
import '../gym/template_card.dart';
import '../gym/template_folders.dart';
import '../history/workout_day_sheet.dart';
import '../history/workout_summary_card.dart';
import '../settings/backup_actions.dart';
import '../workout/workout_actions.dart';

/// “Last done today”, “… 3 days ago” or “… 28 Nov”: [relativeDay] inside a
/// sentence, lowercase except for the month name.
String lastDoneCaption(DateTime day, [DateTime? now]) {
  final when = relativeDay(day, now);
  return 'Last done ${when[0].toLowerCase()}${when.substring(1)}';
}

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final templates = ref.watch(templatesProvider).value ?? const [];
    final history = ref.watch(historyProvider).value ?? const <Workout>[];

    final lastDone = <int, DateTime>{};
    for (final w in history) {
      final tid = w.templateId;
      if (tid != null) lastDone.putIfAbsent(tid, () => w.startedAt);
    }

    Widget inset(Widget child) => Padding(
      padding: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.sm),
      child: child,
    );
    // The card previews the template and the play button starts it.
    Widget tile(TemplateDetail d, {bool inFolder = false}) => Semantics(
      container: true,
      onTapHint: 'Preview',
      child: TemplateCard(
        detail: d,
        inFolder: inFolder,
        caption: switch (lastDone[d.template.id]) {
          final day? => lastDoneCaption(day),
          null => null,
        },
        onTap: () async {
          final action = await showAppSheet<String>(
            context,
            (_) => _TemplatePreviewSheet(detail: d),
          );
          if (!context.mounted) return;
          if (action == 'start') {
            await startWorkout(context, ref, templateId: d.template.id);
          } else if (action == 'edit') {
            await context.push('/gym/template/${d.template.id}');
          }
        },
        trailing: IconButton(
          tooltip: 'Start ${d.template.name}',
          onPressed: () =>
              startWorkout(context, ref, templateId: d.template.id),
          style: IconButton.styleFrom(
            backgroundColor: Theme.of(context).colorScheme.primaryContainer,
            foregroundColor: Theme.of(context).colorScheme.primary,
          ),
          icon: const AppIcon(AppIcons.playSolid, size: IconSizes.sm),
        ),
      ),
    );
    final sections = groupTemplates(
      templates,
      ref.watch(templateFoldersProvider).value ?? const [],
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Lift Flow')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: Space.xxl),
        children: [
          _WeekStrip(
            history: history,
            firstDay: ref.watch(
              settingsProvider.select((s) => s.firstDayOfWeek),
            ),
          ),
          const _WeekCaption(),
          const _StartButtons(),
          const _BackupNudge(),
          SectionLabel(
            'Your templates',
            trailing: templates.isEmpty
                ? null
                : TextButton(
                    onPressed: () => context.go('/gym?tab=templates'),
                    child: const Text('Manage'),
                  ),
          ),
          if (templates.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.lg),
              child: FlatCard(
                onTap: () => context.push('/gym/template/new'),
                child: Row(
                  children: [
                    AppIcon(
                      AppIcons.plus,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    const SizedBox(width: Space.md),
                    Expanded(
                      child: Text(
                        'Create a template, like “Push” or “Legs”, to start '
                        'it here with one tap.',
                        style: CardText.of(context).body,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          for (final d in sections.unfiled) inset(tile(d)),
          for (final s in sections.folders)
            if (s.templates.isNotEmpty)
              inset(
                FolderCard(
                  section: s,
                  onToggle: () => toggleFolder(ref, s.folder),
                  children: [
                    for (final d in s.templates) tile(d, inFolder: true),
                  ],
                ),
              ),
          if (history.isNotEmpty) ...[
            const SectionLabel('Last workout'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.lg),
              child: WorkoutSummaryCard(
                workout: history.first,
                onTap: () => context.go('/workouts/${history.first.id}'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Starts the template that is up next, or an empty workout. Gone while a
/// workout runs: the live bar resumes it.
class _StartButtons extends ConsumerWidget {
  const _StartButtons();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(homeWidgetSnapshotProvider);
    if (ref.watch(liveWorkoutProvider) != null) return const SizedBox.shrink();
    final style = FilledButton.styleFrom(
      minimumSize: const Size.fromHeight(56),
      textStyle: Theme.of(context).textTheme.titleMedium,
      iconSize: IconSizes.md,
    );
    final next = s?.templateId;
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.lg, Space.lg, Space.lg, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: Space.xs,
        children: s == null
            // Keeps the place until it is known what is up next.
            ? const [SizedBox(height: 56)]
            : next == null
            ? [
                FilledButton.icon(
                  style: style,
                  onPressed: () => startWorkout(context, ref),
                  icon: const AppIcon(AppIcons.plus),
                  label: const Text('Start workout'),
                ),
              ]
            : [
                FilledButton.icon(
                  style: style,
                  onPressed: () => startWorkout(context, ref, templateId: next),
                  icon: const AppIcon(AppIcons.playSolid),
                  label: Text(
                    'Start ${s.templateName ?? 'template'}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                TextButton(
                  onPressed: () => startWorkout(context, ref),
                  child: const Text('Start empty workout'),
                ),
              ],
      ),
    );
  }
}

class _WeekStrip extends StatelessWidget {
  const _WeekStrip({required this.history, required this.firstDay});
  final List<Workout> history;

  /// [DateTime.monday] … [DateTime.sunday].
  final int firstDay;

  @override
  Widget build(BuildContext context) {
    final today = dayOf(DateTime.now());
    final first = weekStart(today, firstDay);
    final days = [for (var i = 0; i < 7; i++) addDays(first, i)];
    final trained = <int>{};
    for (final w in history) {
      final day = dayOf(w.startedAt);
      if (day.isBefore(first)) break;
      trained.add(days.indexOf(day));
    }
    final t = Theme.of(context).textTheme;
    final lift = LiftColors.of(context);
    final scheme = Theme.of(context).colorScheme;
    // Grows with the text, as in the month calendar.
    final circle = math.min(44.0, 40 * textScaleOf(context));

    void openDay(int i) => showWorkoutDaySheet(
      context,
      day: days[i],
      history: history,
      workoutPath: (id) => '/workouts/$id',
    );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Space.lg),
      child: Row(
        children: [
          for (var i = 0; i < 7; i++)
            Expanded(
              child: Semantics(
                button: trained.contains(i),
                onTap: trained.contains(i) ? () => openDay(i) : null,
                label:
                    '${fmtSpokenDay(days[i])}'
                    '${trained.contains(i) ? ', trained' : ''}',
                excludeSemantics: true,
                child: InkWell(
                  borderRadius: Radii.smAll,
                  onTap: trained.contains(i) ? () => openDay(i) : null,
                  child: Column(
                    children: [
                      Text(
                        weekdayLetter(days[i].weekday),
                        style: t.labelSmall?.copyWith(color: lift.muted),
                      ),
                      const SizedBox(height: Space.xs),
                      Container(
                        width: circle,
                        height: circle,
                        padding: const EdgeInsets.all(2),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: trained.contains(i)
                              ? lift.done
                              : Colors.transparent,
                          border: Border.all(
                            color: days[i] == today
                                ? scheme.primary
                                : trained.contains(i)
                                ? lift.done
                                : scheme.outline,
                            width: days[i] == today ? 2 : 1,
                          ),
                        ),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            '${days[i].day}',
                            style: t.labelLarge?.copyWith(
                              color: trained.contains(i)
                                  ? scheme.onSecondary
                                  : scheme.onSurface,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// This week against the goal, and the streak. Opens Progress.
class _WeekCaption extends ConsumerWidget {
  const _WeekCaption();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(weekSummaryProvider);
    if (s.goal == null && s.workouts == 0 && s.streak == 0) {
      return const SizedBox.shrink();
    }
    final parts = [
      s.goal == null
          ? '${s.workouts} this week'
          : '${s.workouts} of ${s.goal} this week',
      if (s.streak > 1) '${s.streak}-week streak',
    ];
    return Padding(
      padding: const EdgeInsets.only(top: Space.xs),
      child: Center(
        child: TextButton(
          onPressed: () => context.go('/progress'),
          style: TextButton.styleFrom(
            foregroundColor: LiftColors.of(context).muted,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(parts.join(' · '), textAlign: TextAlign.center),
              ),
              const SizedBox(width: Space.xs),
              const RowChevron(),
            ],
          ),
        ),
      ),
    );
  }
}

/// A dismissible suggestion to back up after [kBackupNudgeEvery] workouts.
class _BackupNudge extends ConsumerWidget {
  const _BackupNudge();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lastBackup = ref.watch(
      settingsProvider.select((s) => s.lastBackupAt),
    );
    final snoozed = ref.watch(
      settingsProvider.select((s) => s.backupSnoozedAt),
    );
    final history = ref.watch(historyProvider).value ?? const <Workout>[];
    final finished = [
      for (final w in history)
        if (w.endedAt != null) w.endedAt!,
    ];
    if (!backupNudgeDue(
      finished,
      lastBackupAt: lastBackup,
      snoozedAt: snoozed,
    )) {
      return const SizedBox.shrink();
    }
    final n = workoutsSinceBackup(
      finished,
      lastBackupAt: lastBackup,
      snoozedAt: snoozed,
    );
    const label = 'Back up now';
    void backUp() => unawaited(exportBackup(context, ref));
    // Large text needs the width of the button.
    final below = textScaleOf(context) > 1.3;
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.lg, Space.lg, Space.lg, 0),
      child: FlatCard(
        padding: const EdgeInsets.fromLTRB(
          Space.lg,
          Space.md,
          Space.xs,
          Space.md,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: CardHeading(
                    'Back up your data',
                    support:
                        '$n workouts since '
                        '${lastBackup == null ? 'you started' : 'your last backup'}.',
                  ),
                ),
                if (!below)
                  TextButton(onPressed: backUp, child: const Text(label)),
                IconButton(
                  tooltip: 'Dismiss',
                  onPressed: () => unawaited(
                    ref.read(settingsProvider.notifier).snoozeBackupNudge(),
                  ),
                  icon: const AppIcon(AppIcons.close),
                ),
              ],
            ),
            if (below) LinkButton(label, onPressed: backUp),
          ],
        ),
      ),
    );
  }
}

class _TemplatePreviewSheet extends ConsumerWidget {
  const _TemplatePreviewSheet({required this.detail});
  final TemplateDetail detail;

  /// Exercise rows, with each superset in one marked block.
  List<Widget> _rows(TextTheme t, WeightUnit unit, Color accent) {
    final items = detail.items;
    Widget row(TemplateItem it) => Padding(
      padding: const EdgeInsets.symmetric(vertical: Space.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: Space.xs,
        children: [
          Text(it.exercise.name, style: t.titleSmall),
          PlanList(exercise: it.exercise, sets: it.sets, unit: unit),
        ],
      ),
    );
    final runEnd = {
      for (final (s, e) in supersetRuns([
        for (final i in items) i.supersetGroup,
      ]))
        s: e,
    };
    final out = <Widget>[];
    for (var i = 0; i < items.length;) {
      final end = runEnd[i];
      if (end == null) {
        out.add(row(items[i++]));
        continue;
      }
      out.add(
        Container(
          margin: const EdgeInsets.symmetric(vertical: Space.xs),
          padding: const EdgeInsets.only(left: Space.md),
          decoration: BoxDecoration(
            border: Border(left: BorderSide(color: accent, width: 3)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                supersetLabel(end - i),
                style: t.labelSmall?.copyWith(color: accent),
              ),
              for (var k = i; k < end; k++) row(items[k]),
            ],
          ),
        ),
      );
      i = end;
    }
    return out;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unit = ref.watch(settingsProvider.select((s) => s.weightUnit));
    final theme = Theme.of(context);
    return AppSheet(
      title: detail.template.name,
      message: detail.items.isEmpty
          ? 'No exercises yet'
          : templateCounts(detail.items),
      inset: true,
      footer: SheetFooter(
        label: 'Start ${detail.template.name}',
        onPressed: () => Navigator.pop(context, 'start'),
        secondary: TextButton(
          onPressed: () => Navigator.pop(context, 'edit'),
          child: const Text('Edit template'),
        ),
      ),
      children: _rows(theme.textTheme, unit, theme.colorScheme.primary),
    );
  }
}
