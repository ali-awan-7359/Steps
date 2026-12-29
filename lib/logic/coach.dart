import 'dates.dart';
import 'history.dart';
import 'metrics.dart';

/// Suggests a goal about 10% above a typical recent day, or null when there is
/// too little data or the present goal is already close.
int? suggestGoal(StepHistory h, DateTime now) {
  final recent = [
    for (final d in h.range(addDays(now, -14), dayOf(now)))
      if (d.steps > 0) d.steps,
  ]..sort();
  if (recent.length < 7) return null;
  final median = recent[recent.length ~/ 2];
  final goal = ((median * 1.1 / 250).round() * 250).clamp(2000, 20000);
  return (goal - h.goalOn(now)).abs() >= 500 ? goal : null;
}

/// Short observations about the user's own data, most useful first.
List<String> insights(StepHistory h, DateTime now) {
  final out = <String>[];
  final today = dayOf(now);

  final elapsed = now.weekday - 1;
  if (elapsed > 0) {
    final start = weekStart(now);
    int sum(DateTime s) =>
        h.range(s, addDays(s, elapsed)).fold(0, (a, d) => a + d.steps);
    final cur = sum(start), prev = sum(addDays(start, -7));
    if (prev > 0 && cur > 0) {
      final pct = ((cur - prev) / prev * 100).round();
      out.add(
        pct == 0
            ? 'You are level with this point last week.'
            : 'You are ${pct.abs()}% ${pct > 0 ? 'ahead of' : 'behind'} '
                  'this point last week.',
      );
    }
  }

  final days = [
    for (final d in h.range(addDays(today, -56), today))
      if (d.steps > 0) d,
  ];
  if (days.length >= 14) {
    final total = List.filled(7, 0), count = List.filled(7, 0);
    for (final d in days) {
      total[d.day.weekday - 1] += d.steps;
      count[d.day.weekday - 1]++;
    }
    final avg = [
      for (var i = 0; i < 7; i++) count[i] == 0 ? 0.0 : total[i] / count[i],
    ];
    var hi = 0, lo = -1;
    for (var i = 0; i < 7; i++) {
      if (avg[i] > avg[hi]) hi = i;
      if (count[i] > 0 && (lo < 0 || avg[i] < avg[lo])) lo = i;
    }
    out.add(
      '${weekdayNames[hi]} is your strongest day '
      '(${fmtInt(avg[hi].round())} steps on average); '
      '${weekdayNames[lo]} is the quietest.',
    );
  }

  if (days.length >= 5) {
    final byHour = List.filled(24, 0);
    for (final d in days) {
      final hours = h.hoursOf(d.day);
      for (var i = 0; i < 24; i++) {
        byHour[i] += hours[i];
      }
    }
    var peak = 0;
    for (var i = 1; i < 24; i++) {
      if (byHour[i] > byHour[peak]) peak = i;
    }
    String hh(int v) => '${(v % 24).toString().padLeft(2, '0')}:00';
    out.add('You walk most between ${hh(peak)} and ${hh(peak + 1)}.');

    final met = days.where((d) => h.metGoal(d.day)).length;
    out.add(
      'You reached your goal on ${(met / days.length * 100).round()}% '
      'of recorded days in the last 8 weeks.',
    );
  }
  return out;
}

/// A fast/slow walking session.
class IntervalPlan {
  const IntervalPlan(this.name, this.fastSec, this.slowSec, this.rounds);

  final String name;
  final int fastSec;
  final int slowSec;
  final int rounds;

  int get totalSec => (fastSec + slowSec) * rounds;

  static const presets = [
    IntervalPlan('Starter', 60, 120, 6),
    IntervalPlan('Classic 3 × 3', 180, 180, 5),
    IntervalPlan('Power', 240, 120, 6),
  ];

  /// The phase at [elapsedSec], or null once the plan is finished.
  IntervalPhase? at(int elapsedSec) {
    if (elapsedSec >= totalSec) return null;
    final cycle = fastSec + slowSec;
    final round = elapsedSec ~/ cycle;
    final into = elapsedSec % cycle;
    final fast = into < fastSec;
    return IntervalPhase(
      round * 2 + (fast ? 0 : 1),
      round + 1,
      fast,
      fast ? fastSec - into : cycle - into,
    );
  }
}

class IntervalPhase {
  const IntervalPhase(this.index, this.round, this.fast, this.remainingSec);

  final int index;
  final int round;
  final bool fast;
  final int remainingSec;
}
