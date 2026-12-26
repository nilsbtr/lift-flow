import 'package:flutter_test/flutter_test.dart';
import 'package:lift_flow/data/database.dart';
import 'package:lift_flow/features/gym/exercise_draft.dart';

void main() {
  test('the main muscle is never one of the others', () {
    const draft = ExerciseDraft(
      group: MuscleGroup.chest,
      secondary: {MuscleGroup.triceps, MuscleGroup.shoulders},
    );
    final moved = draft.copyWith(group: MuscleGroup.triceps);
    expect(moved.secondary, {MuscleGroup.shoulders});
    expect(draft.secondarySorted, [MuscleGroup.shoulders, MuscleGroup.triceps]);
  });

  test('two drafts with the same values are equal', () {
    const a = ExerciseDraft(
      secondary: {MuscleGroup.biceps, MuscleGroup.forearms},
    );
    const b = ExerciseDraft(
      secondary: {MuscleGroup.forearms, MuscleGroup.biceps},
    );
    expect(a, b);
    expect(a.hashCode, b.hashCode);
    expect(a, isNot(b.copyWith(perSide: true)));
  });

  test('dumbbells are asked about only with dumbbells', () {
    final draft = const ExerciseDraft()
        .withEquipment(Equipment.dumbbell)
        .copyWith(perDumbbell: true);
    expect(draft.withEquipment(Equipment.cable).perDumbbell, isFalse);
  });

  test('fitting drops what the type and the equipment don’t offer', () {
    const bar = ExerciseDraft(
      equipment: Equipment.barbell,
      entry: PlateEntry.oneSide,
      perSide: true,
    );
    expect(bar.loadsPlates(null), isTrue);
    expect(bar.fitted(null).entry, PlateEntry.oneSide);
    // No plates to enter on a cable.
    expect(
      bar.withEquipment(Equipment.cable).fitted(null).entry,
      PlateEntry.total,
    );
    expect(
      bar.copyWith(type: TrackingType.distance).fitted(null).perSide,
      isFalse,
    );
    // Deleted while the editor was open.
    expect(
      bar.withEquipment(Equipment.other, customId: 3).fitted(null).customId,
      isNull,
    );
  });

  test('a machine takes plates only when it is said so', () {
    const machine = ExerciseDraft(equipment: Equipment.machine);
    expect(machine.loadsPlates(null), isFalse);
    expect(machine.copyWith(takesPlates: true).loadsPlates(null), isTrue);
    expect(
      machine
          .copyWith(takesPlates: true, type: TrackingType.duration)
          .loadsPlates(null),
      isFalse,
    );
  });
}
