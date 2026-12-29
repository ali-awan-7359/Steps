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
import 'package:steps/logic/metrics.dart';
import 'package:steps/logic/plans.dart';
import 'package:steps/logic/recommend.dart';
import 'package:steps/main.dart';
import 'package:steps/services/backup.dart';
import 'package:steps/services/health_link.dart';
import 'package:steps/services/workout_tracker.dart';
import 'package:steps/ui/theme.dart';
import 'package:steps/ui/widgets/touch.dart';

import 'package:steps/logic/journey_map.dart';
import 'package:steps/logic/journeys.dart';
import 'package:steps/logic/win.dart';
import 'package:steps/ui/widgets/celebrate.dart';
import 'package:steps/ui/widgets/common.dart';
import 'package:steps/ui/screens/journeys.dart';
import 'package:steps/ui/widgets/edit_steps.dart';
import 'package:steps/ui/widgets/journey_scene.dart';
import 'package:steps/ui/widgets/rolling_number.dart';
import 'package:steps/ui/widgets/support.dart';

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

  test('an edited hour keeps counting and can be undone', () async {
    final now = DateTime.now(), hour = hourOf(now);
    source.rows.add(HourStat(hour, 400, 1000));
    await app.resume();
    await app.adjustSteps(hour, 600);
    expect(app.history.day(now).steps, 1000);
    expect(source.edits[hour.hour], 600);
    source.rows[0] = HourStat(hour, 450, 1100);
    await app.sync();
    expect(app.history.stepsAt(hour), 1050);
    await app.load();
    expect(app.history.totalSteps, 1050);

    // Emptying the hour does not swallow the steps that follow.
    await app.adjustSteps(hour, -1050);
    expect(app.history.totalSteps, 0);
    source.rows[0] = HourStat(hour, 470, 1200);
    await app.sync();
    expect(app.history.totalSteps, 20);

    final saved = await app.backup();
    await app.undoEdit(hour);
    expect(app.history.totalSteps, 470);
    await app.restore(saved);
    expect(app.history.totalSteps, 20);
  });

  testWidgets('steps are edited by date, time and number', (tester) async {
    final hour = hourOf(DateTime.now());
    app.history.merge([HourStat(hour, 437, 1000)]);
    await tester.pumpWidget(
      AppScope(
        state: app,
        child: MaterialApp(
          theme: buildTheme(0, Brightness.dark),
          home: Scaffold(
            body: Builder(
              builder: (c) => TextButton(
                onPressed: () => editSteps(c),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Today'), findsOneWidget);
    expect(find.text('437'), findsOneWidget);
    expect(
      find.textContaining('${hour.hour.toString().padLeft(2, '0')}:00 –'),
      findsOneWidget,
    );
    await tester.tap(find.text('+500'));
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(app.history.stepsAt(hour), 937);
  });

  test('water from the notification is stored once', () async {
    final now = DateTime.now();
    await app.resume();
    source.tapped = [
      WaterEntry(at: now, ml: 250),
      WaterEntry(at: now.add(const Duration(milliseconds: 1)), ml: 250),
    ];
    final again = [...source.tapped];
    await app.sync();
    expect(app.waterOn(now), 500);
    expect(source.waterMl, 500);
    expect(source.tapped, isEmpty);
    // As when the app is closed between storing and clearing.
    source.tapped = again;
    await app.load();
    await app.sync();
    expect(app.waterOn(now), 500);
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
    expect(app.celebration.value?.title, 'Goal reached');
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

  test('older health history is fetched once, when allowed', () async {
    health.history = true;
    await app.linkHealth();
    expect(health.from!.year, DateTime.now().year - 5);
    await app.syncHealth();
    expect(DateTime.now().difference(health.from!).inDays, lessThan(31));
  });

  test('the cloud backup is written, reports failure and restores', () async {
    final cloud = FakeCloud();
    final a = AppState(app.db, source, FakeReminders(), health, cloud);
    await a.load();
    await a.set('onboarded', '1');
    final yesterday = addDays(dayOf(DateTime.now()), -1);
    expect(await a.importDays({yesterday: 6000}), 6000);
    expect(await a.linkCloud(), isTrue);
    expect(a.cloudPlace, 'Google Drive');
    expect(a.cloudFailed, isFalse);
    final file = cloud.files.values.single;

    cloud.broken = true;
    await a.backUpToCloud();
    expect(a.cloudFailed, isTrue);

    await a.deleteEverything();
    await a.restore(file);
    expect(a.history.day(yesterday).steps, 6000);
    // The place is this phone's own, so a restored backup does not carry it.
    expect(a.cloudPlace, isNull);
  });

  testWidgets('tips are asked for once, after a week', (tester) async {
    final now = DateTime.now();
    await app.set('onboarded', '1');
    await app.resume();
    expect(app.askSupport(now), isFalse);
    expect(app.askSupport(now.add(const Duration(days: 8))), isTrue);

    await tester.pumpWidget(
      AppScope(
        state: app,
        child: MaterialApp(
          theme: buildTheme(0, Brightness.dark),
          home: const Scaffold(body: SupportCard(url: 'https://example.com')),
        ),
      ),
    );
    await tester.tap(find.byTooltip('Do not show again'));
    await tester.pumpAndSettle();
    expect(app.askSupport(now.add(const Duration(days: 8))), isFalse);
  });

  testWidgets('digits roll on to a new number', (tester) async {
    Future<void> show(String n) => tester.pumpWidget(
      MaterialApp(home: RollingNumber(n, style: const TextStyle(fontSize: 20))),
    );
    await show('999');
    await tester.pumpAndSettle();
    await show('1,002');
    await tester.pump(const Duration(milliseconds: 200));
    expect(tester.takeException(), isNull);
    await tester.pumpAndSettle();
    expect(find.text('1'), findsOneWidget);
    expect(find.text('0'), findsNWidgets(2));
    expect(find.text('2'), findsOneWidget);
    expect(find.bySemanticsLabel('1,002'), findsOneWidget);
  });

  test('reaching a stop on a journey is celebrated once', () async {
    final hour = hourOf(DateTime.now());
    await app.set('onboarded', '1');
    await app.set('celebrated', dayKey(DateTime.now()));
    await app.set('journey_start', dayKey(DateTime.now()));
    await app.set('journey', 'marathon');
    await app.resume();
    app.celebration.value = null;
    await app.adjustSteps(hour, 15000);
    expect(app.celebration.value, isNotNull);
    app.celebration.value = null;
    await app.adjustSteps(hour, 14000);
    expect(app.celebration.value?.title, 'Rafina');
    app.celebration.value = null;
    await app.adjustSteps(hour, 10);
    expect(app.celebration.value, isNull);
  });

  test('a journey walked to the end is remembered', () async {
    await app.set('onboarded', '1');
    await app.set('journey_start', dayKey(DateTime.now()));
    await app.set('journey', 'snowdon');
    await app.resume();
    expect(app.finishedJourneys, isEmpty);
    await app.adjustSteps(hourOf(DateTime.now()), 25000);
    expect(app.finishedJourneys, {'snowdon'});
    await app.set('journey', 'k2');
    expect(app.finishedJourneys, {'snowdon'});
  });

  testWidgets('every journey has its real ground', (tester) async {
    for (final j in Journey.all.where((j) => !j.onMoon)) {
      final m = (await tester.runAsync(() => JourneyMap.load(j)))!;
      expect(m.z, hasLength((m.cols + 1) * (m.rows + 1)), reason: j.id);
      expect(m.route.first.$3, 0, reason: j.id);
      expect(m.route.last.$3, closeTo(j.km, .01), reason: j.id);
      for (var i = 1; i < m.route.length; i++) {
        final (x, y, km) = m.route[i];
        expect(km, greaterThanOrEqualTo(m.route[i - 1].$3), reason: j.id);
        expect(x.abs(), lessThan(m.wide), reason: j.id);
        expect(y.abs(), lessThan(m.high), reason: j.id);
      }
    }
  });

  testWidgets('cards move only with the page in a fast scroll', (tester) async {
    tester.view.physicalSize = const Size(412, 892);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await app.set('onboarded', '1');
    app.celebration.value = null;
    await tester.pumpWidget(
      StepsApp(app: app, tracker: WorkoutTracker(app), updater: FakeUpdater()),
    );
    await tester.pumpAndSettle();
    final strays = <String>[];
    for (final tab in ['Today', 'Reports', 'Train', 'Wellbeing', 'You']) {
      await tester.tap(find.text(tab).last);
      await tester.pumpAndSettle();
      final list = find.byType(ListView).first;
      final scroll = tester
          .state<ScrollableState>(
            find.descendant(of: list, matching: find.byType(Scrollable)).first,
          )
          .position;
      Map<Element, double> tops() => {
        for (final e in find.byType(Panel).evaluate())
          e: tester.getTopLeft(find.byElementPredicate((x) => x == e)).dy,
      };
      for (final way in [-1.0, 1.0, -1.0, 1.0]) {
        await tester.fling(list, Offset(0, 300 * way), 5000);
        await tester.pump();
        var before = tops(), at = scroll.pixels;
        for (var i = 0; i < 90; i++) {
          await tester.pump(const Duration(milliseconds: 16));
          final after = tops(), now = scroll.pixels;
          // At either end the page itself stretches.
          final inside =
              now > scroll.minScrollExtent && now < scroll.maxScrollExtent;
          for (final MapEntry(key: e, value: y) in after.entries) {
            final was = before[e];
            if (was == null || !inside) continue;
            final stray = (y - was) - (at - now);
            if (stray.abs() > .5) {
              strays.add('$tab, frame $i: ${stray.toStringAsFixed(1)}');
            }
          }
          before = after;
          at = now;
        }
        await tester.pumpAndSettle();
      }
    }
    expect(strays, isEmpty);
  });

  testWidgets('a big win fills the screen and closes on a tap', (tester) async {
    final win = ValueNotifier<Win?>(null);
    addTearDown(win.dispose);
    var shared = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(0, Brightness.dark),
        home: Celebrate(
          win: win,
          onShare: () => shared++,
          child: const Scaffold(body: Text('Home')),
        ),
      ),
    );
    win.value = const Win('Goal reached', number: 8000, big: true);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 2500));
    expect(find.text('8,000'), findsOneWidget);
    await tester.tap(find.text('Keep walking'));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 700));
    expect(win.value, isNull);
    expect(find.text('Goal reached'), findsNothing);

    win.value = const Win('Goal reached', number: 8000, big: true);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 2500));
    await tester.tap(find.byTooltip('Share'));
    await tester.pumpAndSettle();
    expect(shared, 1);
    expect(win.value, isNull);
  });

  testWidgets('a journey opens, turns and starts', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    for (final j in Journey.all) {
      // Pictures are only decoded outside the test's own clock.
      await tester.runAsync(() => JourneyMap.load(j));
      await app.set('journey', null);
      await tester.pumpWidget(
        AppScope(
          state: app,
          child: MaterialApp(
            theme: buildTheme(0, Brightness.dark),
            home: JourneyScreen(j, key: ValueKey(j.id)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.drag(find.byType(JourneyScene), const Offset(90, 0));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: j.id);
      await tester.tap(find.text('Start this journey'));
      await tester.pumpAndSettle();
      expect(app.journey, j);
      expect(find.textContaining('Next: '), findsOneWidget);
    }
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
      expect(
        find.byWidgetPredicate((w) => w is RollingNumber && w.text == '3,000'),
        findsOneWidget,
      );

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

  testWidgets('setup recommends a goal and opens the app', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      StepsApp(app: app, tracker: WorkoutTracker(app), updater: FakeUpdater()),
    );
    Future<void> next(String label) async {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }

    await next('Let’s go');
    await tester.tap(find.byTooltip('More'));
    await tester.pumpAndSettle();
    expect(find.text('171 cm'), findsOneWidget);
    await next('Next');
    await next('Next');
    await tester.ensureVisible(find.text('Active'));
    await next('Active');
    await next('Next');
    final advice = recommendGoal(
      const BodyMetrics(heightCm: 171, weightKg: 70),
      Activity.active,
    ).steps;
    expect(find.text(fmtInt(advice)), findsOneWidget);
    await next('Start counting');
    expect(find.text('Today'), findsOneWidget);
    expect(app.onboarded, isTrue);
    expect(app.heightCm, 171);
    expect(app.history.goalOn(DateTime.now()), advice);
  });

  testWidgets('the ruler snaps to a mark after a fling', (tester) async {
    double? value;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(0, Brightness.dark),
        home: Scaffold(
          body: Ruler(
            value: 70,
            min: 25,
            max: 275,
            step: .5,
            format: (v) => v.toStringAsFixed(1),
            onChanged: (v) => value = v,
          ),
        ),
      ),
    );
    await tester.fling(find.byType(ListView), const Offset(-150, 0), 900);
    await tester.pumpAndSettle();
    expect(value, greaterThan(75));
    final pixels = tester
        .state<ScrollableState>(find.byType(Scrollable))
        .position
        .pixels;
    expect((pixels / 13 - (pixels / 13).round()).abs(), lessThan(.05));
    expect(find.text(value!.toStringAsFixed(1)), findsOneWidget);
  });

  testWidgets('finish needs a full hold', (tester) async {
    var done = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(0, Brightness.dark),
        home: Scaffold(
          body: HoldButton(label: 'Finish', onDone: () => done++),
        ),
      ),
    );
    await tester.tap(find.byType(HoldButton));
    await tester.pumpAndSettle();
    expect(done, 0);
    final hold = await tester.startGesture(
      tester.getCenter(find.byType(HoldButton)),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await hold.up();
    await tester.pumpAndSettle();
    expect(done, 1);
  });
}
