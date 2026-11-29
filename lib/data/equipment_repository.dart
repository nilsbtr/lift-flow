import 'package:drift/drift.dart';

import 'database.dart';
import 'exercise_repository.dart';

/// Equipment the user added.
class EquipmentRepository {
  EquipmentRepository(this._db);
  final AppDatabase _db;

  $CustomEquipmentsTable get _t => _db.customEquipments;

  /// By id, in name order.
  Future<Map<int, CustomEquipment>> all() async {
    final q = _db.select(_t)
      ..orderBy([
        (q) => OrderingTerm(expression: q.name.collate(Collate.noCase)),
      ]);
    return {for (final q in await q.get()) q.id: q};
  }

  /// Adds equipment, or changes [id]. A name that is taken, also by built-in
  /// equipment, throws [DuplicateNameException].
  Future<CustomEquipment> save({
    int? id,
    required String name,
    double? barWeightKg,
    double? stepKg,
  }) => _db.transaction(() async {
    final n = ExerciseRepository.normalizeName(name);
    if (n.isEmpty || n.length > 40) throw ArgumentError.value(name, 'name');
    final key = n.toLowerCase();
    final all = await _db.select(_t).get();
    if (Equipment.values.any((q) => q.label.toLowerCase() == key) ||
        all.any((q) => q.id != id && q.name.toLowerCase() == key)) {
      throw DuplicateNameException(n);
    }
    final row = CustomEquipmentsCompanion(
      name: Value(n),
      barWeightKg: Value(barWeightKg),
      stepKg: Value(barWeightKg == null ? stepKg : null),
    );
    if (id == null) return _db.into(_t).insertReturning(row);
    final updated = await (_db.update(
      _t,
    )..where((q) => q.id.equals(id))).writeReturning(row);
    return updated.single;
  });

  /// How many exercises use it, archived ones included.
  Future<int> usage(int id) => _db.exercises
      .count(where: (e) => e.customEquipmentId.equals(id))
      .getSingle();

  /// Exercises that use it stay, filed under [Equipment.other].
  Future<void> delete(int id) =>
      (_db.delete(_t)..where((q) => q.id.equals(id))).go();
}
