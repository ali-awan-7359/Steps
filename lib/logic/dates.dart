/// Calendar helpers. All arithmetic goes through the DateTime constructor, so
/// days stay aligned to midnight across daylight-saving changes.
library;

DateTime dayOf(DateTime t) => DateTime(t.year, t.month, t.day);
DateTime hourOf(DateTime t) => DateTime(t.year, t.month, t.day, t.hour);
DateTime addDays(DateTime d, int n) => DateTime(d.year, d.month, d.day + n);
DateTime addMonths(DateTime d, int n) => DateTime(d.year, d.month + n);
DateTime weekStart(DateTime d) => addDays(dayOf(d), 1 - d.weekday);
DateTime monthStart(DateTime d) => DateTime(d.year, d.month);

int daysBetween(DateTime a, DateTime b) => DateTime.utc(
  b.year,
  b.month,
  b.day,
).difference(DateTime.utc(a.year, a.month, a.day)).inDays;

String dayKey(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

DateTime parseDay(String s) {
  final p = s.split('-').map(int.parse).toList();
  return DateTime(p[0], p[1], p[2]);
}

const weekdayNames = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday', //
];
const monthNames = [
  'January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', //
  'September', 'October', 'November', 'December',
];

String shortDay(DateTime d) =>
    '${weekdayNames[d.weekday - 1].substring(0, 3)} ${d.day} '
    '${monthNames[d.month - 1].substring(0, 3)}';

String clock(DateTime t) =>
    '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
