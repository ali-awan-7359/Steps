import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:steps/app_state.dart';
import 'package:steps/data/database.dart';
import 'package:steps/data/models.dart';
import 'package:steps/logic/dates.dart';
import 'package:steps/logic/coach.dart';
import 'package:steps/logic/plans.dart';
import 'package:steps/main.dart';
import 'package:steps/services/backup.dart';
import 'package:steps/services/health_link.dart';
import 'package:steps/services/workout_tracker.dart';

import 'fakes.dart';

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfiNoIsolate;

  late AppState app;
  late FakeSource source;
  late FakeHealth health;

  setUp(() async {
    source = FakeSource();
    health = FakeHealth();
    app = AppState(
      await AppDatabase.open(inMemoryDatabasePath),
      source,
      FakeReminders(),
      health,
    );
    await app.load();
  });
  tearDown(() => app.db.close());

  test('steps survive a reload and are not counted twice', () async {
    final hour = hourOf(DateTime.now());
    source.rows.add(HourStat(hour, 400, 1000));
    await app.resume();
    await app.sync();
    expect(app.history.totalSteps, 400);
    source.rows[0] = HourStat(hour, 450, 1100);
    await app.sync();
    await app.load();
    expect(app.history.day(DateTime.now()).steps, 450);
  });

  test('a backup restores everything', () async {
    final now = DateTime.now();
    source.rows.add(HourStat(hourOf(now), 400, 1000));
    await app.resume();
    await app.setGoal(9000);
    await app.addWater(300);
    await app.setWeight(dayOf(now), 81.5);
    await app.set('onboarded', '1');
    await app.addWorkout(
      Workout(
        type: WorkoutType.run,
        start: now,
        end: now,
        movingMs: 5000,
        distanceM: 12.5,
        steps: 20,
        ascentM: 1,
        kcal: 2,
        splitsMs: const [4000],
        segments: const [
          [RoutePoint(1.5, 2.5, 3, 4), RoutePoint(1.6, 2.6, 3, 5)],
        ],
      ),
    );
    final saved = await app.backup();
    await app.deleteEverything();
    expect(app.history.totalSteps, 0);
    expect(app.onboarded, isFalse);

    await app.restore(saved);
    expect(app.history.totalSteps, 400);
    expect(app.history.goalOn(now), 9000);
    expect(app.waterOn(now), 300);
    expect(app.weightKg, 81.5);
    expect(app.workouts.single.segments.single.last.lat, 1.6);
    expect(app.workouts.single.splitsMs, [4000]);
    expect(source.goal, 9000);
  });

  test('a bad backup is refused and changes nothing', () async {
    await app.addWater(300);
    for (final bad in [
      'nonsense',
      '{}',
      jsonEncode({'format': 'steps-backup', 'version': 99, 'data': {}}),
      jsonEncode({
        'format': 'steps-backup',
        'version': 1,
        'data': {
          'water': [
            {'id': 1},
          ],
        },
      }),
    ]) {
      expect(() => decodeBackup(bad), throwsFormatException);
      await expectLater(app.restore(bad), throwsFormatException);
    }
    expect(app.waterOn(DateTime.now()), 300);
  });

  test('version 1.0 data survives the upgrade', () async {
    final dir = await Directory.systemTemp.createTemp('steps');
    addTearDown(() => dir.delete(recursive: true));
    final path = '${dir.path}/old.db';
    final old = await openDatabase(
      path,
      version: 1,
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
        ]) {
          await db.execute(sql);
        }
      },
    );
    final hour = hourOf(DateTime.now());
    await old.insert('hourly', {
      'hour': hour.millisecondsSinceEpoch,
      'steps': 1234,
      'active_ms': 5,
    });
    await old.insert('settings', {'k': 'onboarded', 'v': '1'});
    await old.close();

    final upgraded = AppState(
      await AppDatabase.open(path),
      source,
      FakeReminders(),
      health,
    );
    await upgraded.load();
    expect(upgraded.history.totalSteps, 1234);
    expect(upgraded.onboarded, isTrue);
    await upgraded.putLog(
      LogEntry(kind: LogKind.mood, at: DateTime.now(), value: 4),
    );
    expect(upgraded.logsOf(LogKind.mood), hasLength(1));
    await upgraded.db.close();
  });

  test('quests and the goal are rewarded once', () async {
    await app.set('onboarded', '1');
    await app.setGoal(500);
    source.rows.add(HourStat(hourOf(DateTime.now()), 40000, 3600000));
    await app.addWater(5000);
    await app.putLog(
      LogEntry(kind: LogKind.mood, at: DateTime.now(), value: 5),
    );
    await app.resume();
    expect(app.celebration.value, 'Goal reached!');
    final finished = app.questsFinished;
    expect(finished, greaterThan(0));
    app.celebration.value = null;
    await app.sync();
    await app.load();
    await app.resume();
    expect(app.questsFinished, finished);
    expect(app.celebration.value, isNull);
  });

  test('health history fills gaps and is not repeated', () async {
    final now = DateTime.now(), today = dayOf(now);
    source.rows.add(HourStat(hourOf(now), 300, 0));
    await app.resume();
    await app.setWeight(today, 80);
    final night = LogEntry(
      kind: LogKind.sleep,
      at: addDays(today, -1).add(const Duration(hours: 23)),
      end: today.add(const Duration(hours: 7)),
    );
    health.data = HealthData(
      [HourStat(addDays(today, -3).add(const Duration(hours: 9)), 7000, 0)],
      [WeightEntry(now, 99), WeightEntry(addDays(now, -4), 82)],
      [night],
    );
    expect(await app.linkHealth(), isTrue);
    await app.syncHealth();
    expect(app.history.totalSteps, 7300);
    expect(app.weights.map((w) => w.kg), [82, 80]);
    expect(app.logsOf(LogKind.sleep), hasLength(1));
    expect(health.written.every((h) => h.steps == 300), isTrue);
  });

  test('a plan moves on when its session is finished', () async {
    final plan = TrainingPlan.all.first;
    await app.startPlan(plan);
    await app.finishSession(SessionPlan.presets.first);
    expect(app.planDone, 0);
    await app.finishSession(plan.sessions.first);
    expect(app.nextSession, same(plan.sessions[1]));
  });

  test('indoor workout counts only steps taken while running', () async {
    final hour = hourOf(DateTime.now());
    source.rows.add(HourStat(hour, 1000, 0));
    await app.resume();
    final t = WorkoutTracker(app);
    await t.start(WorkoutType.walk, noGps: true);
    source.rows[0] = HourStat(hour, 1200, 0);
    await t.pause();
    source.rows[0] = HourStat(hour, 1500, 0);
    await t.resume();
    source.rows[0] = HourStat(hour, 1550, 0);
    await t.finish(save: true);
    expect(app.workouts.single.steps, 250);
    expect(t.status, TrackerStatus.idle);
  });

  for (final (name, size, scale) in [
    ('phone', const Size(412, 915), 1.0),
    ('small phone, large text', const Size(360, 640), 1.5),
  ]) {
    testWidgets('every tab lays out: $name', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);

      final today = dayOf(DateTime.now());
      for (var i = 0; i < 30; i++) {
        source.rows.add(
          HourStat(
            addDays(today, -i).add(const Duration(hours: 8)),
            3000 + i * 200,
            600000,
          ),
        );
      }
      await app.set('onboarded', '1');
      await app.set('journey', 'camino');
      await app.setWeight(addDays(today, -5), 80);
      await app.setWeight(today, 79);
      await tester.pumpWidget(
        StepsApp(
          app: app,
          tracker: WorkoutTracker(app),
          updater: FakeUpdater(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('3,000'), findsWidgets);

      for (final tab in ['Reports', 'Train', 'Wellbeing', 'You']) {
        await tester.tap(find.text(tab).last);
        await tester.pumpAndSettle();
        for (var i = 0; i < 5; i++) {
          await tester.drag(find.byType(ListView), const Offset(0, -500));
          await tester.pumpAndSettle();
        }
      }
      await tester.tap(find.byTooltip('Settings'));
      await tester.pumpAndSettle();
      for (var i = 0; i < 5; i++) {
        await tester.drag(find.byType(ListView).last, const Offset(0, -500));
        await tester.pumpAndSettle();
      }
    });
  }

  testWidgets('onboarding saves the profile and opens the app', (tester) async {
    tester.view.physicalSize = const Size(412, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      StepsApp(app: app, tracker: WorkoutTracker(app), updater: FakeUpdater()),
    );
    await tester.tap(find.text('Start counting'));
    await tester.pumpAndSettle();
    expect(find.text('Today'), findsOneWidget);
    expect(app.onboarded, isTrue);
    expect(app.weightKg, 70);
  });
}
