import 'package:flutter_test/flutter_test.dart';
import 'package:lift_flow/data/database.dart';
import 'package:lift_flow/data/template_repository.dart';
import 'package:lift_flow/domain/set_plan.dart';
import 'package:lift_flow/features/gym/template_draft.dart';

void main() {
  /// "A X (B C)" has B and C in a superset.
  TemplateDraft draft(String text) {
    var group = 0;
    int? open;
    return TemplateDraft([
      for (final c in text.split(''))
        if (c == '(')
          ...() {
            open = ++group;
            return const <TemplateItem>[];
          }()
        else if (c == ')')
          ...() {
            open = null;
            return const <TemplateItem>[];
          }()
        else if (c != ' ')
          _item(c, group: open),
    ]);
  }

  String show(TemplateDraft d) {
    final out = StringBuffer();
    for (final (i, item) in d.items.indexed) {
      final g = d.groups[i];
      if (g != null && (i == 0 || d.groups[i - 1] != g)) out.write('(');
      out.write(item.item.exercise.name);
      if (g != null && (i + 1 == d.items.length || d.groups[i + 1] != g)) {
        out.write(')');
      }
    }
    return out.toString();
  }

  Object id(TemplateDraft d, String name) =>
      d.items.firstWhere((i) => i.item.exercise.name == name).id;

  test('undo leaves neighbors apart that were split since', () {
    final before = draft('(AXB)C');
    final x = id(before, 'X');
    final removed = before.remove(x);
    final a = removed.items.first;
    final split = removed.withOptions(a.id, a.item, link: false);
    expect(show(split), 'ABC');
    expect(show(split.restore(x, before: before)), 'AXBC');
  });

  test('undo puts an exercise back where it was', () {
    for (final (all, gone) in [
      ('AXB', 'X'),
      ('XAB', 'X'),
      ('ABX', 'X'),
      ('A(XB)C', 'X'),
      ('A(BX)C', 'X'),
      ('(AXB)C', 'X'),
      ('(AB)X(CD)', 'X'),
    ]) {
      final before = draft(all);
      final x = id(before, gone);
      final after = before.remove(x);
      expect(show(after), isNot(contains(gone)));
      expect(show(after.restore(x, before: before)), all);
    }
  });

  test('undo finds its place in a list that was reordered', () {
    final before = draft('AX(BC)');
    final x = id(before, 'X');
    // Behind A again, not between B and C.
    var now = before.remove(x).move(0, 2);
    expect(show(now), '(BC)A');
    expect(show(now.restore(x, before: before)), '(BC)AX');

    // A is in the middle of a superset by now, which X doesn’t join.
    final solo = draft('AXBC');
    now = solo.remove(id(solo, 'X'));
    now = now.withOptions(id(now, 'A'), now.items[0].item, link: true);
    now = now.withOptions(id(now, 'B'), now.items[1].item, link: true);
    expect(show(now), '(ABC)');
    expect(show(now.restore(id(solo, 'X'), before: solo)), 'X(ABC)');

    // It follows its partner.
    final pair = draft('(XB)CD');
    now = pair.remove(id(pair, 'X')).move(0, 2);
    expect(show(now), 'CDB');
    expect(show(now.restore(id(pair, 'X'), before: pair)), 'CD(XB)');
  });

  test('undo leaves the other supersets as they are by now', () {
    final before = draft('XABCD');
    var now = before.remove(id(before, 'X'));
    now = now.withOptions(id(now, 'C'), now.items[2].item, link: true);
    expect(show(now.restore(id(before, 'X'), before: before)), 'XAB(CD)');
    expect(
      show(before.restore(id(before, 'X'), before: before)),
      'XABCD',
      reason: 'still there',
    );
  });

  test('options replace the rest and link or split', () {
    var d = draft('ABC');
    final a = id(d, 'A');
    d = d.withOptions(
      a,
      d.items[0].item.copyWith(restSeconds: () => 45),
      link: true,
    );
    expect(show(d), '(AB)C');
    expect(d.result.first.restSeconds, 45);
    d = d.withOptions(a, d.items[0].item, link: false);
    expect(show(d), 'ABC');
  });

  test('a set keeps its identity when a twin is brought back', () {
    final before = draft('A');
    final a = id(before, 'A');
    final ids = [for (final s in before.items[0].sets) s.id];
    expect(ids.toSet(), hasLength(3));
    for (final set in ids) {
      final after = before.removeSet(a, set);
      expect(after.items[0].sets, hasLength(2));
      expect(after.result[0].sets, hasLength(2));
      final back = after.restoreSet(a, set, before: before);
      expect([for (final s in back.items[0].sets) s.id], ids);
    }
  });

  test('a set doesn’t come back into a full or removed exercise', () {
    final before = draft('AB');
    final a = id(before, 'A');
    final set = before.items[0].sets.first.id;
    final after = before.removeSet(a, set);
    final full = after.withSets(a, [
      for (var i = 0; i < kMaxPlannedSets; i++) DraftSet(const SetPlan()),
    ]);
    expect(full.items[0].isFull, isTrue);
    expect(full.restoreSet(a, set, before: before), same(full));
    final gone = after.remove(a);
    expect(gone.restoreSet(a, set, before: before), same(gone));
  });
}

TemplateItem _item(String name, {int? group}) => TemplateItem.uniform(
  exercise: Exercise(
    id: name.codeUnitAt(0),
    name: name,
    muscleGroup: MuscleGroup.chest,
    trackingType: TrackingType.weights,
    loadMode: LoadMode.none,
    equipment: Equipment.barbell,
    perSide: false,
    perDumbbell: false,
    secondaryMuscles: const [],
    takesPlates: false,
    plateEntry: PlateEntry.total,
    isArchived: false,
    createdAt: DateTime(2026),
  ),
  supersetGroup: group,
);
