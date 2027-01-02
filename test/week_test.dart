// Rest days, the weekly recap, rides and nudges.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:steps/app_state.dart';
import 'package:steps/data/database.dart';
import 'package:steps/data/models.dart';
import 'package:steps/logic/coach.dart';
import 'package:steps/logic/dates.dart';
import 'package:steps/logic/history.dart';
import 'package:steps/logic/recap.dart';
import 'package:steps/main.dart';
import 'package:steps/services/backup.dart';
import 'package:steps/services/reminders.dart';
import 'package:steps/services/workout_tracker.dart';
import 'package:steps/ui/screens/recap.dart';
import 'package:steps/ui/theme.dart';
import 'package:steps/ui/widgets/update_card.dart';

import 'fakes.dart';

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfiNoIsolate;
  final sunday = DateTime(2027, 1, 10, 19);

  /// Steps per day, the last one on [today].
  StepHistory historyOf(DateTime today, List<int> steps) {
    final h = StepHistory()..goals[DateTime(2020)] = 1000;
    h.merge([
      for (final (i, n) in steps.indexed)
        HourStat(
          addDays(
            dayOf(today),
            i + 1 - steps.length,
          ).add(const Duration(hours: 17)),
          n,
          n * 500,
        ),
    ]);
    return h;
  }

  group('rest days', () {
    final week = List.filled(7, 1000);
    test('seven goal days earn one, and a missed day uses it', () {
      final s = historyOf(sunday, [...week, 0, 1000, 5]).streak(sunday);
      expect((s.days, s.rests), (8, 0));
      expect(s.rested, {addDays(dayOf(sunday), -2)});
    });
    test('a second missed day ends the streak', () {
      final s = historyOf(sunday, [...week, 0, 0, 1000, 1000]).streak(sunday);
      expect((s.days, s.rests), (2, 0));
      expect(s.rested, isEmpty);
    });
    test('at most two are kept', () {
      final s = historyOf(sunday, [...week, ...week, ...week]).streak(sunday);
      expect((s.days, s.rests, s.untilNext), (21, 2, 7));
    });
    test('six goal days do not earn one', () {
      final h = historyOf(sunday, [...week.skip(1), 0, 1000]);
      expect(h.currentStreak(sunday), 1);
      expect(h.longestStreak(sunday), 6);
    });
  });

  group('recap', () {
    final h = historyOf(sunday, [
      ...List.filled(7, 500),
      1000, 0, 4000, 1500, 900, 2000, 1000, //
    ]);
    test('adds up one week', () {
      final r = Recap(h, weekStart(sunday), sunday);
      expect((r.total, r.before, r.goalDays), (10400, 3500, 5));
      expect(r.best.day.weekday, DateTime.wednesday);
      expect(r.change, 197);
    });
    test('is due from Sunday evening until Wednesday', () {
      final monday = weekStart(sunday);
      expect(Recap.due(h, sunday), monday);
      expect(Recap.due(h, DateTime(2027, 1, 10, 16)), null);
      expect(Recap.due(h, DateTime(2027, 1, 13, 12)), monday);
      expect(Recap.due(h, DateTime(2027, 1, 14, 12)), null);
      expect(Recap.due(StepHistory(), sunday), null);
    });
    test('puts distances into words', () {
      expect(asFarAs(.3), 'A good start');
      expect(asFarAs(12), '30 laps of a running track');
      expect(asFarAs(42.2), 'A whole marathon');
      expect(asFarAs(63.3), '1.5 marathons');
    });
  });

  test('nudges come at the usual time of each weekday', () {
    final h = historyOf(sunday, List.filled(40, 3000));
    expect(nudgeTimes(h, sunday), List.filled(7, 17 * 60));
    expect(nudgeTimes(StepHistory(), sunday), List.filled(7, 18 * 60));
  });

  group('rides', () {
    final hour = DateTime(2027, 1, 10, 9);
    test('are left out and can come back', () {
      final h = StepHistory()..merge([HourStat(hour, 1000, 500000, 400)]);
      expect(h.day(hour).steps, 600);
      expect(h.day(hour).activeMs, 300000);
      expect(h.skippedOn(hour), 400);
      // Another app knows nothing of the ride.
      h.merge([HourStat(hour, 1000, 500000)]);
      expect(h.day(hour).steps, 600);
      h.setEdit(hour, -100);
      expect(h.day(hour).steps, 500);
      h.merge([HourStat(hour, 1000, 500000, 0)]);
      expect(h.day(hour).steps, 900);
      expect(h.totalSteps, 900);
    });

    test('survive a restart, and old backups still open', () async {
      final db = await AppDatabase.open(inMemoryDatabasePath);
      await db.putHours([HourStat(hour, 1000, 500000, 400)]);
      expect((await db.hours()).single.skipped, 400);
      final text = await encodeBackup(db);
      expect(decodeBackup(text)['hourly']!.single['skipped'], 400);
      final old = jsonDecode(text) as Map;
      old['version'] = 3;
      ((old['data'] as Map)['hourly'] as List).single.remove('skipped');
      await db.restore(decodeBackup(jsonEncode(old)));
      expect((await db.hours()).single.skipped, 0);
      await db.close();
    });

    test('a database of version 1.4 is upgraded with its steps', () async {
      final dir = await Directory.systemTemp.createTemp('steps');
      final path = '${dir.path}/steps.db';
      final old = await openDatabase(
        path,
        version: 3,
        onCreate: (db, _) => db.execute(
          'CREATE TABLE hourly(hour INTEGER PRIMARY KEY, '
          'steps INTEGER NOT NULL, active_ms INTEGER NOT NULL)',
        ),
      );
      await old.insert('hourly', {
        'hour': hour.millisecondsSinceEpoch,
        'steps': 1234,
        'active_ms': 5,
      });
      await old.close();
      final db = await AppDatabase.open(path);
      final h = (await db.hours()).single;
      expect((h.steps, h.skipped), (1234, 0));
      await db.close();
      await dir.delete(recursive: true);
    });
  });

  testWidgets('a ride is shown and counted on request; the recap opens', (
    tester,
  ) async {
    final source = FakeSource(), now = DateTime.now();
    for (var d = 1; d < 20; d++) {
      source.rows.add(
        HourStat(
          addDays(dayOf(now), -d).add(const Duration(hours: 17)),
          9000,
          4500000,
          0,
        ),
      );
    }
    source.rows.add(HourStat(hourOf(now), 900, 400000, 312));
    final reminders = FakeReminders();
    final app = AppState(
      await AppDatabase.open(inMemoryDatabasePath),
      source,
      reminders,
      FakeHealth(),
    );
    addTearDown(() => app.db.close());
    await app.load();
    await app.set('onboarded', '1');
    await app.resume();
    app.celebration.value = null;
    expect(source.nudgeAt, isNotNull);
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await tester.pumpWidget(
      StepsApp(app: app, tracker: WorkoutTracker(app), updater: FakeUpdater()),
    );
    await tester.pumpAndSettle();
    expect(app.history.day(now).steps, 588);
    await tester.ensureVisible(find.text('Count them'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Count them'));
    await tester.pumpAndSettle();
    expect(app.history.day(now).steps, 900);
    expect(find.text('Count them'), findsNothing);

    await tester.tap(
      find.descendant(
        of: find.byType(AppBar),
        matching: find.byIcon(Icons.local_fire_department),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('2 rest days in hand'), findsOneWidget);
    Navigator.pop(tester.element(find.text('2 rest days in hand')));
    await tester.pumpAndSettle();

    openRecap(
      tester.element(find.byType(Scaffold).last),
      addDays(weekStart(now), -7),
    );
    await tester.pumpAndSettle();
    expect(find.text('63,000'), findsOneWidget);
    for (var i = 0; i < 4; i++) {
      await tester.tapAt(const Offset(250, 300));
      await tester.pumpAndSettle();
    }
    expect(find.text('My week in steps'), findsOneWidget);
    await tester.tapAt(const Offset(250, 300));
    await tester.pumpAndSettle();
    expect(find.byType(RecapScreen), findsNothing);
    reminders.opened.value = Reminders.recap;
    await tester.pumpAndSettle();
    expect(
      find.byType(RecapScreen),
      Recap.due(app.history, now) == null ? findsNothing : findsOneWidget,
    );
  });

  testWidgets('a new version is announced once', (tester) async {
    final app = AppState(
      await AppDatabase.open(inMemoryDatabasePath),
      FakeSource(),
      FakeReminders(),
      FakeHealth(),
    );
    addTearDown(() => app.db.close());
    await app.load();
    await app.set('onboarded', '1');
    final updater = FakeUpdater();
    await tester.pumpWidget(
      StepsApp(app: app, tracker: WorkoutTracker(app), updater: updater),
    );
    await tester.pumpAndSettle();
    final sheet = find.byType(BottomSheet);
    updater.find('9.0.0');
    await tester.pumpAndSettle();
    expect(updater.heard, '9.0.0');
    expect(
      find.descendant(of: sheet, matching: find.text('Update now')),
      findsOneWidget,
    );
    await tester.tap(find.descendant(of: sheet, matching: find.text('Later')));
    await tester.pumpAndSettle();
    expect(sheet, findsNothing);
    // It waits on the Today screen from now on.
    expect(find.text('Version 9.0.0 is ready'), findsOneWidget);
    updater.find('9.0.0');
    await tester.pumpAndSettle();
    expect(sheet, findsNothing);
    updater.find('9.0.1');
    await tester.pumpAndSettle();
    expect(sheet, findsOneWidget);
  });

  testWidgets('Samsung phones are told about Auto Blocker', (tester) async {
    final updater = FakeUpdater();
    addTearDown(updater.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(0, Brightness.dark),
        home: Scaffold(body: UpdateCard(updater)),
      ),
    );
    updater.find('9.0.0');
    await tester.pump();
    expect(find.textContaining('Auto Blocker'), findsNothing);
    updater
      ..autoBlocker = true
      ..find('9.0.0');
    await tester.pump();
    expect(find.textContaining('Auto Blocker'), findsOneWidget);
    expect(find.text('Open security settings'), findsOneWidget);
    expect(find.text('Update now'), findsOneWidget);
  });
}
