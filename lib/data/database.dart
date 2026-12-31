import 'package:sqflite/sqflite.dart';

import '../logic/dates.dart';
import 'models.dart';

/// All data the app owns, kept on the device.
class AppDatabase {
  AppDatabase._(this._db);

  final Database _db;

  /// Columns of every table, in the order used by backups.
  static const tables = {
    'hourly': ['hour', 'steps', 'active_ms', 'skipped'],
    'goals': ['day', 'goal'],
    'water': ['id', 'at', 'ml'],
    'weights': ['day', 'kg'],
    'workouts': [
      'id', 'type', 'start_ms', 'end_ms', 'moving_ms', 'distance_m', //
      'steps', 'ascent_m', 'kcal', 'splits', 'route',
    ],
    'settings': ['k', 'v'],
    'logs': ['id', 'kind', 'at', 'value', 'end_at'],
    'quests': ['day', 'quest', 'xp'],
    'edits': ['hour', 'steps'],
  };

  static const _version2 = [
    'CREATE TABLE logs(id INTEGER PRIMARY KEY, kind TEXT NOT NULL, '
        'at INTEGER NOT NULL, value REAL NOT NULL, end_at INTEGER NOT NULL)',
    'CREATE TABLE quests(day TEXT NOT NULL, quest TEXT NOT NULL, '
        'xp INTEGER NOT NULL, PRIMARY KEY(day, quest))',
  ];

  static const _version3 =
      'CREATE TABLE edits(hour INTEGER PRIMARY KEY, steps INTEGER NOT NULL)';

  static const _version4 =
      'ALTER TABLE hourly ADD COLUMN skipped INTEGER NOT NULL DEFAULT 0';

  static Future<AppDatabase> open([String path = 'steps.db']) async =>
      AppDatabase._(
        await openDatabase(
          path,
          version: 4,
          onUpgrade: (db, from, _) async {
            if (from < 2) {
              for (final sql in _version2) {
                await db.execute(sql);
              }
            }
            if (from < 3) await db.execute(_version3);
            if (from < 4) await db.execute(_version4);
          },
          onCreate: (db, _) async {
            for (final sql in [
              'CREATE TABLE hourly(hour INTEGER PRIMARY KEY, '
                  'steps INTEGER NOT NULL, active_ms INTEGER NOT NULL)',
              'CREATE TABLE goals(day TEXT PRIMARY KEY, goal INTEGER NOT NULL)',
              'CREATE TABLE water(id INTEGER PRIMARY KEY, '
                  'at INTEGER NOT NULL, ml INTEGER NOT NULL)',
              'CREATE TABLE weights(day TEXT PRIMARY KEY, kg REAL NOT NULL)',
              'CREATE TABLE workouts(id INTEGER PRIMARY KEY, '
                  'type TEXT NOT NULL, start_ms INTEGER NOT NULL, '
                  'end_ms INTEGER NOT NULL, moving_ms INTEGER NOT NULL, '
                  'distance_m REAL NOT NULL, steps INTEGER NOT NULL, '
                  'ascent_m REAL NOT NULL, kcal REAL NOT NULL, '
                  'splits TEXT NOT NULL, route TEXT NOT NULL)',
              'CREATE TABLE settings(k TEXT PRIMARY KEY, v TEXT NOT NULL)',
              ..._version2,
              _version3,
              _version4,
            ]) {
              await db.execute(sql);
            }
          },
        ),
      );

  Future<void> close() => _db.close();

  Future<List<HourStat>> hours() async => [
    for (final r in await _db.query('hourly'))
      HourStat(
        hourOf(DateTime.fromMillisecondsSinceEpoch(r['hour']! as int)),
        r['steps']! as int,
        r['active_ms']! as int,
        r['skipped']! as int,
      ),
  ];

  Future<void> putHours(List<HourStat> rows) async {
    final b = _db.batch();
    for (final h in rows) {
      b.insert('hourly', {
        'hour': h.hour.millisecondsSinceEpoch,
        'steps': h.steps,
        'active_ms': h.activeMs,
        'skipped': h.skipped ?? 0,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    }
    await b.commit(noResult: true);
  }

  /// Steps the user added to or took from an hour.
  Future<Map<DateTime, int>> edits() async => {
    for (final r in await _db.query('edits'))
      hourOf(DateTime.fromMillisecondsSinceEpoch(r['hour']! as int)):
          r['steps']! as int,
  };

  Future<void> putEdit(DateTime hour, int steps) => steps == 0
      ? _db.delete(
          'edits',
          where: 'hour = ?',
          whereArgs: [hour.millisecondsSinceEpoch],
        )
      : _db.insert('edits', {
          'hour': hour.millisecondsSinceEpoch,
          'steps': steps,
        }, conflictAlgorithm: ConflictAlgorithm.replace);

  Future<Map<DateTime, int>> goals() async => {
    for (final r in await _db.query('goals'))
      parseDay(r['day']! as String): r['goal']! as int,
  };

  Future<void> putGoal(DateTime day, int goal) => _db.insert('goals', {
    'day': dayKey(day),
    'goal': goal,
  }, conflictAlgorithm: ConflictAlgorithm.replace);

  Future<List<WaterEntry>> water() async => [
    for (final r in await _db.query('water', orderBy: 'at'))
      WaterEntry(
        id: r['id']! as int,
        at: DateTime.fromMillisecondsSinceEpoch(r['at']! as int),
        ml: r['ml']! as int,
      ),
  ];

  Future<WaterEntry> addWater(DateTime at, int ml) async => WaterEntry(
    id: await _db.insert('water', {'at': at.millisecondsSinceEpoch, 'ml': ml}),
    at: at,
    ml: ml,
  );

  Future<void> deleteWater(int id) =>
      _db.delete('water', where: 'id = ?', whereArgs: [id]);

  Future<List<WeightEntry>> weights() async => [
    for (final r in await _db.query('weights', orderBy: 'day'))
      WeightEntry(parseDay(r['day']! as String), (r['kg']! as num).toDouble()),
  ];

  Future<void> putWeight(DateTime day, double kg) => _db.insert('weights', {
    'day': dayKey(day),
    'kg': kg,
  }, conflictAlgorithm: ConflictAlgorithm.replace);

  Future<void> deleteWeight(DateTime day) =>
      _db.delete('weights', where: 'day = ?', whereArgs: [dayKey(day)]);

  Future<List<Workout>> workouts() async => [
    for (final r in await _db.query('workouts', orderBy: 'start_ms DESC'))
      Workout.fromRow(r),
  ];

  Future<void> addWorkout(Workout w) => _db.insert('workouts', w.toRow());

  Future<void> deleteWorkout(int id) =>
      _db.delete('workouts', where: 'id = ?', whereArgs: [id]);

  Future<List<LogEntry>> logs() async => [
    for (final r in await _db.query('logs', orderBy: 'at'))
      ?LogEntry.fromRow(r),
  ];

  Future<void> putLog(LogEntry e) => _db.insert(
    'logs',
    e.toRow(),
    conflictAlgorithm: ConflictAlgorithm.replace,
  );

  Future<void> deleteLog(int id) =>
      _db.delete('logs', where: 'id = ?', whereArgs: [id]);

  /// Finished quests as (day, quest id) with the XP they earned.
  Future<Map<(String, String), int>> quests() async => {
    for (final r in await _db.query('quests'))
      (r['day']! as String, r['quest']! as String): r['xp']! as int,
  };

  Future<void> putQuest(String day, String quest, int xp) => _db.insert(
    'quests',
    {'day': day, 'quest': quest, 'xp': xp},
    conflictAlgorithm: ConflictAlgorithm.ignore,
  );

  Future<Map<String, String>> settings() async => {
    for (final r in await _db.query('settings'))
      r['k']! as String: r['v']! as String,
  };

  Future<void> setSetting(String k, String? v) => v == null
      ? _db.delete('settings', where: 'k = ?', whereArgs: [k])
      : _db.insert('settings', {
          'k': k,
          'v': v,
        }, conflictAlgorithm: ConflictAlgorithm.replace);

  Future<Map<String, List<Map<String, Object?>>>> dump() async => {
    for (final t in tables.keys) t: await _db.query(t),
  };

  /// Replaces everything with [data], or changes nothing if a row is invalid.
  Future<void> restore(Map<String, List<Map<String, Object?>>> data) =>
      _db.transaction((tx) async {
        for (final t in tables.keys) {
          await tx.delete(t);
          final b = tx.batch();
          for (final row in data[t] ?? const <Map<String, Object?>>[]) {
            b.insert(t, row);
          }
          await b.commit(noResult: true);
        }
      });

  Future<void> wipe() => restore(const {});
}
