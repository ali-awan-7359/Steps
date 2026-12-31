import 'dates.dart';
import 'history.dart';
import '../data/models.dart';

/// One week, Monday to Sunday, for the recap.
class Recap {
  Recap(StepHistory h, this.start, DateTime now)
    : days = h.range(start, addDays(start, 7)),
      before = h
          .range(addDays(start, -7), start)
          .fold(0, (a, d) => a + d.steps),
      met = [
        for (final d in h.range(start, addDays(start, 7)))
          d.steps > 0 && h.metGoal(d.day),
      ],
      rested = [
        for (var i = 0; i < 7; i++)
          h.streak(now).rested.contains(addDays(start, i)),
      ];

  final DateTime start;
  final List<DayStat> days;

  /// Steps in the week before.
  final int before;
  final List<bool> met;
  final List<bool> rested;

  int get total => days.fold(0, (a, d) => a + d.steps);
  int get activeMs => days.fold(0, (a, d) => a + d.activeMs);
  int get goalDays => met.where((m) => m).length;
  DayStat get best => days.reduce((a, b) => b.steps > a.steps ? b : a);

  /// Change against the week before in percent, or null without one.
  int? get change =>
      before == 0 ? null : ((total - before) / before * 100).round();

  /// The week to look back on: from Sunday evening until Wednesday.
  static DateTime? due(StepHistory h, DateTime now) {
    final start = switch (now.weekday) {
      DateTime.sunday when now.hour >= 17 => weekStart(now),
      <= DateTime.wednesday => addDays(weekStart(now), -7),
      _ => null,
    };
    return start != null && has(h, start) ? start : null;
  }

  /// Whether there is enough to tell about a week.
  static bool has(StepHistory h, DateTime start) =>
      h.range(start, addDays(start, 7)).where((d) => d.steps > 0).length >= 2;
}

/// Puts a distance into words, such as "1.4 marathons".
String asFarAs(double km) {
  String times(double n) => n.toStringAsFixed(n < 9.95 ? 1 : 0);
  if (km >= 42.195) {
    final n = times(km / 42.195);
    return n == '1.0' ? 'A whole marathon' : '$n marathons';
  }
  if (km >= 21.6) return 'More than all of Manhattan, end to end';
  final laps = (km / .4).floor();
  return laps < 2 ? 'A good start' : '$laps laps of a running track';
}
