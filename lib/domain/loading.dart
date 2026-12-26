import 'dart:math' as math;

import '../data/enums.dart';
import 'units.dart';

const double _eps = 1e-6;

const _kgPlates = [25.0, 20.0, 15.0, 10.0, 5.0, 2.5, 1.25];
const _lbPlates = [45.0, 35.0, 25.0, 10.0, 5.0, 2.5];
const _kgChoices = [
  25.0,
  20.0,
  15.0,
  10.0,
  5.0,
  2.5,
  2.0,
  1.25,
  1.0,
  0.5,
  0.25,
];
const _lbChoices = [55.0, 45.0, 35.0, 25.0, 15.0, 10.0, 5.0, 2.5, 1.25, 1.0];

List<double> _toKg(List<double> values, WeightUnit unit) => [
  for (final v in values) unitToKg(v, unit),
];

/// Bar used when none is set: 20 kg or 45 lb.
double defaultBarKg(WeightUnit unit) =>
    unitToKg(unit == WeightUnit.kg ? 20 : 45, unit);

/// EZ bar used when none is set: 10 kg or 25 lb.
double defaultSzBarKg(WeightUnit unit) =>
    unitToKg(unit == WeightUnit.kg ? 10 : 25, unit);

/// The bar weight in kg: the stored one, or the default for [unit].
double barWeightKg(double? stored, WeightUnit unit) =>
    stored ?? defaultBarKg(unit);

/// Plates used when none are set, in kg, heaviest first.
List<double> defaultPlatesKg(WeightUnit unit) =>
    _toKg(unit == WeightUnit.kg ? _kgPlates : _lbPlates, unit);

/// Plate sizes a picker offers in [unit], in kg, heaviest first.
List<double> plateChoicesKg(WeightUnit unit) =>
    _toKg(unit == WeightUnit.kg ? _kgChoices : _lbChoices, unit);

/// The smallest plate, a little under 0.1 lb. Anything less would take
/// thousands of them.
const double kMinPlateKg = 0.045;

/// Reads `AppSettings.plates` (comma-separated kg), heaviest first. Null is
/// the default set for [unit].
List<double> parsePlates(String? stored, WeightUnit unit) {
  if (stored == null) return defaultPlatesKg(unit);
  final plates = <double>{
    for (final p in stored.split(','))
      if (double.tryParse(p.trim()) case final v? when v >= kMinPlateKg && v.isFinite)
        v,
  }.toList()..sort((a, b) => b.compareTo(a));
  return plates;
}

String encodePlates(Iterable<double> platesKg) =>
    (platesKg.toSet().toList()..sort((a, b) => b.compareTo(a))).join(',');

class PlateLoad {
  const PlateLoad(this.perSide, this.remainderKg);

  /// Plates for one side in kg, heaviest first.
  final List<double> perSide;

  /// What the plates can't make up, in the weight that was asked for (both
  /// sides together for a total). Negative when that is below the bar.
  final double remainderKg;
}

/// Plates per side for [totalKg] on a [barKg] bar, taking the heaviest of
/// [plates] first. Each size can be used any number of times. [sides] is how
/// many sides share the weight.
PlateLoad platesFor(
  double totalKg, {
  required double barKg,
  required List<double> plates,
  int sides = 2,
}) {
  var side = (totalKg - barKg) / sides;
  if (side < -_eps) return PlateLoad(const [], totalKg - barKg);
  final used = <double>[];
  for (final p in [...plates]..sort((a, b) => b.compareTo(a))) {
    if (p < kMinPlateKg) continue;
    while (side >= p - _eps) {
      used.add(p);
      side -= p;
    }
  }
  return PlateLoad(used, side < _eps ? 0 : side * sides);
}

extension PlateEntryLoad on PlateEntry {
  /// How many sides are loaded with the entered weight.
  int get sides => this == PlateEntry.oneSide ? 2 : 1;

  /// The weight of the loaded bar for an entered one, and the other way round.
  double toTotal(double kg, double barKg) =>
      this == PlateEntry.total ? kg : barKg + kg * sides;
  double fromTotal(double kg, double barKg) =>
      this == PlateEntry.total ? kg : (kg - barKg) / sides;
}

/// A bar, the plate sizes to load it with in kg, and how its load is entered.
class BarSetup {
  const BarSetup(
    this.barKg,
    this.plates, {
    this.entry = PlateEntry.total,
    this.curved = false,
  });

  /// From `AppSettings.barWeightKg` and `plates`, with the defaults of [unit].
  BarSetup.of(double? barKg, String? plates, WeightUnit unit)
    : barKg = barWeightKg(barKg, unit),
      plates = parsePlates(plates, unit),
      entry = PlateEntry.total,
      curved = false;

  final double barKg;
  final List<double> plates;

  final PlateEntry entry;

  /// Whether the bar is an EZ bar.
  final bool curved;

  bool get oneEnd => entry == PlateEntry.oneEnd;

  /// The plates for a load entered as [entry] says.
  PlateLoad load(double kg) => entry == PlateEntry.total
      ? platesFor(kg, barKg: barKg, plates: plates)
      : platesFor(kg, barKg: 0, plates: plates, sides: 1);

  /// [load] as text.
  String describe(double kg, WeightUnit unit) =>
      fmtPlates(load(kg), unit, hasBar: barKg > 0);
}

/// "2 × 20 · 5 · 2.5" in [unit], with a note on what can't be loaded. Without
/// a bar ([hasBar]) there is nothing to call empty.
String fmtPlates(PlateLoad load, WeightUnit unit, {bool hasBar = true}) {
  if (load.remainderKg < 0) return 'Lighter than the bar';
  final parts = <String>[];
  for (var i = 0; i < load.perSide.length;) {
    var n = 1;
    while (i + n < load.perSide.length &&
        load.perSide[i + n] == load.perSide[i]) {
      n++;
    }
    final w = fmtWeight(load.perSide[i], unit);
    parts.add(n == 1 ? w : '$n $kTimes $w');
    i += n;
  }
  if (parts.isEmpty) parts.add(hasBar ? 'Empty bar' : 'No plates');
  if (load.remainderKg > 0) {
    parts.add('${fmtWeight(load.remainderKg, unit)} ${unit.label} left over');
  }
  return parts.join(' · ');
}

/// Smallest step a load on [equipment] can go up by, in kg: a pair of the
/// lightest of [plates] on a bar (one of them where [entry] counts one side),
/// otherwise a usual step for [unit].
double loadStep(
  Equipment equipment,
  WeightUnit unit,
  List<double> plates, [
  PlateEntry entry = PlateEntry.total,
]) {
  final kg = unit == WeightUnit.kg;
  return switch (equipment) {
    _ when equipment.isBar && plates.isNotEmpty =>
      (entry == PlateEntry.total ? 2 : 1) * plates.reduce(math.min),
    Equipment.kettlebell => unitToKg(kg ? 4 : 5, unit),
    _ => unitToKg(kg ? 2.5 : 5, unit),
  };
}

/// [kg] rounded to the nearest load that [step]s reach from [base] (the bar),
/// never below it.
double roundLoad(double kg, double step, {double base = 0}) {
  if (step <= 0) return math.max(kg, base);
  return base + math.max(0, ((kg - base) / step).round()) * step;
}

const _ramp = [(0.5, 5), (0.7, 3), (0.85, 2)];

/// Warm-up ramp to [workKg]: the empty bar when [barKg] is given, then 50 %,
/// 70 % and 85 %, rounded to [step]. Steps that round to the load before them
/// or reach the working weight are left out.
List<({double loadKg, int reps})> warmupSets(
  double workKg, {
  required double step,
  double? barKg,
}) {
  final out = <({double loadKg, int reps})>[];
  if (barKg != null && barKg > 0 && barKg < workKg - _eps) {
    out.add((loadKg: barKg, reps: 10));
  }
  for (final (share, reps) in _ramp) {
    final kg = roundLoad(workKg * share, step, base: barKg ?? 0);
    final last = out.isEmpty ? 0.0 : out.last.loadKg;
    if (kg > last + _eps && kg < workKg - _eps) {
      out.add((loadKg: kg, reps: reps));
    }
  }
  return out;
}
