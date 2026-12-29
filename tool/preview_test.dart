// Draws the screens with made-up data into build/looks:
//   flutter test tool/preview_test.dart
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:steps/app_state.dart';
import 'package:steps/data/database.dart';
import 'package:steps/data/models.dart';
import 'package:steps/logic/dates.dart';
import 'package:steps/logic/plans.dart';
import 'package:steps/main.dart';
import 'package:steps/services/workout_tracker.dart';

import '../test/fakes.dart';

Future<AppState> demo({String theme = 'dark', String accent = '0'}) async {
  final now = DateTime.now(), today = dayOf(now), rnd = math.Random(4);
  final source = FakeSource();
  const shape = [
    0,
    0,
    0,
    0,
    0,
    0,
    2,
    8,
    12,
    4,
    3,
    5,
    9,
    6,
    3,
    4,
    7,
    14,
    11,
    6,
    4,
    2,
    1,
    0,
  ]; //
  for (var d = 0; d < 150; d++) {
    final day = addDays(today, -d), size = 45 + rnd.nextInt(70);
    for (var h = 0; h < 24; h++) {
      if (d == 0 && h > now.hour || shape[h] == 0 || d % 11 == 7) continue;
      final n = shape[h] * size + rnd.nextInt(60);
      source.rows.add(
        HourStat(DateTime(day.year, day.month, day.day, h), n, n * 560),
      );
    }
  }
  final app = AppState(
    await AppDatabase.open(inMemoryDatabasePath),
    source,
    FakeReminders(),
    FakeHealth(),
  );
  await app.load();
  await app.set('theme', theme);
  await app.set('accent', accent);
  await app.set('journey_start', dayKey(addDays(today, -40)));
  await app.set('journey', 'camino');
  await app.setGoal(8000);
  await app.startPlan(TrainingPlan.byId('run5k'));
  await app.set('plan_done', '7');
  for (var i = 6; i >= 0; i--) {
    await app.setWeight(addDays(today, -i * 6), 80 - (6 - i) * .6);
    await app.db.addWater(addDays(now, -i), 900 + rnd.nextInt(1300));
    await app.putLog(
      LogEntry(
        kind: LogKind.mood,
        at: addDays(now, -i),
        value: 3.0 + rnd.nextInt(3),
      ),
    );
    await app.putLog(
      LogEntry(
        kind: LogKind.sleep,
        at: addDays(today, -i - 1).add(const Duration(hours: 23)),
        end: addDays(today, -i).add(Duration(hours: 6, minutes: 9 * i)),
      ),
    );
  }
  await app.putLog(
    LogEntry(
      kind: LogKind.fast,
      at: now.subtract(const Duration(hours: 9, minutes: 20)),
      value: 14,
    ),
  );
  await app.putLog(LogEntry(kind: LogKind.heart, at: now, value: 62));
  for (var i = 0; i < 3; i++) {
    final start = addDays(now, -i * 2 - 1);
    await app.db.addWorkout(
      Workout(
        type: WorkoutType.values[i],
        start: start,
        end: start.add(const Duration(minutes: 32)),
        movingMs: 1900000,
        distanceM: 3200.0 + i * 900,
        steps: 4100,
        ascentM: 34,
        kcal: 180,
        splitsMs: const [560000, 590000, 575000],
        segments: [
          [
            for (var k = 0; k < 60; k++)
              RoutePoint(
                51.5 + .004 * math.sin(k / 9 + i) + k * .00003,
                -.1 + .006 * math.cos(k / 7),
                20,
                start.millisecondsSinceEpoch + k * 30000,
              ),
          ],
        ],
      ),
    );
  }
  await app.set('onboarded', '1');
  await app.load();
  await app.resume();
  app.celebration.value = null;
  return app;
}

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfiNoIsolate;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final fonts =
        jsonDecode(await rootBundle.loadString('FontManifest.json')) as List;
    for (final f in fonts) {
      final loader = FontLoader('${f['family']}');
      for (final a in f['fonts'] as List) {
        loader.addFont(rootBundle.load('${a['asset']}'));
      }
      await loader.load();
    }
  });

  Future<void> save(WidgetTester tester, String name) async {
    final layer = tester.renderObject<RenderRepaintBoundary>(
      find.byKey(const Key('shot')),
    );
    await tester.runAsync(() async {
      final image = await layer.toImage(pixelRatio: 1.5);
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      File('build/looks/$name.png')
        ..createSync(recursive: true)
        ..writeAsBytesSync(png!.buffer.asUint8List());
    });
  }

  Future<void> open(WidgetTester tester, AppState app, double height) async {
    tester.view.physicalSize = Size(412, height);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      RepaintBoundary(
        key: const Key('shot'),
        child: StepsApp(
          app: app,
          tracker: WorkoutTracker(app),
          updater: FakeUpdater(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('dark', (tester) async {
    final app = await demo();
    await open(tester, app, 2050);
    await save(tester, '1-today');
    for (final (i, tab) in ['Reports', 'Train', 'Wellbeing', 'You'].indexed) {
      await tester.tap(find.text(tab).last);
      await tester.pumpAndSettle();
      await save(tester, '${i + 2}-${tab.toLowerCase()}');
    }
    await tester.tap(find.text('See all badges'));
    await tester.pumpAndSettle();
    await save(tester, '6-badges');
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await save(tester, '7-settings');
  });

  testWidgets('light', (tester) async {
    final app = await demo(theme: 'light', accent: '3');
    await open(tester, app, 1400);
    await save(tester, '8-light');
    app.celebration.value = 'Goal reached!';
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1100));
    await save(tester, '9-celebrate');
    await tester.pumpAndSettle();
  });
}
