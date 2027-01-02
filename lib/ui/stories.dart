import 'dart:math' as math;

import '../app_state.dart';
import '../logic/dates.dart';
import '../logic/metrics.dart';
import '../logic/recap.dart';
import '../logic/rewards.dart';
import '../logic/story.dart';
import '../logic/win.dart';

const _ad = 'I count them with Steps, free and without ads:';

/// Without the empty hours before the first step and after the last.
List<int> _awake(List<int> hours) {
  final first = hours.indexWhere((n) => n > 0);
  return first < 0
      ? const []
      : hours.sublist(first, hours.lastIndexWhere((n) => n > 0) + 1);
}

Story dayStory(AppState app) {
  final now = DateTime.now();
  final day = app.history.day(now), goal = app.history.goalOn(now);
  final streak = app.history.currentStreak(now);
  final steps = fmtInt(day.steps);
  return Story(
    name: 'steps-${dayKey(now)}.png',
    over: day.steps >= goal ? 'Goal reached' : 'My day so far',
    big: steps,
    under: day.steps == 1 ? 'step' : 'steps',
    note: shortDay(now),
    words: '$steps steps today. $_ad',
    // A second round would fade the first.
    fraction: math.min(1, day.steps / goal),
    bars: _awake(app.history.hoursOf(now)),
    stats: [
      (
        app.units.distance(app.body.distanceM(day.steps)).toStringAsFixed(2),
        app.units.distanceUnit,
      ),
      ('${app.body.stepKcal(day.steps).round()}', 'kcal'),
      if (streak > 1)
        ('$streak', 'day streak')
      else
        (fmtDuration(day.activeMs), 'active'),
    ],
  );
}

Story weekStory(AppState app, Recap r) {
  final end = addDays(r.start, 6);
  String day(DateTime d) =>
      '${d.day} ${monthNames[d.month - 1].substring(0, 3)}';
  final steps = fmtInt(r.total);
  return Story(
    name: 'steps-week-${dayKey(r.start)}.png',
    over: 'My week, ${day(r.start)} – ${day(end)}',
    big: steps,
    under: 'steps',
    words: '$steps steps in a week. $_ad',
    bars: [for (final d in r.days) d.steps],
    labels: [for (final n in weekdayNames) n.substring(0, 1)],
    stats: [
      (
        app.units
            .distance(app.body.distanceM(r.total).toDouble())
            .toStringAsFixed(1),
        app.units.distanceUnit,
      ),
      (fmtDuration(r.activeMs), 'active'),
      ('${r.goalDays} / 7', 'goals'),
    ],
  );
}

Story streakStory(int days) => Story(
  name: 'steps-streak-$days.png',
  over: 'My streak',
  big: '$days',
  under: 'days in a row',
  note: 'Goal reached, day after day',
  words: '$days days in a row with my step goal. $_ad',
  tally: days,
);

Story badgeStory(Achievement a) => Story(
  name: 'steps-badge.png',
  over: 'Badge earned',
  big: a.title,
  under: a.detail,
  words: '${a.title}: ${a.detail}. $_ad',
  badge: a.kind,
);

Story levelStory(AppState app) => Story(
  name: 'steps-level-${app.level.number}.png',
  over: 'I reached level ${app.level.number}',
  big: app.level.title,
  under: '${fmtInt(app.history.totalSteps)} steps so far',
  words: 'Level ${app.level.number}, ${app.level.title}. $_ad',
  badge: BadgeKind.level,
  emblem: '${app.level.number}',
);

/// Where the user is on their journey, or null without one.
Story? journeyStory(AppState app) {
  final j = app.journey;
  if (j == null) return null;
  final done = app.journeyKm.clamp(0.0, j.km);
  final last = j.stops.lastWhere((s) => s.km <= done);
  final next = j.nextAfter(done);
  final (over, big) = next == null
      ? ('I walked all of it', j.name)
      : last.km == 0
      ? ('On my way to', next.name)
      : ('I have walked to', last.name);
  String far(double km) => app.units.distance(km * 1000).toStringAsFixed(0);
  return Story(
    name: 'steps-${j.id}.png',
    over: over,
    big: big,
    under: '${far(done)} of ${far(j.km)} ${app.units.distanceUnit}',
    note: next == null
        ? 'A virtual journey, at its real length'
        : '${j.name}, a virtual journey',
    words: '$over $big, with my everyday steps. $_ad',
    journey: j,
    doneKm: done,
  );
}

/// What the picture of a celebration shows.
Story winStory(AppState app, Win win) {
  if (win.badge case final a?) return badgeStory(a);
  if (win.arrival) return journeyStory(app) ?? dayStory(app);
  if (win.number != null) return dayStory(app);
  return Story(
    name: 'steps-done.png',
    over: 'Done',
    big: win.title,
    under: win.detail ?? '',
    words: '${win.title}. $_ad',
    badge: BadgeKind.workout,
  );
}
