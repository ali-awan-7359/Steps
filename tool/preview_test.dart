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
import 'package:steps/logic/journey_map.dart';
import 'package:steps/logic/journeys.dart';
import 'package:steps/logic/plans.dart';
import 'package:steps/logic/recap.dart';
import 'package:steps/logic/story.dart';
import 'package:steps/logic/win.dart';
import 'package:steps/ui/screens/journeys.dart';
import 'package:steps/ui/screens/recap.dart';
import 'package:steps/ui/screens/share_story.dart';
import 'package:steps/ui/stories.dart';
import 'package:steps/ui/theme.dart';
import 'package:steps/ui/widgets/story_art.dart';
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

  Future<void> save(
    WidgetTester tester,
    String name, [
    double scale = 1.5,
  ]) async {
    final layer = tester.renderObject<RenderRepaintBoundary>(
      find.byKey(const Key('shot')),
    );
    await tester.runAsync(() async {
      final image = await layer.toImage(pixelRatio: scale);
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

  testWidgets('setup', (tester) async {
    final app = AppState(
      await AppDatabase.open(inMemoryDatabasePath),
      FakeSource(),
      FakeReminders(),
      FakeHealth(),
    );
    await app.load();
    await open(tester, app, 892);
    await save(tester, 'setup-0');
    for (var i = 1; i < 5; i++) {
      await tester.tap(find.text(i == 1 ? 'Let’s go' : 'Next'));
      await tester.pumpAndSettle();
      await save(tester, 'setup-$i');
    }
  });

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

  testWidgets('phone', (tester) async {
    final app = await demo();
    await open(tester, app, 892);
    await save(tester, 'phone-today');
    await tester.tap(find.byTooltip('Edit steps'));
    await tester.pumpAndSettle();
    await save(tester, 'phone-edit');
    Navigator.pop(tester.element(find.text('Save')));
    await tester.pumpAndSettle();
    for (final tab in ['Reports', 'Train', 'Wellbeing', 'You']) {
      await tester.tap(find.text(tab).last);
      await tester.pumpAndSettle();
      await save(tester, 'phone-${tab.toLowerCase()}');
    }
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Daily goal'));
    await tester.pumpAndSettle();
    await save(tester, 'phone-picker');
  });

  Future<void> maps(WidgetTester tester) => tester.runAsync(() async {
    for (final j in Journey.all) {
      await JourneyMap.load(j);
      await JourneyMap.load(j, small: true);
    }
  });

  testWidgets('journeys', (tester) async {
    await maps(tester);
    final app = await demo();
    await open(tester, app, 2600);
    await tester.tap(find.text('You').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Virtual journeys'));
    await tester.pumpAndSettle();
    await save(tester, 'journeys');
    tester.view.physicalSize = const Size(412, 892);
    await tester.pumpAndSettle();
    for (final j in Journey.all) {
      openJourney(tester.element(find.byType(Scaffold).last), j);
      await tester.pumpAndSettle();
      await save(tester, 'journey-${j.id}');
      await tester.pageBack();
      await tester.pumpAndSettle();
    }
  });

  testWidgets('flight', (tester) async {
    await maps(tester);
    final app = await demo();
    await open(tester, app, 892);
    for (final id in ['k2', 'manhattan', 'tongariro']) {
      openJourney(
        tester.element(find.byType(Scaffold).last),
        Journey.byId(id)!,
      );
      await tester.pump();
      for (var i = 0; i < 4; i++) {
        await tester.pump(Duration(milliseconds: i == 0 ? 600 : 1700));
        await save(tester, 'flight-$id-$i');
      }
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
    }
  });

  testWidgets('win', (tester) async {
    final app = await demo();
    await open(tester, app, 892);
    app.celebration.value = const Win(
      'Goal reached',
      number: 8214,
      detail: '4 days in a row\nWalk 1,500 steps after 6 pm, +40 XP',
      big: true,
    );
    await tester.pump();
    for (final (i, ms) in [380, 420, 1700].indexed) {
      await tester.pump(Duration(milliseconds: ms));
      await save(tester, 'win-${i + 1}');
    }
    await tester.pumpAndSettle();
    app.celebration.value = const Win(
      'Reach your water goal',
      detail: 'Quest done, +30 XP',
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1200));
    await save(tester, 'win-4');
    await tester.pumpAndSettle();
    await tester.drag(
      find.byType(SingleChildScrollView),
      const Offset(0, -420),
    );
    await tester.pumpAndSettle();
    await save(tester, 'win-5');
  });

  testWidgets('burst', (tester) async {
    final app = await demo();
    await open(tester, app, 892);
    await app.adjustSteps(hourOf(DateTime.now()), 38);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await save(tester, 'burst-1');
    await tester.pumpAndSettle();
    await app.adjustSteps(hourOf(DateTime.now()), 5200);
    await tester.pumpAndSettle();
    app.celebration.value = null;
    await tester.pumpAndSettle();
    await save(tester, 'burst-2');
    await tester.tap(find.byTooltip('Edit steps'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('+500'));
    await tester.tap(find.text('Save'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));
    await save(tester, 'burst-3');
    await tester.pumpAndSettle();
  });

  // The picture at the top of the README, made from the ones saved above.
  testWidgets('banner', (tester) async {
    const names = ['flight-k2-2', 'phone-today', 'win-3'];
    tester.view.physicalSize = const Size(1280, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final shots = [
      for (final n in names)
        MemoryImage(File('build/looks/$n.png').readAsBytesSync()),
    ];
    Widget phone(int i, double left, double top) => Positioned(
      left: left,
      top: top,
      width: 262,
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: onAccent,
          borderRadius: BorderRadius.circular(38),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(30),
          child: Image(image: shots[i]),
        ),
      ),
    );
    await tester.pumpWidget(
      RepaintBoundary(
        key: const Key('shot'),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildTheme(0, Brightness.dark),
          home: Scaffold(
            backgroundColor: accents.first.color,
            body: Stack(
              children: [
                const Positioned(
                  left: 64,
                  top: 168,
                  width: 430,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Steps',
                        style: TextStyle(
                          color: onAccent,
                          fontSize: 118,
                          height: 1,
                          fontVariations: wide,
                        ),
                      ),
                      SizedBox(height: 18),
                      Text(
                        'The step counter with nothing behind a paywall.',
                        style: TextStyle(
                          color: onAccent,
                          fontSize: 30,
                          height: 1.2,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                phone(0, 516, 150),
                phone(2, 984, 150),
                phone(1, 750, 48),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.runAsync(() async {
      for (final s in shots) {
        await precacheImage(s, tester.element(find.byType(Stack).first));
      }
    });
    await tester.pumpAndSettle();
    await save(tester, 'banner');
  });

  // Frames for the animation in the README, 20 per second.
  testWidgets('film', (tester) async {
    await maps(tester);
    final app = await demo();
    tester.view.physicalSize = const Size(412, 892);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var n = 0;
    Future<void> roll(int frames) async {
      for (var i = 0; i < frames; i++) {
        await tester.pump(const Duration(milliseconds: 50));
        await save(tester, 'film/${'${n++}'.padLeft(3, '0')}');
      }
    }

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
    await roll(30);
    for (var i = 0; i < 2; i++) {
      await tester.tapAt(const Offset(206, 260));
      await roll(14);
    }
    app.celebration.value = const Win(
      'Goal reached',
      number: 8214,
      detail: '4 days in a row\nWalk 1,500 steps after 6 pm, +40 XP',
      big: true,
    );
    await roll(36);
    for (final tab in ['Reports', 'Train', 'Wellbeing', 'You']) {
      await tester.tap(find.text(tab).last);
      await roll(20);
    }
    openJourney(
      tester.element(find.byType(Scaffold).last),
      Journey.byId('k2')!,
    );
    await roll(120);
    await tester.pageBack();
    await tester.pumpAndSettle();
    openJourney(tester.element(find.byType(Scaffold).last), Journey.all.last);
    await roll(70);
    await tester.pumpAndSettle();
  });

  testWidgets('week', (tester) async {
    final app = await demo();
    final now = DateTime.now(), today = dayOf(now);
    // An easier goal until today gives a long streak with a few rest days.
    app.history.goals[addDays(today, -200)] = 4000;
    final hour = hourOf(now.subtract(const Duration(hours: 1)));
    final n = app.history.rawAt(hour);
    app.history.merge([HourStat(hour, n + 312, n * 560, 312)]);
    await open(tester, app, 892);
    await save(tester, 'ride');
    await tester.tap(
      find.descendant(
        of: find.byType(AppBar),
        matching: find.byIcon(Icons.local_fire_department),
      ),
    );
    await tester.pumpAndSettle();
    await save(tester, 'streak');
    Navigator.pop(tester.element(find.textContaining('in hand')));
    await tester.pumpAndSettle();
    openRecap(
      tester.element(find.byType(Scaffold).last),
      addDays(weekStart(DateTime.now()), -7),
    );
    await tester.pumpAndSettle();
    for (var i = 0; i < 5; i++) {
      await save(tester, 'recap-${i + 1}');
      await tester.tapAt(const Offset(300, 400));
      await tester.pumpAndSettle();
    }
  });

  // Every story design at full size, for each colour of paper in turn.
  testWidgets('story', (tester) async {
    await maps(tester);
    final app = await demo();
    final now = DateTime.now();
    await app.setGoal(3000);
    final stories = {
      'day': dayStory(app),
      'week': weekStory(
        app,
        Recap(app.history, addDays(weekStart(now), -7), now),
      ),
      'streak-4': streakStory(4),
      'streak-37': streakStory(37),
      'streak-365': streakStory(365),
      'badge': badgeStory(app.awards[3]),
      'level': levelStory(app),
      'journey': journeyStory(app)!,
      for (final id in ['k2', 'moon', 'manhattan'])
        id: Story(
          name: id,
          over: 'I have walked to',
          big: Journey.byId(id)!.stops[2].name,
          under: '${Journey.byId(id)!.stops[2].km.round()} km',
          note: '${Journey.byId(id)!.name}, a virtual journey',
          words: '',
          journey: Journey.byId(id),
          doneKm: Journey.byId(id)!.stops[2].km,
        ),
    };
    final photo = MemoryImage(
      File('assets/journeys/k2.webp').readAsBytesSync(),
    );
    tester.view.physicalSize = StoryArt.size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final papers = Paper.all(accents.first);
    var n = 0;
    for (final MapEntry(key: id, value: story) in stories.entries) {
      for (final d in StoryDesign.of(story)) {
        if (d == StoryDesign.photo && id != 'day' && id != 'badge') continue;
        await tester.pumpWidget(
          MaterialApp(
            key: UniqueKey(),
            debugShowCheckedModeBanner: false,
            theme: buildTheme(0, Brightness.dark),
            home: RepaintBoundary(
              key: const Key('shot'),
              child: StoryArt(
                story,
                design: d,
                paper:
                    papers[switch ('$id-${d.name}') {
                      'day-dial' => 0,
                      'streak-37-tally' => 2,
                      'week-bars' => 3,
                      'level-medal' => 6,
                      _ when d == StoryDesign.place => 1,
                      _ => n++ % 4,
                    }],
                photo: photo,
              ),
            ),
          ),
        );
        await tester.runAsync(
          () => precacheImage(photo, tester.element(find.byType(StoryArt))),
        );
        await tester.pumpAndSettle();
        await save(tester, 'story/$id-${d.name}', 3);
      }
    }
    final icon = File(
      'android/app/src/main/res/mipmap-xxxhdpi/ic_launcher.png',
    );
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('steps/stories'),
      (_) async => {
        'save': true,
        'apps': [
          for (final n in ['Instagram', 'WhatsApp'])
            {'id': n, 'name': n, 'icon': icon.readAsBytesSync()},
        ],
      },
    );
    await open(tester, app, 892);
    openStory(tester.element(find.byType(Scaffold).last), stories['day']!);
    await tester.pumpAndSettle();
    await save(tester, 'story/screen');
  });

  testWidgets('light', (tester) async {
    final app = await demo(theme: 'light', accent: '3');
    await open(tester, app, 1400);
    await save(tester, '8-light');
    app.celebration.value = const Win(
      'Goal reached',
      number: 8214,
      detail: '4 days in a row\nWalk 1,500 steps after 6 pm, +40 XP',
      big: true,
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1100));
    await save(tester, '9-celebrate');
    await tester.pumpAndSettle();
  });
}
