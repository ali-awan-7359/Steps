import 'dart:convert';

/// Steps recorded in one clock hour. [hour] is the local start of that hour.
class HourStat {
  const HourStat(this.hour, this.steps, this.activeMs);

  final DateTime hour;
  final int steps;
  final int activeMs;
}

class DayStat {
  const DayStat(this.day, this.steps, this.activeMs);

  final DateTime day;
  final int steps;
  final int activeMs;
}

class WaterEntry {
  const WaterEntry({this.id, required this.at, required this.ml});

  final int? id;
  final DateTime at;
  final int ml;
}

class WeightEntry {
  const WeightEntry(this.day, this.kg);

  final DateTime day;
  final double kg;
}

enum WorkoutType {
  // Net energy cost in kcal per kg of body weight per km travelled. Walking and
  // running follow the ACSM metabolic equations; the others are estimates.
  walk('Walk', 0.5, 5),
  run('Run', 1.0, 12),
  hike('Hike', 0.65, 5),
  cycle('Cycle', 0.29, 25);

  const WorkoutType(this.label, this.kcalPerKgKm, this.maxSpeed);

  final String label;
  final double kcalPerKgKm;

  /// Fastest believable speed in m/s; anything above is treated as GPS noise.
  final double maxSpeed;

  bool get onFoot => this != cycle;
}

class RoutePoint {
  const RoutePoint(this.lat, this.lng, this.alt, this.tMs);

  final double lat;
  final double lng;
  final double alt;

  /// Milliseconds since epoch.
  final int tMs;

  List<num> toJson() => [
    double.parse(lat.toStringAsFixed(6)),
    double.parse(lng.toStringAsFixed(6)),
    double.parse(alt.toStringAsFixed(1)),
    tMs,
  ];

  static RoutePoint fromJson(List<dynamic> j) => RoutePoint(
    (j[0] as num).toDouble(),
    (j[1] as num).toDouble(),
    (j[2] as num).toDouble(),
    (j[3] as num).toInt(),
  );
}

class Workout {
  const Workout({
    this.id,
    required this.type,
    required this.start,
    required this.end,
    required this.movingMs,
    required this.distanceM,
    required this.steps,
    required this.ascentM,
    required this.kcal,
    this.splitsMs = const [],
    this.segments = const [],
  });

  final int? id;
  final WorkoutType type;
  final DateTime start;
  final DateTime end;
  final int movingMs;
  final double distanceM;
  final int steps;
  final double ascentM;
  final double kcal;

  /// Moving time for each full kilometre.
  final List<int> splitsMs;

  /// The route, broken wherever the workout was paused.
  final List<List<RoutePoint>> segments;

  bool get hasRoute => segments.any((s) => s.length > 1);

  Map<String, Object?> toRow() => {
    if (id != null) 'id': id,
    'type': type.name,
    'start_ms': start.millisecondsSinceEpoch,
    'end_ms': end.millisecondsSinceEpoch,
    'moving_ms': movingMs,
    'distance_m': distanceM,
    'steps': steps,
    'ascent_m': ascentM,
    'kcal': kcal,
    'splits': jsonEncode(splitsMs),
    'route': jsonEncode([
      for (final s in segments) [for (final p in s) p.toJson()],
    ]),
  };

  static Workout fromRow(Map<String, Object?> r) => Workout(
    id: r['id'] as int?,
    type: WorkoutType.values.asNameMap()[r['type']] ?? WorkoutType.walk,
    start: DateTime.fromMillisecondsSinceEpoch(r['start_ms']! as int),
    end: DateTime.fromMillisecondsSinceEpoch(r['end_ms']! as int),
    movingMs: r['moving_ms']! as int,
    distanceM: (r['distance_m']! as num).toDouble(),
    steps: r['steps']! as int,
    ascentM: (r['ascent_m']! as num).toDouble(),
    kcal: (r['kcal']! as num).toDouble(),
    splitsMs: (jsonDecode(r['splits']! as String) as List).cast<int>(),
    segments: [
      for (final s in jsonDecode(r['route']! as String) as List)
        [for (final p in s as List) RoutePoint.fromJson(p as List)],
    ],
  );
}
