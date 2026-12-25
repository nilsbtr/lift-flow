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

  /// “Adds Dips · 1 more set · higher target for Squat”
  String get summary {
    String names(List<String> n) =>
        n.length == 1 ? n.single : '${n.length} exercises';
    final text = [
      if (added.isNotEmpty) 'adds ${names(added)}',
      if (moreSets > 0) '$moreSets more ${moreSets == 1 ? 'set' : 'sets'}',
      if (raised.isNotEmpty)
        'higher ${raised.length == 1 ? 'target' : 'targets'} '
            'for ${names(raised)}',
      if (newRests > 0) 'new rest ${newRests == 1 ? 'time' : 'times'}',
    ].join(' · ');
    return text.isEmpty ? '' : text[0].toUpperCase() + text.substring(1);
  }
}

/// Brings what was [done] in a workout into its [plan], both as template
/// items. It only adds: a skipped set or exercise says nothing about the plan,
/// so it stays. Exercises and working sets beyond the plan are appended, beaten
/// targets go up and a changed rest time is taken over. Added warm-ups are for
/// the day.
TemplateUpdate templateUpdate(
  List<TemplateItem> plan,
  List<TemplateItem> done,
) {
  final left = [...done];
  final items = <TemplateItem>[];
  final raised = <String>[];
  var moreSets = 0;
  var newRests = 0;

  T? higher<T extends num>(T? target, T? reached) =>
      target == null || reached == null ? target : math.max(target, reached);

  for (final item in plan) {
    final at = left.indexWhere((d) => d.exercise.id == item.exercise.id);
    if (at < 0) {
      items.add(item);
      continue;
    }
    final log = left.removeAt(at);
    // Like with like, so a skipped warm-up doesn't shift the working sets.
    final warmups = log.sets.where((s) => s.type.isWarmup).iterator;
    final working = log.sets.where((s) => !s.type.isWarmup).iterator;
    final sets = <SetPlan>[];
    for (final s in item.sets) {
      final logged = s.type.isWarmup ? warmups : working;
      if (!logged.moveNext()) {
        sets.add(s);
        continue;
      }
      final d = logged.current;
      sets.add(
        s.copyWith(
          loadKg: () => higher(s.loadKg, d.loadKg),
          seconds: () => higher(s.seconds, d.seconds),
          metres: () => higher(s.metres, d.metres),
        ),
      );
    }
    if (sets.indexed.any((e) => e.$2 != item.sets[e.$1])) {
      raised.add(item.exercise.name);
    }
    final like = sets.where((s) => s.type == SetType.normal).lastOrNull;
    while (working.moveNext() && sets.length < kMaxPlannedSets) {
      final d = working.current;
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

  // Their supersets must not run into those of the plan.
  final offset = plan.fold(0, (n, i) => math.max(n, i.supersetGroup ?? 0));
  return TemplateUpdate(
    items: normalizedSupersets([
      ...items,
      for (final d in left)
        d.copyWith(
          supersetGroup: () => switch (d.supersetGroup) {
            final g? => g + offset + 1,
            null => null,
          },
        ),
    ]),
    added: [for (final d in left) d.exercise.name],
    raised: raised,
    moreSets: moreSets,
    newRests: newRests,
  );
}
