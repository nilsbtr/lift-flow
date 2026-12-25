import '../data/database.dart';

// ------------------------------------------------------------ filtering

/// History narrowed by name, template and exercise. [exerciseWorkoutIds] are
/// the workouts that include the chosen exercise; null matches everything.
List<Workout> filterHistory(
  Iterable<Workout> workouts, {
  String query = '',
  int? templateId,
  Set<int>? exerciseWorkoutIds,
}) {
  final q = query.trim().toLowerCase();
  return [
    for (final w in workouts)
      if ((q.isEmpty || w.name.toLowerCase().contains(q)) &&
          (templateId == null || w.templateId == templateId) &&
          (exerciseWorkoutIds == null || exerciseWorkoutIds.contains(w.id)))
        w,
  ];
}

// ------------------------------------------------------------ start and end

/// The end time picked on the clock: on the day of [start], or the day after
/// when it falls before it and that gives a plausible session (up to 12 h).
DateTime endAtClock(DateTime start, int hour, int minute) {
  final sameDay = DateTime(start.year, start.month, start.day, hour, minute);
  if (sameDay.isAfter(start)) return sameDay;
  final nextDay = DateTime(
    start.year,
    start.month,
    start.day + 1,
    hour,
    minute,
  );
  return nextDay.difference(start) <= const Duration(hours: 12)
      ? nextDay
      : sameDay;
}

/// How long a past workout is until its times are set.
const kPastWorkoutLength = Duration(hours: 1);

/// The start suggested for a workout logged later: on [day] at the time of
/// [now], early enough to be over.
DateTime pastWorkoutStart(DateTime day, DateTime now) {
  final latest = now.subtract(kPastWorkoutLength);
  final start = DateTime(
    day.year,
    day.month,
    day.day,
    latest.hour,
    latest.minute,
  );
  return start.isAfter(latest) ? latest : start;
}

/// Why [start] and [end] can't be saved, or null when they can.
String? workoutTimesError(DateTime start, DateTime end, DateTime now) {
  if (start.isAfter(now) || end.isAfter(now)) return 'That’s in the future.';
  if (!end.isAfter(start)) return 'End must be after start.';
  return null;
}
