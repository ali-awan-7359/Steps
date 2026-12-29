import 'dates.dart';

/// What today's quests are judged on.
class DayFacts {
  const DayFacts({
    required this.hours,
    required this.goal,
    required this.activeMin,
    required this.yesterday,
    required this.waterFraction,
    required this.workouts,
    required this.moodLogged,
  });

  final List<int> hours;
  final int goal;
  final int activeMin;
  final int yesterday;
  final double waterFraction;
  final int workouts;
  final bool moodLogged;

  int between(int from, int to) =>
      hours.sublist(from, to).fold(0, (a, b) => a + b);
  int get steps => between(0, 24);
  int get bestHour => hours.reduce((a, b) => a > b ? a : b);
}

class Quest {
  const Quest(this.id, this.title, this.xp, this.progress);

  final String id;
  final String title;
  final int xp;

  /// 1 or more once finished.
  final double Function(DayFacts) progress;

  static final _movement = [
    Quest(
      'morning',
      'Walk 2,000 steps before noon',
      40,
      (f) => f.between(0, 12) / 2000,
    ),
    Quest(
      'evening',
      'Walk 1,500 steps after 6 pm',
      40,
      (f) => f.between(18, 24) / 1500,
    ),
    Quest(
      'hour',
      'Walk 2,500 steps in one clock hour',
      50,
      (f) => f.bestHour / 2500,
    ),
    Quest('active', 'Be active for 30 minutes', 40, (f) => f.activeMin / 30),
    Quest(
      'half',
      'Get halfway to your goal by 3 pm',
      40,
      (f) => f.goal == 0 ? 0 : f.between(0, 15) / (f.goal / 2),
    ),
  ];
  static final _stretch = [
    Quest(
      'goal',
      'Reach your step goal',
      60,
      (f) => f.goal == 0 ? 0 : f.steps / f.goal,
    ),
    Quest('beat', 'Beat yesterday', 60, (f) => f.steps / (f.yesterday + 1)),
    Quest('workout', 'Finish a workout', 60, (f) => f.workouts + .0),
  ];
  static final _care = [
    Quest('water', 'Reach your water goal', 30, (f) => f.waterFraction),
    Quest('mood', 'Log how you feel', 20, (f) => f.moodLogged ? 1 : 0),
  ];

  /// Three quests, one of each sort. The same day always gives the same three.
  static List<Quest> forDay(DateTime day) {
    final n = daysBetween(DateTime(2026), day).abs();
    return [
      _movement[n * 3 % _movement.length],
      _stretch[n % _stretch.length],
      _care[n % _care.length],
    ];
  }
}

/// Level reached with [xp]. Each level needs 100 XP more than the one before.
class Level {
  const Level._(this.number, this.into, this.needed);

  factory Level.of(int xp) {
    var level = 1, left = xp;
    while (left >= level * 100 + 100) {
      left -= level * 100 + 100;
      level++;
    }
    return Level._(level, left, level * 100 + 100);
  }

  final int number;
  final int into;
  final int needed;

  double get fraction => into / needed;

  String get title => switch (number) {
    < 3 => 'Stroller',
    < 6 => 'Walker',
    < 10 => 'Pacer',
    < 15 => 'Strider',
    < 20 => 'Trailblazer',
    < 30 => 'Voyager',
    _ => 'Legend',
  };
}

int experience({
  required int steps,
  required int goalDays,
  required int workouts,
  required int questXp,
}) => steps ~/ 100 + goalDays * 50 + workouts * 40 + questXp;
