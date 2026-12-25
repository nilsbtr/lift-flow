import 'package:flutter_test/flutter_test.dart';
import 'package:lift_flow/domain/dates.dart';
import 'package:lift_flow/domain/units.dart';

void main() {
  final day = DateTime(2026, 12, 24);

  test('every format reads as documented', () {
    expect(fmtDay(day), 'Thu, 24 Dec 2026');
    expect(fmtWeekday(day), 'Thu 24 Dec');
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
}
