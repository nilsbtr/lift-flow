import 'dart:math' as math;

import '../data/template_repository.dart';
import '../data/enums.dart';
import 'set_plan.dart';

/// What a workout would change in the template it was started from.
class TemplateUpdate {
  const TemplateUpdate({
    required this.items,
    this.added = const [],
    this.raised = const [],
    this.moreSets = 0,
    this.newRests = 0,
  });

  /// The template with the changes.
  final List<TemplateItem> items;

  /// Names of the exercises it gains.
  final List<String> added;

  /// Names of the exercises with a target that was beaten.
  final List<String> raised;
  final int moreSets;

  /// Exercises with another rest time.
  final int newRests;

  bool get isEmpty =>
      added.isEmpty && raised.isEmpty && moreSets == 0 && newRests == 0;

  /// “adds Dips · 1 more set · higher target for Squat”
  String get summary {
    String names(List<String> n) =>
        n.length == 1 ? n.single : '${n.length} exercises';
    return [
      if (added.isNotEmpty) 'adds ${names(added)}',
      if (moreSets > 0) '$moreSets more ${moreSets == 1 ? 'set' : 'sets'}',
      if (raised.isNotEmpty)
        'higher ${raised.length == 1 ? 'target' : 'targets'} '
            'for ${names(raised)}',
      if (newRests > 0) 'new rest ${newRests == 1 ? 'time' : 'times'}',
    ].join(' · ');
  }
}

/// Brings what was [done] in a workout into its [plan]. It only adds: a
/// skipped set or exercise says nothing about the plan, so it stays. Exercises
/// and working sets beyond the plan are appended, beaten targets go up and a
/// changed rest time is taken over. Added warm-ups and an exercise that stood
/// in for a planned one are for the day.
TemplateUpdate templateUpdate(List<TemplateItem> plan, List<LoggedItem> done) {
  final left = [...done];
  final items = <TemplateItem>[];
  final raised = <String>[];

  /// The muscle of what was skipped, and the number of sets if only some were.
  final skipped = <({MuscleGroup muscle, int? sets})>[];
  var moreSets = 0;
  var newRests = 0;

  T? higher<T extends num>(T? target, T? reached) =>
      target == null || reached == null ? target : math.max(target, reached);
  int working(TemplateItem i) => i.sets.where((s) => !s.type.isWarmup).length;

  for (final item in plan) {
    final muscle = item.exercise.muscleGroup;
    final at = left.indexWhere((d) => d.item.exercise.id == item.exercise.id);
    if (at < 0) {
      items.add(item);
      skipped.add((muscle: muscle, sets: null));
      continue;
    }
    final (item: log, :planned) = left.removeAt(at);
    final more = working(log) - working(item);
    if (more < 0) skipped.add((muscle: muscle, sets: -more));

    // Each set goes to the one it was started from. Counting them off would
    // give a skipped set the numbers of the next.
    final sets = [...item.sets];
    final extra = <SetPlan>[];
    var next = 0;
    for (final (i, p) in planned.indexed) {
      final d = log.sets[i];
      final own = item.sets.indexWhere((s) => s == p, next);
      if (own < 0) {
        if (!d.type.isWarmup) extra.add(d);
        continue;
      }
      next = own + 1;
      sets[own] = p.copyWith(
        loadKg: () => higher(p.loadKg, d.loadKg),
        seconds: () => higher(p.seconds, d.seconds),
        metres: () => higher(p.metres, d.metres),
      );
    }
    if (sets.indexed.any((e) => e.$2 != item.sets[e.$1])) {
      raised.add(item.exercise.name);
    }
    final like = sets.where((s) => s.type == SetType.normal).lastOrNull;
    // Sets without their plan count as more only beyond the planned number.
    for (final d in extra.skip(math.max(0, extra.length - math.max(0, more)))) {
      if (sets.length == kMaxPlannedSets) break;
      sets.add(
        d.type == SetType.normal && like != null
            ? like
            : like == null || like.hasTarget
            ? d
            : SetPlan(type: d.type),
      );
      moreSets++;
    }
    if (log.restSeconds != item.restSeconds) newRests++;
    items.add(item.copyWith(sets: sets, restSeconds: () => log.restSeconds));
  }

  final added = <TemplateItem>[];
  for (final (item: d, planned: _) in left) {
    final instead = skipped.indexWhere(
      (s) =>
          s.muscle == d.exercise.muscleGroup &&
          (s.sets == null || working(d) <= s.sets!),
    );
    instead < 0 ? added.add(d) : skipped.removeAt(instead);
  }

  // Their supersets must not run into those of the plan.
  final offset = plan.fold(0, (n, i) => math.max(n, i.supersetGroup ?? 0));
  return TemplateUpdate(
    items: normalizedSupersets([
      ...items,
      for (final d in added)
        d.copyWith(
          supersetGroup: () => switch (d.supersetGroup) {
            final g? => g + offset + 1,
            null => null,
          },
        ),
    ]),
    added: [for (final d in added) d.exercise.name],
    raised: raised,
    moreSets: moreSets,
    newRests: newRests,
  );
}
