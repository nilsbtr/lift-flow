import 'package:flutter_test/flutter_test.dart';
import 'package:lift_flow/data/database.dart';
import 'package:lift_flow/domain/exercise_catalog.dart';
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

  test('dumbbells start out as a pair, and logged weights keep theirs', () {
    final pair = const ExerciseDraft().withEquipment(Equipment.dumbbell);
    expect(pair.perDumbbell, isTrue);
    expect(pair.withEquipment(Equipment.cable).perDumbbell, isFalse);
    // Choosing what is chosen already changes nothing.
    final one = pair.copyWith(pair: false);
    expect(one.withEquipment(Equipment.dumbbell), one);
    // A wrong tap can be taken back.
    ExerciseDraft detour(ExerciseDraft d) => d
        .withEquipment(Equipment.barbell, hasWeights: true)
        .withEquipment(Equipment.dumbbell, hasWeights: true);
    expect(detour(one).perDumbbell, isFalse);
    expect(detour(pair).perDumbbell, isTrue);
    // With logged weights only equipment that is never a pair does.
    ExerciseDraft logged(ExerciseDraft d, Equipment q) =>
        d.withEquipment(q, hasWeights: true);
    expect(logged(pair, Equipment.kettlebell).perDumbbell, isTrue);
    expect(logged(pair, Equipment.barbell).perDumbbell, isFalse);
    expect(logged(one, Equipment.cable).perDumbbell, isFalse);
    const machine = ExerciseDraft(equipment: Equipment.machine);
    expect(logged(machine, Equipment.dumbbell).perDumbbell, isFalse);
  });

  test('a pair needs a weight to enter', () {
    ExerciseDraft pair(TrackingType type, LoadMode mode) => ExerciseDraft(
      type: type,
      mode: mode,
      equipment: Equipment.dumbbell,
      pair: true,
    ).fitted(null);
    const body = TrackingType.bodyweight;
    const distance = TrackingType.distance;
    expect(pair(TrackingType.weights, LoadMode.none).perDumbbell, isTrue);
    expect(pair(body, LoadMode.added).perDumbbell, isTrue);
    expect(pair(distance, LoadMode.added).perDumbbell, isTrue);
    expect(pair(body, LoadMode.none).perDumbbell, isFalse);
    expect(pair(body, LoadMode.assisted).perDumbbell, isFalse);
    expect(pair(distance, LoadMode.assisted).perDumbbell, isFalse);
    expect(pair(TrackingType.reps, LoadMode.added).perDumbbell, isFalse);
  });

  test('distances go by the load unless the exercise says otherwise', () {
    const run = ExerciseDraft(type: TrackingType.distance);
    final carry = run.copyWith(mode: LoadMode.added);
    DistanceUnit kg(ExerciseDraft d) => d.distanceIn(WeightUnit.kg);
    expect((kg(run), kg(carry)), (DistanceUnit.km, DistanceUnit.m));
    final swim = run.copyWith(distanceUnit: () => DistanceUnit.m);
    expect(kg(swim), DistanceUnit.m);
    expect(swim.usualDistance(WeightUnit.lb), DistanceUnit.mi);
    expect(swim.copyWith(distanceUnit: () => null), run);
    expect(
      swim.copyWith(type: TrackingType.duration).fitted(null).distanceUnit,
      isNull,
    );
  });

  test('weights of one side stay so without their equipment', () {
    final sled = exerciseCatalog.first.copyWith(
      equipment: Equipment.other,
      plateEntry: PlateEntry.oneSide,
    );
    // It was deleted, or takes no plates any more.
    final draft = ExerciseDraft.of(sled);
    expect(draft.loadsPlates(null), isFalse);
    expect(draft.asksEntry(null), isTrue);
    expect(draft.fitted(null).entry, PlateEntry.oneSide);
    expect(
      draft.withEquipment(Equipment.cable).fitted(null).entry,
      PlateEntry.total,
    );
    // Only for that equipment: a sandbag has no sides.
    final sandbag = draft.withEquipment(Equipment.other, customId: 9);
    expect(sandbag.asksEntry(null), isFalse);
    expect(sandbag.withEquipment(Equipment.other).asksEntry(null), isTrue);
    final total = ExerciseDraft.of(sled.copyWith(plateEntry: PlateEntry.total));
    expect(total.asksEntry(null), isFalse);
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

  group('a name', () {
    ExerciseDraft of(String name, [Map<int, CustomEquipment> own = const {}]) =>
        ExerciseDraft.fromName(name, own).fitted(null);

    test('of the catalogue means what the catalogue does', () {
      for (final e in exerciseCatalog) {
        expect(of(e.name), ExerciseDraft.of(e).fitted(null), reason: e.name);
      }
    });

    test('that says nothing leaves the form as it is', () {
      for (final n in ['', 'Zercher thing', 'My finisher']) {
        expect(ExerciseDraft.fromName(n, const {}), const ExerciseDraft());
      }
    });

    test('is done with the equipment it mentions', () {
      final press = of('Dumbbell floor press');
      expect(
        (press.group, press.equipment, press.perDumbbell),
        (MuscleGroup.chest, Equipment.dumbbell, true),
      );
      // A row with both hands needn’t go one arm at a time, a lunge does.
      final row = of('Kettlebell bent row');
      expect((row.equipment, row.perSide), (Equipment.kettlebell, false));
      final lunge = of('Barbell lunge');
      expect((lunge.equipment, lunge.perSide), (Equipment.barbell, true));
      final squat = of('Bodyweight squat');
      expect(
        (squat.type, squat.equipment, squat.group),
        (TrackingType.bodyweight, Equipment.none, MuscleGroup.quads),
      );
      final plates = of('Plate-loaded leg curl');
      expect((plates.equipment, plates.takesPlates), (Equipment.machine, true));
      final landmine = of('Landmine row');
      expect(
        (landmine.equipment, landmine.entry),
        (Equipment.barbell, PlateEntry.oneEnd),
      );
      final carry = of('Kettlebell carry');
      expect((carry.type, carry.mode), (TrackingType.distance, LoadMode.added));
    });

    test('says what a band does', () {
      final push = of('Banded push-up');
      expect((push.type, push.equipment), (TrackingType.reps, Equipment.band));
      final pull = of('Band-assisted pull-up');
      expect(
        (pull.type, pull.mode, pull.equipment),
        (TrackingType.bodyweight, LoadMode.assisted, Equipment.band),
      );
      expect(of('Banded pull-up').mode, LoadMode.assisted);
      expect(of('Band Pallof press').perSide, isTrue);
    });

    test('can add a weight, help or a side', () {
      expect(of('Weighted push-up').mode, LoadMode.added);
      expect(of('Weighted plank').mode, LoadMode.added);
      expect(of('Weighted crunch').type, TrackingType.weights);
      expect(of('Assisted chin-up').mode, LoadMode.assisted);
      final curl = of('Alternating dumbbell curl');
      expect((curl.perDumbbell, curl.perSide), (false, true));
      expect(of('Single-leg RDL').perSide, isTrue);
    });

    test('finds the user’s own equipment', () {
      const own = {
        7: CustomEquipment(id: 7, name: 'Trap bar', barWeightKg: 25),
        8: CustomEquipment(id: 8, name: 'Bag'),
      };
      final d = ExerciseDraft.fromName('Trap bar deadlift', own);
      expect(
        (d.equipment, d.customId, d.group),
        (Equipment.other, 7, MuscleGroup.back),
      );
      expect(ExerciseDraft.fromName('Baggy squat', own).customId, isNull);
      // Only a bar is sure to be a weight.
      final row = ExerciseDraft.fromName('Bag rowing machine', own);
      expect(
        (row.customId, row.type, row.mode, row.distanceUnit),
        (8, TrackingType.distance, LoadMode.none, DistanceUnit.m),
      );
      final hold = ExerciseDraft.fromName('Trap bar plank', own);
      expect((hold.customId, hold.mode), (7, LoadMode.added));
    });
  });
}
