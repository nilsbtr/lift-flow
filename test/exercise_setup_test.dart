import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lift_flow/data/database.dart';
import 'package:lift_flow/domain/exercise_catalog.dart';
import 'package:lift_flow/domain/logged_sets.dart';
import 'package:lift_flow/features/gym/exercise_draft.dart';
import 'package:lift_flow/features/gym/exercise_setup.dart';
import 'package:lift_flow/widgets/body_map.dart';
import 'package:lift_flow/widgets/drawing.dart';

void main() {
  CustomEquipment own(int id, String name, {double? barKg}) =>
      CustomEquipment(id: id, name: name, barWeightKg: barKg);

  /// The answers of [d] that say what it is.
  List<String> chosen(List<SetupOption> options, ExerciseDraft d) => [
    for (final o in options)
      if (o.draft.sameAs(d, null)) o.title,
  ];

  test('every exercise of the catalogue has one answer to each question', () {
    for (final e in exerciseCatalog) {
      final d = ExerciseDraft.of(e);
      final how = d.howOptions(null);
      if (how.isNotEmpty) {
        expect(chosen(how, d), hasLength(1), reason: '${e.name}: how');
      }
      expect(chosen(d.countOptions, d), hasLength(1), reason: e.name);
      expect(d.withKit(d.kit).sameAs(d, null), isTrue, reason: e.name);
    }
  });

  test('no two answers make the same exercise', () {
    for (final kit in Kit.values) {
      final d = ExerciseDraft(
        group: kit == Kit.cardio ? MuscleGroup.other : MuscleGroup.core,
      ).withKit(kit, fresh: true);
      expect(d.kit, kit);
      final how = d.howOptions(null);
      for (final (i, a) in how.indexed) {
        for (final b in how.skip(i + 1)) {
          expect(
            a.draft.sameAs(b.draft, null),
            isFalse,
            reason: '${kit.label}: ${a.title}, ${b.title}',
          );
        }
        // Another answer doesn't change the equipment.
        expect(a.draft.kit, kit, reason: a.title);
      }
      expect(kit.asksHow && how.length < 2, isFalse, reason: kit.label);
    }
  });

  test('a weight of any kind stays one with a time or a distance', () {
    const any = ExerciseDraft(group: MuscleGroup.core);
    for (final d in [any, any.withKit(Kit.other)]) {
      expect(d.fitted(null).equipment, Equipment.other);
      for (final o in d.countOptions) {
        expect(o.draft.kit, Kit.other, reason: o.title);
        expect(o.draft.loadText(null).$1, 'Weight', reason: o.title);
      }
    }
  });

  test('the movement says which weight and which reps are entered', () {
    final d = const ExerciseDraft().withKit(Kit.dumbbell, fresh: true);
    ({bool pair, bool side}) of(String title) {
      final o = d.howOptions(null).singleWhere((o) => o.title == title);
      final f = o.draft.fitted(null);
      return (pair: f.perDumbbell, side: f.perSide);
    }

    expect(of('Both together'), (pair: true, side: false));
    expect(of('One side at a time'), (pair: false, side: true));
    expect(of('One in both hands'), (pair: false, side: false));
    expect(of('Two, one leg at a time'), (pair: true, side: true));
  });

  group('other equipment', () {
    ExerciseDraft? to(
      ExerciseDraft d,
      Kit kit, {
      LoggedSets logged = const LoggedSets(any: true),
    }) {
      final next = d.withKit(
        kit,
        allows: (x) =>
            logged.allowsType(d.type, x.type) &&
            logged.allowsMode(d.mode.forType(d.type), x.mode.forType(x.type)),
      );
      return next.kit == kit ? next : null;
    }

    const pushUp = ExerciseDraft(type: TrackingType.bodyweight);
    const plank = ExerciseDraft(
      type: TrackingType.duration,
      group: MuscleGroup.core,
    );

    test('is only offered when the logged sets keep their meaning', () {
      for (final d in [
        pushUp,
        const ExerciseDraft(type: TrackingType.reps),
        const ExerciseDraft(
          type: TrackingType.bodyweight,
          mode: LoadMode.added,
        ),
      ]) {
        final logged = LoggedSets(any: true, added: d.mode == LoadMode.added);
        for (final kit in [
          Kit.barbell,
          Kit.dumbbell,
          Kit.machine,
          Kit.plates,
          Kit.cable,
          Kit.other,
          Kit.cardio,
        ]) {
          expect(to(d, kit, logged: logged), isNull, reason: '$kit');
        }
      }
      expect(to(pushUp, Kit.band)?.type, TrackingType.reps);
      // Without sets everything goes.
      expect(
        to(pushUp, Kit.barbell, logged: const LoggedSets())?.type,
        TrackingType.weights,
      );
    });

    test('can be anything as long as nothing is logged', () {
      for (final e in exerciseCatalog) {
        for (final kit in Kit.values) {
          final d = to(ExerciseDraft.of(e), kit, logged: const LoggedSets());
          expect(d, isNotNull, reason: '${e.name}: ${kit.label}');
        }
      }
    });

    test('keeps help, weights on a band and the time of a hold', () {
      final pullUp = pushUp.copyWith(mode: LoadMode.assisted);
      const helped = LoggedSets(any: true, assisted: true);
      for (final kit in [Kit.machine, Kit.band]) {
        final d = to(pullUp, kit, logged: helped)!;
        expect((d.type, d.mode), (TrackingType.bodyweight, LoadMode.assisted));
      }
      final row = const ExerciseDraft().withKit(Kit.cable);
      final band = to(
        row,
        Kit.band,
        logged: const LoggedSets(any: true, added: true),
      );
      expect(band?.type, TrackingType.weights);
      for (final kit in [Kit.barbell, Kit.other]) {
        final d = to(plank, kit)!;
        expect((d.type, d.mode), (TrackingType.duration, LoadMode.added));
      }
    });

    test('a hold becomes cardio without losing its muscle', () {
      final d = to(plank, Kit.cardio)!;
      expect(d.group, MuscleGroup.other);
      expect(d.secondary, {MuscleGroup.core});
      expect((d.isPureCardio, d.shownMuscle), (true, MuscleGroup.core));
    });
  });

  group('a name', () {
    SetupGuess guess(String name, [Map<int, CustomEquipment> own = const {}]) =>
        SetupGuess.of(name, own);

    test('that says the equipment skips the question', () {
      final curl = guess('Cable curl');
      expect((curl.kit, curl.draft.kit), (true, Kit.cable));
      expect(guess('Dumbbell goblet squat').how, isTrue);
      // Both arms or one after the other.
      final press = guess('Dumbbell floor press');
      expect((press.kit, press.how), (true, false));
      // The name of a suggestion means what the suggestion does.
      expect(guess('Dumbbell bench press').how, isTrue);
      final rower = guess('Rowing machine');
      expect(
        (rower.kit, rower.how, rower.draft.kit),
        (true, true, Kit.machine),
      );
      final plates = guess('Plate-loaded hip thrust machine');
      expect((plates.kit, plates.draft.kit), (true, Kit.plates));
      expect(plates.draft.group, MuscleGroup.glutes);
      expect(guess('One-arm dumbbell row').how, isTrue);
    });

    test('without it only offers the usual one', () {
      final bench = guess('Bench press');
      expect((bench.kit, bench.likely), (false, Kit.barbell));
      expect(bench.draft.group, MuscleGroup.chest);
      // With that one, a pulldown leaves nothing open.
      final pulldown = guess('Wide lat pulldown');
      expect(
        (pulldown.kit, pulldown.likely, pulldown.how),
        (false, Kit.cable, true),
      );
      final unknown = guess('Zercher thing');
      expect(
        (unknown.kit, unknown.likely, unknown.draft.group),
        (false, null, null),
      );
    });

    test('knows body weight, cardio and help', () {
      expect(guess('Pull-up').draft.kit, Kit.bodyweight);
      expect(guess('Running').draft.kit, Kit.cardio);
      final band = guess('Banded pull-up').draft;
      expect((band.kit, band.mode), (Kit.band, LoadMode.assisted));
      final landmine = guess('Landmine press').draft;
      expect((landmine.kit, landmine.entry), (Kit.barbell, PlateEntry.oneEnd));
    });

    test('that leaves something open is asked about it', () {
      // A band helps with a pull-up and makes a push-up harder.
      final push = guess('Banded push-up');
      expect((push.kit, push.how, push.draft.kit), (true, false, Kit.band));
      final squat = guess('Bodyweight squat');
      expect((squat.kit, squat.how), (true, false));
      expect(squat.draft.kit, Kit.bodyweight);
      expect(squat.draft.group, MuscleGroup.quads);
      // Lunges alternate the legs and keep both dumbbells.
      final lunge = guess('Alternating dumbbell lunges').draft;
      expect((lunge.perDumbbell, lunge.perSide), (true, true));
      final curl = guess('Alternating dumbbell curl').draft;
      expect((curl.perDumbbell, curl.perSide), (false, true));
    });

    test('knows the user’s own equipment', () {
      final custom = {7: own(7, 'Trap bar', barKg: 25), 8: own(8, 'Sandbag')};
      final g = guess('Trap bar deadlift', custom);
      expect((g.kit, g.draft.customId), (true, 7));
      expect(g.draft.loadDrawing(custom[7]), AppDrawing.trapBar);
      expect(guess('Bag work', custom).draft.customId, null);
    });
  });

  test('every drawing has a file and every file is used', () {
    final files = {
      for (final f in Directory('assets/drawings').listSync())
        f.path.replaceAll(r'\', '/'),
    };
    expect({for (final d in AppDrawing.values) d.asset}, files);
  });

  test('a tap on the body finds the muscle, also right beside it', () {
    // Points of the picture: the front on the left, the back on the right.
    final at = {
      const Offset(42, 48): MuscleGroup.chest,
      const Offset(58, 48): MuscleGroup.chest,
      const Offset(50, 80): MuscleGroup.core,
      const Offset(66, 125): MuscleGroup.quads,
      const Offset(23, 65): MuscleGroup.biceps,
      const Offset(148, 60): MuscleGroup.back,
      const Offset(140, 112): MuscleGroup.glutes,
      const Offset(163, 170): MuscleGroup.calves,
    };
    expect({for (final p in at.keys) p: BodyMap.muscleAt(p)}, at);
    expect(BodyMap.muscleAt(const Offset(4, 200)), null);
  });
}
