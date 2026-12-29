enum BadgeKind { day, streak, distance, workout, water, quest, level }

class Achievement {
  const Achievement(
    this.kind,
    this.title,
    this.detail,
    this.progress,
    this.target,
  );

  final BadgeKind kind;
  final String title;
  final String detail;
  final double progress;
  final double target;

  bool get done => progress >= target;
  double get fraction => (progress / target).clamp(0, 1).toDouble();
}

List<Achievement> achievements({
  required int bestDaySteps,
  required int longestStreak,
  required double totalKm,
  required int workouts,
  required int waterGoalDays,
  required int quests,
  required int level,
}) {
  Achievement day(String t, int n, String label) => Achievement(
    BadgeKind.day,
    t,
    '$label steps in a day',
    bestDaySteps + .0,
    n + .0,
  );
  Achievement streak(String t, int n) => Achievement(
    BadgeKind.streak,
    t,
    '$n-day goal streak',
    longestStreak + .0,
    n + .0,
  );
  Achievement dist(String t, int n) => Achievement(
    BadgeKind.distance,
    t,
    'Walk $n km in total',
    totalKm,
    n + .0,
  );
  Achievement work(String t, int n) => Achievement(
    BadgeKind.workout,
    t,
    n == 1 ? 'Record your first workout' : 'Record $n workouts',
    workouts + .0,
    n + .0,
  );
  return [
    day('Warming up', 5000, '5,000'),
    day('Five figures', 10000, '10,000'),
    day('Long way round', 15000, '15,000'),
    day('Unstoppable', 20000, '20,000'),
    day('Thirty thousand', 30000, '30,000'),
    streak('Hat-trick', 3),
    streak('Full week', 7),
    streak('Habit formed', 30),
    streak('Century', 100),
    streak('Every single day', 365),
    dist('Marathoner', 42),
    dist('Triple digits', 100),
    dist('Cross-country', 500),
    dist('Thousand club', 1000),
    work('Off the couch', 1),
    work('Regular', 10),
    work('Dedicated', 50),
    Achievement(
      BadgeKind.water,
      'Well watered',
      'Reach your water goal on 7 days',
      waterGoalDays + .0,
      7,
    ),
    for (final (t, n) in const [
      ('Quest starter', 5),
      ('Quest hunter', 30),
      ('Quest master', 150),
    ])
      Achievement(BadgeKind.quest, t, 'Finish $n quests', quests + .0, n + .0),
    for (final (t, n) in const [
      ('Rising', 5),
      ('High flyer', 15),
      ('Living legend', 30),
    ])
      Achievement(BadgeKind.level, t, 'Reach level $n', level + .0, n + .0),
  ];
}

/// A real route walked virtually with everyday steps. Lengths are approximate.
class Journey {
  const Journey(this.id, this.name, this.detail, this.km);

  final String id;
  final String name;
  final String detail;
  final double km;

  static const all = [
    Journey('marathon', 'A marathon', 'The classic 42.2 km', 42.2),
    Journey('hadrian', "Hadrian's Wall Path", 'Coast to coast, England', 135),
    Journey('camino', 'Camino Francés', 'The Pyrenees to Santiago', 780),
    Journey(
      'britain',
      "Land's End to John o' Groats",
      'Britain, end to end',
      1407,
    ),
    Journey('pct', 'Pacific Crest Trail', 'Mexico to Canada', 4270),
    Journey('moon', 'Around the Moon', 'One lunar equator', 10921),
  ];
}
