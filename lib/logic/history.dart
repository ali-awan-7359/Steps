import '../data/models.dart';
import 'dates.dart';

/// In-memory step history with the statistics the screens are built from.
class StepHistory {
  final Map<DateTime, HourStat> _hours = {};
  final Map<DateTime, DayStat> _days = {};

  /// Goals keyed by the day they took effect.
  final Map<DateTime, int> goals = {};

  static const defaultGoal = 8000;

  int totalSteps = 0;

  Iterable<HourStat> get hours => _hours.values;
  bool get isEmpty => _days.isEmpty;

  void clear() {
    _hours.clear();
    _days.clear();
    goals.clear();
    totalSteps = 0;
  }

  /// Merges readings, keeping the larger value for each hour. A sensor re-read
  /// or a restored backup can therefore never lose steps. Returns what changed.
  List<HourStat> merge(Iterable<HourStat> incoming) {
    final changed = <HourStat>[];
    for (final h in incoming) {
      final old = _hours[h.hour];
      final steps = h.steps > (old?.steps ?? 0) ? h.steps : old?.steps ?? 0;
      final active = h.activeMs > (old?.activeMs ?? 0)
          ? h.activeMs
          : old?.activeMs ?? 0;
      if (steps == (old?.steps ?? 0) && active == (old?.activeMs ?? 0)) {
        continue;
      }
      final next = HourStat(h.hour, steps, active);
      _hours[h.hour] = next;
      changed.add(next);
      final d = dayOf(h.hour);
      final day = _days[d] ?? DayStat(d, 0, 0);
      final delta = steps - (old?.steps ?? 0);
      _days[d] = DayStat(
        d,
        day.steps + delta,
        day.activeMs + active - (old?.activeMs ?? 0),
      );
      totalSteps += delta;
    }
    return changed;
  }

  DayStat day(DateTime d) => _days[dayOf(d)] ?? DayStat(dayOf(d), 0, 0);

  DateTime? get firstDay =>
      _days.isEmpty ? null : _days.keys.reduce((a, b) => a.isBefore(b) ? a : b);

  List<int> hoursOf(DateTime d) => [
    for (var h = 0; h < 24; h++)
      _hours[DateTime(d.year, d.month, d.day, h)]?.steps ?? 0,
  ];

  /// Every day in [from, to), including days with no steps.
  List<DayStat> range(DateTime from, DateTime to) => [
    for (var d = dayOf(from); d.isBefore(to); d = addDays(d, 1)) day(d),
  ];

  /// The goal that was active on [d], so changing it never rewrites history.
  int goalOn(DateTime d) {
    DateTime? best;
    DateTime? earliest;
    for (final k in goals.keys) {
      if (earliest == null || k.isBefore(earliest)) earliest = k;
      if (!k.isAfter(d) && (best == null || k.isAfter(best))) best = k;
    }
    return goals[best ?? earliest] ?? defaultGoal;
  }

  bool metGoal(DateTime d) => day(d).steps >= goalOn(d);

  /// Consecutive goal days ending today. Today only adds to the streak: it does
  /// not break it while there is still time left to walk.
  int currentStreak(DateTime now) {
    var d = dayOf(now);
    var n = 0;
    if (metGoal(d)) n++;
    d = addDays(d, -1);
    while (metGoal(d)) {
      n++;
      d = addDays(d, -1);
    }
    return n;
  }

  int longestStreak(DateTime now) {
    final first = firstDay;
    if (first == null) return 0;
    var best = 0, run = 0;
    for (final d in range(first, addDays(now, 1))) {
      run = metGoal(d.day) ? run + 1 : 0;
      if (run > best) best = run;
    }
    return best;
  }

  int get goalDays => _days.keys.where(metGoal).length;

  DayStat? get bestDay => _days.isEmpty
      ? null
      : _days.values.reduce((a, b) => b.steps > a.steps ? b : a);

  int stepsSince(DateTime from) => _days.values
      .where((d) => !d.day.isBefore(dayOf(from)))
      .fold(0, (a, d) => a + d.steps);
}
