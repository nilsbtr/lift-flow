import 'package:intl/intl.dart';

final _day = DateFormat('EEE, d MMM y');
final _typed = DateFormat('dd/MM/y');
final _dayOfYear = DateFormat('EEE, d MMM');
final _date = DateFormat('d MMM y');
final _short = DateFormat('d MMM');
final _month = DateFormat('MMMM y');
final _spoken = DateFormat('EEEE d MMMM');
final _spokenYear = DateFormat('EEEE d MMMM y');
final _weekdayName = DateFormat('EEE');
final _monthName = DateFormat('MMM');
final _monthYear = DateFormat('MMM yy');

/// "Thu, 24 Dec 2026", for a day that stands on its own.
String fmtDay(DateTime d) => _day.format(d);

/// "Thu, 24 Dec", with the year unless it is the current one.
String fmtRecentDay(DateTime d, [DateTime? now]) =>
    d.year == (now ?? DateTime.now()).year ? _dayOfYear.format(d) : fmtDay(d);

/// "24/12/2026", to type in a date picker.
String fmtTypedDate(DateTime d) => _typed.format(d);

/// The day of a typed "24/12/2026", or null.
DateTime? parseTypedDate(String text) => _typed.tryParseStrict(text.trim());

/// "24 Dec 2026".
String fmtDate(DateTime d) => _date.format(d);

/// "24 Dec", where the year is clear.
String fmtShortDate(DateTime d) => _short.format(d);

/// "24 Dec", with the year unless it is the current one.
String fmtRecentDate(DateTime d, [DateTime? now]) =>
    d.year == (now ?? DateTime.now()).year ? fmtShortDate(d) : fmtDate(d);

/// "December 2026".
String fmtMonth(DateTime d) => _month.format(d);

/// "Thu".
String fmtWeekdayName(DateTime d) => _weekdayName.format(d);

/// "Dec".
String fmtMonthName(DateTime d) => _monthName.format(d);

/// "24 Dec" on the axis of a chart, or "Dec 26" for a range of over a year.
String fmtAxisDate(DateTime d, {required bool years}) =>
    (years ? _monthYear : _short).format(d);

/// "T" for [weekday], [DateTime.monday] … [DateTime.sunday].
String weekdayLetter(int weekday) => 'MTWTFSS'[weekday - 1];

/// "Thursday 24 December", with the year unless it is the current one, for
/// screen readers.
String fmtSpokenDay(DateTime d, [DateTime? now]) =>
    (d.year == (now ?? DateTime.now()).year ? _spoken : _spokenYear).format(d);

/// Whole calendar days from [a] to [b], safe across DST changes.
int daysBetween(DateTime a, DateTime b) => DateTime.utc(
  b.year,
  b.month,
  b.day,
).difference(DateTime.utc(a.year, a.month, a.day)).inDays;

/// "Today", "Yesterday", "3 days ago", then the date.
String relativeDay(DateTime d, [DateTime? now]) {
  final n = now ?? DateTime.now();
  final diff = daysBetween(d, n);
  if (diff <= 0) return 'Today';
  if (diff == 1) return 'Yesterday';
  if (diff < 7) return '$diff days ago';
  return fmtRecentDate(d, n);
}
