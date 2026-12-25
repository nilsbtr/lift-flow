import 'package:flutter/foundation.dart';

import '../../data/database.dart';
import '../../data/template_repository.dart';
import '../../domain/set_plan.dart';
import '../../domain/supersets.dart';

/// A planned set while its template is edited. The [id] stays with it when the
/// sets around it come and go.
@immutable
class DraftSet {
  DraftSet(this.plan) : id = Object();
  const DraftSet._(this.id, this.plan);

  final Object id;
  final SetPlan plan;

  DraftSet withPlan(SetPlan plan) => DraftSet._(id, plan);
}

/// An exercise while its template is edited. The [id] stays with it like the
/// one of a [DraftSet].
@immutable
class DraftItem {
  DraftItem(TemplateItem item)
    : this._(Object(), item, [for (final p in item.sets) DraftSet(p)]);
  DraftItem._(this.id, TemplateItem item, this.sets)
    : item = item.copyWith(sets: [for (final s in sets) s.plan]);

  final Object id;
  final TemplateItem item;

  /// The sets of [item].
  final List<DraftSet> sets;

  bool get isFull => sets.length >= kMaxPlannedSets;
}

/// The exercises of a template being edited. Every change gives a new draft,
/// and an undo reads what was there from the draft before the change.
@immutable
class TemplateDraft {
  const TemplateDraft._(this.items);
  TemplateDraft([Iterable<TemplateItem> items = const []])
    : this._(_normalized([for (final i in items) DraftItem(i)]));

  /// Their superset groups are always clean, see [normalizeGroups].
  final List<DraftItem> items;

  List<int?> get groups => _groupsOf(items);

  /// What to save.
  List<TemplateItem> get result => [for (final i in items) i.item];

  int indexOf(Object id) => items.indexWhere((i) => i.id == id);

  TemplateDraft add(Iterable<Exercise> exercises) => TemplateDraft._([
    ...items,
    for (final e in exercises) DraftItem(TemplateItem.uniform(exercise: e)),
  ]);

  TemplateDraft remove(Object id) => TemplateDraft._(
    _normalized([
      for (final i in items)
        if (i.id != id) i,
    ]),
  );

  /// Brings back the exercise that [before] still had. It goes next to what
  /// is left of its superset and is linked with that again. Otherwise it goes
  /// behind the exercise that was in front of it, but never into a superset it
  /// wasn't in.
  TemplateDraft restore(Object id, {required TemplateDraft before}) {
    final was = before.indexOf(id);
    if (was < 0 || indexOf(id) >= 0) return this;
    final run = supersetRun(before.groups, was);
    final now = [for (final i in items) i.id];
    final old = [for (final i in before.items) i.id];
    bool kept(Object other) => other != id && now.contains(other);
    final partners = run == null
        ? const <Object>[]
        : old.sublist(run.start, run.end);
    final ahead = partners.takeWhile((p) => p != id).where(kept).lastOrNull;
    final behind = partners.skipWhile((p) => p != id).where(kept).firstOrNull;
    final at = ahead != null
        ? now.indexOf(ahead) + 1
        : behind != null
        ? now.indexOf(behind)
        : _outside(groups, _placeOf(id, old, now));
    final ahead_ = at > 0 && partners.contains(now[at - 1]);
    final after = at < now.length && partners.contains(now[at]);
    // Neighbors that were split since stay apart.
    final split = ahead_ && after && !isLinkedWithNext(groups, at - 1);
    final linked = insertLinked(
      groups,
      at,
      before: ahead_ && !split,
      after: after && !split,
    );
    return TemplateDraft._(
      _regrouped(
        [...items]..insert(at, before.items[was]),
        normalizeGroups(linked),
      ),
    );
  }

  /// Moves an exercise and, away from its own, its whole superset.
  TemplateDraft move(int from, int to) {
    final groups = this.groups;
    final order = moveGrouped(
      [for (var i = 0; i < items.length; i++) i],
      from,
      to,
      (i) => groups[i],
      nearest: true,
    );
    return TemplateDraft._(_normalized([for (final i in order) items[i]]));
  }

  /// Replaces the exercise's options, and links it with the next one or
  /// splits them.
  TemplateDraft withOptions(
    Object id,
    TemplateItem item, {
    required bool link,
  }) {
    final at = indexOf(id);
    if (at < 0) return this;
    final out = _with(at, DraftItem._(id, item, items[at].sets));
    if (link == isLinkedWithNext(out.groups, at)) return out;
    return TemplateDraft._(
      _regrouped(out.items, toggleLinkWithNext(out.groups, at)),
    );
  }

  TemplateDraft withSets(Object id, List<DraftSet> sets) {
    final at = indexOf(id);
    return at < 0 ? this : _with(at, DraftItem._(id, items[at].item, sets));
  }

  TemplateDraft removeSet(Object id, Object set) => withSets(id, [
    for (final i in items)
      if (i.id == id)
        for (final s in i.sets)
          if (s.id != set) s,
  ]);

  /// Brings back the set that [before] still had, unless the exercise is gone
  /// or full by now.
  TemplateDraft restoreSet(
    Object id,
    Object set, {
    required TemplateDraft before,
  }) {
    final at = indexOf(id);
    if (at < 0 || items[at].isFull) return this;
    if (items[at].sets.any((s) => s.id == set)) return this;
    final old = before.items[before.indexOf(id)].sets;
    final now = items[at].sets;
    final place = _placeOf(
      set,
      [for (final s in old) s.id],
      [for (final s in now) s.id],
    );
    return withSets(
      id,
      [...now]..insert(place, old.firstWhere((s) => s.id == set)),
    );
  }

  TemplateDraft _with(int at, DraftItem item) => TemplateDraft._([
    for (final (i, old) in items.indexed) i == at ? item : old,
  ]);

  /// Behind the closest of those that were in front of [id] in [old] and are
  /// still there [now].
  static int _placeOf(Object id, List<Object> old, List<Object> now) =>
      1 +
      old
          .takeWhile((o) => o != id)
          .map(now.indexOf)
          .lastWhere((i) => i >= 0, orElse: () => -1);

  /// [at], or the nearer edge of the superset it is in the middle of.
  static int _outside(List<int?> groups, int at) {
    if (!isLinkedWithNext(groups, at - 1)) return at;
    final run = supersetRun(groups, at)!;
    return at - run.start < run.end - at ? run.start : run.end;
  }

  static List<int?> _groupsOf(List<DraftItem> items) => [
    for (final i in items) i.item.supersetGroup,
  ];

  static List<DraftItem> _normalized(List<DraftItem> items) =>
      _regrouped(items, normalizeGroups(_groupsOf(items)));

  static List<DraftItem> _regrouped(List<DraftItem> items, List<int?> groups) =>
      [
        for (final (k, i) in items.indexed)
          i.item.supersetGroup == groups[k]
              ? i
              : DraftItem._(
                  i.id,
                  i.item.copyWith(supersetGroup: () => groups[k]),
                  i.sets,
                ),
      ];
}
