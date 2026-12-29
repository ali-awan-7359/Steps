import '../data/models.dart';
import 'coach.dart';

/// A training plan: sessions to do in order, a few per week.
class TrainingPlan {
  const TrainingPlan({
    required this.id,
    required this.name,
    required this.detail,
    required this.type,
    required this.perWeek,
    required this.sessions,
  });

  final String id;
  final String name;
  final String detail;
  final WorkoutType type;
  final int perWeek;
  final List<SessionPlan> sessions;

  int get weeks => (sessions.length / perWeek).ceil();

  static final all = [_firstSteps, _burn, _run5k];

  static TrainingPlan? byId(String? id) {
    for (final p in all) {
      if (p.id == id) return p;
    }
    return null;
  }
}

String _name(int week, int day) => 'Week $week · Session $day';

/// Easy, [rounds] of hard and easy, then easy again. Minutes throughout.
SessionPlan _session(
  int week,
  int day,
  Effort effort,
  double hard,
  double easy,
  int rounds, {
  double ends = 5,
}) => SessionPlan(_name(week, day), [
  Stage(Effort.easy, (ends * 60).round()),
  for (var i = 0; i < rounds; i++) ...[
    Stage(effort, (hard * 60).round()),
    if (i < rounds - 1) Stage(Effort.easy, (easy * 60).round()),
  ],
  Stage(Effort.easy, (ends * 60).round()),
]);

final _firstSteps = TrainingPlan(
  id: 'first',
  name: 'First steps',
  detail: 'Build a walking habit, from 15 to 40 minutes',
  type: WorkoutType.walk,
  perWeek: 3,
  sessions: [
    for (final (w, brisk) in const [5, 10, 15, 20, 25, 30].indexed)
      for (var d = 1; d <= 3; d++)
        _session(w + 1, d, Effort.brisk, brisk + .0, 0, 1),
  ],
);

final _burn = TrainingPlan(
  id: 'burn',
  name: 'Power walker',
  detail: 'Interval walks that burn more in the same time',
  type: WorkoutType.walk,
  perWeek: 4,
  sessions: [
    for (final (w, (hard, easy, rounds)) in const [
      (1.0, 2.0, 6),
      (2.0, 2.0, 6),
      (3.0, 3.0, 5),
      (3.0, 2.0, 6),
      (4.0, 2.0, 6),
      (5.0, 2.0, 6),
    ].indexed)
      for (var d = 1; d <= 4; d++)
        d == 4
            ? _session(w + 1, d, Effort.brisk, 20.0 + 5 * w, 0, 1)
            : _session(w + 1, d, Effort.brisk, hard, easy, rounds),
  ],
);

final _run5k = TrainingPlan(
  id: 'run5k',
  name: 'Couch to 5K',
  detail: 'From walking to running 30 minutes without a break',
  type: WorkoutType.run,
  perWeek: 3,
  sessions: [
    for (final (w, (run, walk, rounds)) in const [
      (1.0, 1.5, 8),
      (1.5, 2.0, 6),
      (2.0, 1.5, 6),
      (3.0, 1.5, 5),
      (5.0, 2.5, 3),
      (8.0, 3.0, 2),
      (20.0, 0.0, 1),
      (25.0, 0.0, 1),
      (30.0, 0.0, 1),
    ].indexed)
      for (var d = 1; d <= 3; d++)
        _session(w + 1, d, Effort.run, run, walk, rounds),
  ],
);
