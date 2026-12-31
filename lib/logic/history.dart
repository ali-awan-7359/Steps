import 'dart:math' as math;

import '../data/models.dart';
import 'dates.dart';

/// In-memory step history with the statistics the screens are built from.
class StepHistory {
  final Map<DateTime, HourStat> _hours = {};
  final Map<DateTime, int> _edits = {};
  final Map<DateTime, DayStat> _days = {};

  /// Goals keyed by the day they took effect.
  final Map<DateTime, int> goals = {};

  static const defaultGoal = 8000;

  int totalSteps = 0;

  final _memo = <String, Object?>{};
  (DateTime, int)? _memoFor;

  /// Remembers [compute]'s answer until a day before [today] or a goal changes.
  /// Years of days take too long to go through at every new step, so [compute]
  /// may only look at days before [today].
  T ofPast<T>(String key, DateTime today, T Function() compute) {
    final now = (
      today,
      Object.hashAll([
        for (final MapEntry(key: day, value: goal) in goals.entries) ...[
          day,
          goal,
        ],
      ]),
    );
    if (_memoFor != now) {
      _memo.clear();
      _memoFor = now;
    }
    return _memo.putIfAbsent(key, compute) as T;
  }

  bool get isEmpty => _days.isEmpty;

  void clear() {
    _hours.clear();
    _edits.clear();
    _days.clear();
    goals.clear();
    _memo.clear();
    totalSteps = 0;
  }

  /// Merges readings, keeping the larger value for each hour. A sensor re-read
  /// or a restored backup can therefore never lose steps. Returns what changed,
  /// without the user's own edits.
  List<HourStat> merge(Iterable<HourStat> incoming) {
    final changed = <HourStat>[];
    for (final h in incoming) {
      final old = _hours[h.hour];
      final steps = math.max(h.steps, old?.steps ?? 0);
      final active = math.max(h.activeMs, old?.activeMs ?? 0);
      final skipped = h.skipped ?? old?.skipped ?? 0;
      if (steps == (old?.steps ?? 0) &&
          active == (old?.activeMs ?? 0) &&
          skipped == (old?.skipped ?? 0)) {
        continue;
      }
      final next = HourStat(h.hour, steps, active, skipped);
      _update(h.hour, () => _hours[h.hour] = next);
      changed.add(next);
    }
    return changed;
  }

  /// Steps the user added to an hour, or took away when negative. They are kept
  /// apart from the count, so the sensor can go on without undoing them.
  void setEdit(DateTime hour, int by) =>
      _update(hour, () => by == 0 ? _edits.remove(hour) : _edits[hour] = by);

  int editAt(DateTime hour) => _edits[hour] ?? 0;
  bool isEdited(DateTime hour) => _edits.containsKey(hour);

  /// What was counted in an hour, before any edit.
  int countedAt(DateTime hour) => _hours[hour]?.walked.steps ?? 0;

  /// The same with the steps of a ride, as [merge] compares them.
  int rawAt(DateTime hour) => _hours[hour]?.steps ?? 0;

  /// Steps left out on [d] because they were the shaking of a ride.
  int skippedOn(DateTime d) {
    var n = 0;
    for (var h = 0; h < 24; h++) {
      n += _hours[DateTime(d.year, d.month, d.day, h)]?.skipped ?? 0;
    }
    return n;
  }

  int stepsAt(DateTime hour) => _at(hour).steps;

  HourStat _at(DateTime hour) {
    final h = _hours[hour]?.walked ?? HourStat(hour, 0, 0);
    final by = _edits[hour];
    if (by == null) return h;
    return HourStat(
      hour,
      math.max(0, h.steps + by),
      // An ordinary cadence, as the real time is unknown.
      (h.activeMs + by * 545).clamp(0, 3600000),
    );
  }

  /// Makes a change to one hour and carries it into the totals.
  void _update(DateTime hour, void Function() change) {
    final before = _at(hour);
    change();
    final after = _at(hour);
    final d = dayOf(hour);
    if (d != _memoFor?.$1) _memo.clear();
    final day = _days[d] ?? DayStat(d, 0, 0);
    _days[d] = DayStat(
      d,
      day.steps + after.steps - before.steps,
      day.activeMs + after.activeMs - before.activeMs,
    );
    totalSteps += after.steps - before.steps;
  }

  DayStat day(DateTime d) => _days[dayOf(d)] ?? DayStat(dayOf(d), 0, 0);

  DateTime? get firstDay =>
      _days.isEmpty ? null : _days.keys.reduce((a, b) => a.isBefore(b) ? a : b);

  List<int> hoursOf(DateTime d) => [
    for (var h = 0; h < 24; h++) stepsAt(DateTime(d.year, d.month, d.day, h)),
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

  /// The streak as it stood at the end of yesterday, and the longest before it.
  (int longest, Streak streak) _runs(DateTime today) =>
      ofPast('runs', today, () {
        final first = firstDay;
        var best = 0;
        var s = const Streak(0, 0, {});
        if (first == null) return (0, s);
        for (final d in range(first, today)) {
          s = d.steps >= goalOn(d.day) ? s.walked() : s.missed(d.day);
          best = math.max(best, s.days);
        }
        return (best, s);
      });

  /// Goal days in a row up to today. Today only adds to the streak: it does not
  /// break it while there is still time left to walk.
  Streak streak(DateTime now) {
    final past = _runs(dayOf(now)).$2;
    return metGoal(now) ? past.walked() : past;
  }

  int currentStreak(DateTime now) => streak(now).days;

  int longestStreak(DateTime now) =>
      math.max(_runs(dayOf(now)).$1, currentStreak(now));

  int get goalDays {
    final today = dayOf(DateTime.now());
    final before = ofPast(
      'goalDays',
      today,
      () => _days.keys.where((d) => d != today && metGoal(d)).length,
    );
    return before + (_days.containsKey(today) && metGoal(today) ? 1 : 0);
  }

  DayStat? get bestDay => _days.isEmpty
      ? null
      : _days.values.reduce((a, b) => b.steps > a.steps ? b : a);

  int stepsSince(DateTime from) => _days.values
      .where((d) => !d.day.isBefore(dayOf(from)))
      .fold(0, (a, d) => a + d.steps);
}

/// Goal days in a row. Every seventh earns a rest day, which is used up by
/// itself when a day is missed, so being ill does not end a long streak.
class Streak {
  const Streak(this.days, this.rests, this.rested);

  static const every = 7, most = 2;

  /// Days on which the goal was reached. Rest days are not among them.
  final int days;

  /// Rest days in hand.
  final int rests;

  /// The missed days that a rest day covered.
  final Set<DateTime> rested;

  /// Goal days until the next rest day is earned.
  int get untilNext => every - days % every;

  Streak walked() => Streak(
    days + 1,
    (days + 1) % every == 0 ? math.min(most, rests + 1) : rests,
    rested,
  );

  Streak missed(DateTime day) => days > 0 && rests > 0
      ? Streak(days, rests - 1, {...rested, day})
      : const Streak(0, 0, {});
}
