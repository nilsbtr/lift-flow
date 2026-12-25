import 'package:intl/intl.dart';

final _day = DateFormat('EEE, d MMM y');
final _weekday = DateFormat('EEE d MMM');
final _date = DateFormat('d MMM y');
final _short = DateFormat('d MMM');
final _month = DateFormat('MMMM y');
final _spoken = DateFormat('EEEE d MMMM');

/// "Thu, 24 Dec 2026", for a day that stands on its own.
String fmtDay(DateTime d) => _day.format(d);

/// "Thu 24 Dec".
String fmtWeekday(DateTime d) => _weekday.format(d);

/// "24 Dec 2026".
String fmtDate(DateTime d) => _date.format(d);

/// "24 Dec", where the year is clear.
String fmtShortDate(DateTime d) => _short.format(d);

/// "24 Dec", with the year unless it is the current one.
String fmtRecentDate(DateTime d, [DateTime? now]) =>
    d.year == (now ?? DateTime.now()).year ? fmtShortDate(d) : fmtDate(d);

/// "December 2026".
String fmtMonth(DateTime d) => _month.format(d);

/// "Thursday 24 December", for screen readers.
String fmtSpokenDay(DateTime d) => _spoken.format(d);

/// "Today", "Yesterday", "3 days ago", then the date.
String relativeDay(DateTime d, [DateTime? now]) {
  final n = now ?? DateTime.now();
  final today = DateTime(n.year, n.month, n.day);
  final day = DateTime(d.year, d.month, d.day);
  final diff = today.difference(day).inDays;
  if (diff <= 0) return 'Today';
  if (diff == 1) return 'Yesterday';
  if (diff < 7) return '$diff days ago';
  return fmtRecentDate(d, n);
}
