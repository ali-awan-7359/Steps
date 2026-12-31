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
List<String> insights(StepHistory h, DateTime now) =>
    h.ofPast('insights', dayOf(now), () => _insights(h, now));

List<String> _insights(StepHistory h, DateTime now) {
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

/// How far today is ahead of (or behind) a usual day at this time, and where it
/// is heading. Usual means the average of recent days with any steps.
class PaceReport {
  const PaceReport(this.today, this.usual, this.projected);

  /// Running totals at the end of each hour; today stops at the present hour.
  final List<int> today;
  final List<int> usual;
  final int projected;

  int differenceAt(DateTime now) {
    final h = now.hour;
    final before = h == 0 ? 0 : usual[h - 1];
    final expected = before + (usual[h] - before) * now.minute / 60;
    return (today.last - expected).round();
  }
}

PaceReport? paceReport(StepHistory h, DateTime now) {
  final today = dayOf(now);
  // Average steps in each hour, or null after too few days.
  final average = h.ofPast<List<double>?>('usual', today, () {
    final past = [
      for (final d in h.range(addDays(today, -28), today))
        if (d.steps > 0) d.day,
    ];
    if (past.length < 3) return null;
    final sums = List.filled(24, 0);
    for (final d in past) {
      final hours = h.hoursOf(d);
      for (var i = 0; i < 24; i++) {
        sums[i] += hours[i];
      }
    }
    return [for (final n in sums) n / past.length];
  });
  if (average == null) return null;
  final usual = <int>[], mine = <int>[];
  var a = 0.0, b = 0;
  final hours = h.hoursOf(now);
  for (var i = 0; i < 24; i++) {
    a += average[i];
    usual.add(a.round());
    b += hours[i];
    if (i <= now.hour) mine.add(b);
  }
  final r = PaceReport(mine, usual, 0);
  final projected = usual.last + r.differenceAt(now);
  return PaceReport(mine, usual, projected < mine.last ? mine.last : projected);
}

enum Effort {
  easy('Easy'),
  brisk('Brisk'),
  run('Run');

  const Effort(this.label);

  final String label;
}

class Stage {
  const Stage(this.effort, this.seconds);

  final Effort effort;
  final int seconds;
}

/// A guided session: stages of different effort, one after another.
class SessionPlan {
  const SessionPlan(this.name, this.stages);

  SessionPlan.intervals(this.name, int hardSec, int easySec, int rounds)
    : stages = [
        for (var i = 0; i < rounds; i++) ...[
          Stage(Effort.brisk, hardSec),
          Stage(Effort.easy, easySec),
        ],
      ];

  final String name;
  final List<Stage> stages;

  int get totalSec => stages.fold(0, (a, s) => a + s.seconds);
  bool get hasRunning => stages.any((s) => s.effort == Effort.run);

  static final presets = [
    SessionPlan.intervals('Starter intervals', 60, 120, 6),
    SessionPlan.intervals('Classic 3 × 3', 180, 180, 5),
    SessionPlan.intervals('Power intervals', 240, 120, 6),
  ];

  /// The stage at [elapsedSec], or null once the session is finished.
  StageNow? at(int elapsedSec) {
    var end = 0;
    for (final (i, s) in stages.indexed) {
      end += s.seconds;
      if (elapsedSec < end) {
        return StageNow(i, s, end - elapsedSec, stages.elementAtOrNull(i + 1));
      }
    }
    return null;
  }
}

class StageNow {
  const StageNow(this.index, this.stage, this.remainingSec, this.next);

  final int index;
  final Stage stage;
  final int remainingSec;
  final Stage? next;
}

/// When a nudge is most likely to be followed, in minutes after midnight for
/// Monday to Sunday: the afternoon hour with the most steps on that weekday.
List<int> nudgeTimes(StepHistory h, DateTime now) =>
    h.ofPast('nudges', dayOf(now), () {
      final today = dayOf(now);
      final byDay = List.generate(7, (_) => List.filled(24, 0));
      final seen = List.filled(7, 0);
      for (final d in h.range(addDays(today, -56), today)) {
        if (d.steps == 0) continue;
        seen[d.day.weekday - 1]++;
        final hours = h.hoursOf(d.day);
        for (var i = 0; i < 24; i++) {
          byDay[d.day.weekday - 1][i] += hours[i];
        }
      }
      return [
        for (var w = 0; w < 7; w++)
          if (seen[w] < 3)
            18 * 60
          else
            [for (var i = 15; i <= 20; i++) i]
                    .reduce((a, b) => byDay[w][b] > byDay[w][a] ? b : a) *
                60,
      ];
    });
