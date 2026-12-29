import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:steps/app_state.dart';
import 'package:steps/data/database.dart';
import 'package:steps/data/models.dart';
import 'package:steps/logic/dates.dart';
import 'package:steps/logic/metrics.dart';
import 'package:steps/main.dart';
import 'package:steps/services/backup.dart';
import 'package:steps/services/reminders.dart';
import 'package:steps/services/step_source.dart';
import 'package:steps/services/workout_tracker.dart';

class FakeSource implements StepSource {
  final rows = <HourStat>[];
  bool granted = true;
  final live = StreamController<void>.broadcast();
  int? goal;

  @override
  bool get canPause => true;
  @override
  bool get hasBatterySetting => true;
  @override
  bool get runsInBackground => true;
  @override
  Stream<void> get changes => live.stream;
  @override
  Future<bool> available() async => true;
  @override
  Future<bool> hasPermission() async => granted;
  @override
  Future<bool> requestPermission() async => granted = true;
  @override
  Future<List<HourStat>> hourly(DateTime from) async => [
    for (final r in rows)
      if (!r.hour.isBefore(from)) r,
  ];
  @override
  Future<void> configure({
    required int goal,
    required BodyMetrics body,
    required bool imperial,
  }) async => this.goal = goal;
  @override
  Future<bool> isPaused() async => false;
  @override
  Future<bool> batteryUnrestricted() async => true;
  @override
  Future<void> reset() async => rows.clear();
  @override
  Future<void> start() async {}
  @override
  Future<void> setPaused(bool v) async {}
  @override
  Future<void> keepAwake(bool v) async {}
  @override
  Future<void> requestBatteryUnrestricted() async {}
  @override
  Future<void> openSettings() async {}
}

class FakeReminders implements Reminders {
  @override
  Future<void> init() async {}
  @override
  Future<bool> requestPermission() async => true;
  @override
  Future<void> cue(String title, String body) async {}
  @override
  Future<void> schedule({
    required int? walkAt,
    required bool water,
    required DateTime now,
  }) async {}
  @override
  Future<void> cancelAll() async {}
}

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfiNoIsolate;

  late AppState app;
  late FakeSource source;

  setUp(() async {
    source = FakeSource();
    app = AppState(
      await AppDatabase.open(inMemoryDatabasePath),
      source,
      FakeReminders(),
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
      await tester.pumpWidget(StepsApp(app: app, tracker: WorkoutTracker(app)));
      await tester.pumpAndSettle();
      expect(find.text('3,000'), findsWidgets);

      for (final tab in ['Reports', 'Workouts', 'Health', 'You']) {
        await tester.tap(find.text(tab).last);
        await tester.pumpAndSettle();
        await tester.drag(find.byType(ListView), const Offset(0, -500));
        await tester.pumpAndSettle();
      }
    });
  }

  testWidgets('onboarding saves the profile and opens the app', (tester) async {
    tester.view.physicalSize = const Size(412, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(StepsApp(app: app, tracker: WorkoutTracker(app)));
    await tester.tap(find.text('Start counting'));
    await tester.pumpAndSettle();
    expect(find.text('Today'), findsOneWidget);
    expect(app.onboarded, isTrue);
    expect(app.weightKg, 70);
  });
}
