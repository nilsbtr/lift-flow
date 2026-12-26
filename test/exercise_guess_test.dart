import 'package:flutter_test/flutter_test.dart';
import 'package:lift_flow/data/database.dart';
import 'package:lift_flow/domain/exercise_catalog.dart';
import 'package:lift_flow/domain/exercise_guess.dart';

void main() {
  String? like(String name) => guessExercise(name).like?.name;

  test('a name leads to the exercise it is a kind of', () {
    const names = {
      'Paused bench press': 'Bench press',
      'Incline bench': 'Bench press',
      'Wide-grip pull-ups': 'Pull-up',
      'Pushups': 'Push-up',
      'Zercher squat': 'Back squat',
      'Walking lunges': 'Dumbbell lunge',
      'Rear foot split squat': 'Bulgarian split squat',
      'Leg press calf raise': 'Standing calf raise',
      'Bench dip': 'Dip',
      'Chest-supported row': 'Barbell row',
      'Dumbbell seal row': 'Dumbbell row',
      'Upright row': 'Lateral raise',
      'Close-grip lat pull down': 'Lat pulldown',
      'Single-arm cable lateral raise': 'Cable lateral raise',
      'Trap bar deadlift': 'Deadlift',
      'Copenhagen side plank': 'Side plank',
      'Trap bar carry': 'Farmer’s carry',
      'Morning run': 'Running',
      'Stairs': 'Stair climber',
      'Battle ropes': 'Stair climber',
      'Kurzhantelbankdrücken': 'Dumbbell bench press',
      'Kniebeugen': 'Back squat',
      'Klimmzüge': 'Pull-up',
      'Beinbeuger liegend': 'Lying leg curl',
      'Bankdrücken': 'Bench press',
      'Schrägbankdrücken': 'Incline bench press',
    };
    expect({for (final n in names.keys) n: like(n)}, names);
  });

  test('a name that says nothing stays open', () {
    for (final n in ['', 'Zercher thing', 'Crunchy', 'My finisher', 'Press']) {
      expect(like(n), isNull, reason: n);
    }
    expect(guessExercise('Old blue thing').isEmpty, isTrue);
    expect(guessExercise('Plate-loaded thing').isEmpty, isFalse);
  });

  test('every exercise of the catalogue finds itself', () {
    for (final e in exerciseCatalog) {
      final found = guessExercise(e.name);
      expect((found.like?.name, found.exact), (e.name, true));
    }
  });

  test('equipment, sides and extra weight are only read from their words', () {
    expect(guessExercise('Cable curl').equipment, Equipment.cable);
    expect(guessExercise('DB press').equipment, Equipment.dumbbell);
    expect(guessExercise('SZ Curls').equipment, Equipment.szBar);
    expect(
      guessExercise('Bankdrücken Langhantel').equipment,
      Equipment.barbell,
    );
    expect(guessExercise('Bench press').equipment, isNull);

    expect(guessExercise('One-arm row').oneArm, isTrue);
    expect(guessExercise('Alternating curl').oneArm, isTrue);
    expect(guessExercise('Single-leg RDL').oneLeg, isTrue);
    expect(guessExercise('Single-leg RDL').oneArm, isFalse);
    expect(guessExercise('Einarmiges Rudern').oneArm, isTrue);
    expect(guessExercise('One more set').oneSide, isFalse);

    expect(guessExercise('Weighted dip').mode, LoadMode.added);
    expect(guessExercise('Band-assisted pull-up').mode, LoadMode.assisted);
    expect(guessExercise('Landmine row').oneEnd, isTrue);
    expect(guessExercise('Row machine loaded with plates').plateLoaded, isTrue);
    expect(guessExercise('Plate raise').plateLoaded, isFalse);
    expect(guessExercise('bench-press').exact, isTrue);
    expect(guessExercise('Spoto bench press').exact, isFalse);
  });
}
