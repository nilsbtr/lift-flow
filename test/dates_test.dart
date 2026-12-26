import 'package:flutter_test/flutter_test.dart';
import 'package:lift_flow/domain/dates.dart';
import 'package:lift_flow/domain/units.dart';

void main() {
  final day = DateTime(2026, 12, 24);

  test('a typed date has the day first', () {
    expect(parseTypedDate('24/12/2026'), day);
    expect(parseTypedDate(' 5/3/2026 '), DateTime(2026, 3, 5));
    expect(parseTypedDate('12/24/2026'), isNull);
    expect(parseTypedDate('30/02/2026'), isNull);
    expect(parseTypedDate('today'), isNull);
  });

  test('every format reads as documented', () {
    expect(fmtDay(day), 'Thu, 24 Dec 2026');
    expect(fmtTypedDate(day), '24/12/2026');
    expect(fmtDate(day), '24 Dec 2026');
    expect(fmtShortDate(day), '24 Dec');
    expect(fmtMonth(day), 'December 2026');
    expect(fmtWeekdayName(day), 'Thu');
    expect(fmtMonthName(day), 'Dec');
    expect(fmtSpokenDay(day), 'Thursday 24 December');
    expect(fmtAxisDate(day, years: false), '24 Dec');
    expect(fmtAxisDate(day, years: true), 'Dec 26');
    expect(weekdayLetter(DateTime.monday), 'M');
    expect(weekdayLetter(DateTime.sunday), 'S');
  });

  test('a recent date has its year only when it is another one', () {
    expect(fmtRecentDate(day, DateTime(2026, 12, 31)), '24 Dec');
    expect(fmtRecentDate(day, DateTime(2027)), '24 Dec 2026');
  });

  test('days of a list and for screen readers follow the same rule', () {
    final now = DateTime(2026, 12, 25);
    expect(fmtRecentDay(DateTime(2026, 12, 24), now), 'Thu, 24 Dec');
    expect(fmtRecentDay(DateTime(2025, 12, 24), now), 'Wed, 24 Dec 2025');
    expect(fmtSpokenDay(DateTime(2026, 12, 24), now), 'Thursday 24 December');
    expect(
      fmtSpokenDay(DateTime(2025, 12, 24), now),
      'Wednesday 24 December 2025',
    );
  });

  test('a relative day turns into a date after a week', () {
    String ago(int days) => relativeDay(day, DateTime(2026, 12, 24 + days, 1));
    expect(ago(0), 'Today');
    expect(ago(1), 'Yesterday');
    expect(ago(6), '6 days ago');
    expect(ago(7), '24 Dec');
    expect(ago(20), '24 Dec 2026');
  });

  test('counts have their singular', () {
    expect(fmtCount(0, 'set'), '0 sets');
    expect(fmtCount(1, 'set'), '1 set');
    expect(fmtCount(2, 'set'), '2 sets');
    expect(plural(1, 'Session'), 'Session');
    expect(plural(3, 'Session'), 'Sessions');
  });

  test('days are counted by the calendar, not in hours', () {
    // A day is 23 or 25 hours long where the clock changes.
    for (final (a, b, days) in [
      (DateTime(2026, 3, 28, 23, 59), DateTime(2026, 3, 29, 0, 1), 1),
      (DateTime(2026, 3, 29), DateTime(2026, 3, 30), 1),
      (DateTime(2026, 10, 25), DateTime(2026, 10, 26), 1),
      (DateTime(2026, 10, 24, 1), DateTime(2026, 10, 24, 23), 0),
      (DateTime(2026, 1, 2), DateTime(2026, 1, 1), -1),
    ]) {
      expect(daysBetween(a, b), days, reason: '$a – $b');
    }
    expect(relativeDay(DateTime(2026, 3, 29), DateTime(2026, 3, 30)), 'Yesterday');
  });

  test('a line of facts breaks between them only', () {
    expect(noBreak('8:00–9:30 PM'), '8:00–\u20609:30\u00A0PM');
    expect(metaLine(['1 h 5 min', '80 kg']), '1\u00A0h\u00A05\u00A0min\u00A0· 80\u00A0kg');
  });
}
