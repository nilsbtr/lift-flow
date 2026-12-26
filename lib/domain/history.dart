import 'dart:math' as math;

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

/// The end once a workout from [start] to [end] starts at [moved]: the same
/// if it is still later. Otherwise the workout keeps its length, up to [now].
DateTime endAfterStart(
  DateTime start,
  DateTime end,
  DateTime moved,
  DateTime now,
) {
  if (end.isAfter(moved)) return end;
  final shifted = moved.add(end.difference(start));
  return shifted.isAfter(now) && now.isAfter(moved) ? now : shifted;
}

/// The times suggested for a workout logged later: the hour before [now]’s
/// time, all of it on [day]. Right after midnight, today has less of it.
({DateTime start, DateTime end}) pastWorkoutTimes(DateTime day, DateTime now) {
  final minute = math.max(0, now.hour * 60 + now.minute - 60);
  final start = DateTime(day.year, day.month, day.day, 0, minute);
  final end = start.add(const Duration(hours: 1));
  if (!end.isAfter(now)) return (start: start, end: end);
  // A workout needs a length, so one logged at midnight ends a minute later.
  final least = start.add(const Duration(minutes: 1));
  return (start: start, end: now.isBefore(least) ? least : now);
}

/// Why [start] and [end] can't be saved, or null when they can.
String? workoutTimesError(DateTime start, DateTime end, DateTime now) {
  if (start.isAfter(now) || end.isAfter(now)) return 'That’s in the future.';
  if (!end.isAfter(start)) return 'End must be after start.';
  return null;
}
