// Pages must hold still when they open and move evenly when they scroll.
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:steps/app_state.dart';
import 'package:steps/data/database.dart';
import 'package:steps/data/models.dart';
import 'package:steps/logic/dates.dart';
import 'package:steps/logic/history.dart';
import 'package:steps/main.dart';
import 'package:steps/services/workout_tracker.dart';
import 'package:steps/ui/widgets/common.dart';
import 'package:steps/ui/widgets/touch.dart';

import 'fakes.dart';

const tabs = ['Reports', 'Train', 'Wellbeing', 'You', 'Today'];

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfiNoIsolate;

  late AppState app;
  late FakeSource source;

  /// The app after more than a year of walking.
  Future<void> open(WidgetTester tester) async {
    final now = DateTime.now(), rnd = math.Random(4);
    source = FakeSource();
    for (var d = 0; d < 400; d++) {
      final day = addDays(dayOf(now), -d);
      for (var h = d == 0 ? 0 : 7; h < (d == 0 ? now.hour + 1 : 21); h++) {
        final n = 200 + rnd.nextInt(900);
        source.rows.add(
          HourStat(DateTime(day.year, day.month, day.day, h), n, n * 560),
        );
      }
    }
    app = AppState(
      await AppDatabase.open(inMemoryDatabasePath),
      source,
      FakeReminders(),
      FakeHealth(),
    );
    addTearDown(() => app.db.close());
    await app.load();
    await app.set('onboarded', '1');
    await app.db.addWater(now, 900);
    await app.load();
    await app.resume();
    app.celebration.value = null;
    tester.view.physicalSize = const Size(412, 892);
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

  ScrollableState page(WidgetTester tester) =>
      tester.state(find.byType(Scrollable).first);

  testWidgets('a page is drawn once when it opens, then holds still', (
    tester,
  ) async {
    await open(tester);
    // Only the tab bar may still move.
    final end = tester.getRect(find.byType(GlideBar)).top.floor() * 412 * 4;
    Future<Uint8List> shot() async => (await tester.runAsync(() async {
      final image = await tester
          .renderObject<RenderRepaintBoundary>(find.byKey(const Key('shot')))
          .toImage();
      final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      image.dispose();
      return data!.buffer.asUint8List();
    }))!;
    for (final tab in tabs) {
      await tester.tap(find.text(tab).last);
      await tester.pump();
      final first = await shot();
      for (final wait in [16, 34, 100, 200, 400, 900]) {
        await tester.pump(Duration(milliseconds: wait));
        final next = await shot();
        var changed = 0;
        for (var i = 0; i < end; i++) {
          if (first[i] != next[i]) changed++;
        }
        expect(changed, 0, reason: '$tab changed within $wait ms more');
      }
      await tester.pumpAndSettle();
    }
  });

  testWidgets('a fling only ever slows down, and cards stay with the page', (
    tester,
  ) async {
    await open(tester);
    for (final tab in tabs) {
      await tester.tap(find.text(tab).last);
      await tester.pumpAndSettle();
      final p = page(tester).position, length = p.maxScrollExtent;
      final cards = find.byType(Panel, skipOffstage: false).evaluate().toList();
      List<double> tops() => [
        for (final e in cards)
          (e.renderObject! as RenderBox).localToGlobal(Offset.zero).dy,
      ];
      for (final speed in [2500.0, 12000.0]) {
        for (final way in [-1.0, 1.0]) {
          await tester.fling(
            find.byType(SingleChildScrollView).first,
            Offset(0, 300 * way),
            speed,
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 8));
          var at = p.pixels, y = tops(), v = double.infinity;
          for (var i = 0; i < 150; i++) {
            await tester.pump(const Duration(milliseconds: 8));
            final moved = p.pixels - at, now = tops();
            final where = '$tab at $speed, frame $i';
            expect(p.maxScrollExtent, length, reason: '$where: length');
            expect(moved.abs(), lessThan(v + .5), reason: '$where: speed');
            for (var c = 0; c < now.length; c++) {
              expect(y[c] - now[c], closeTo(moved, .01), reason: where);
            }
            v = moved.abs();
            at = p.pixels;
            y = now;
          }
          await tester.pumpAndSettle();
        }
      }
    }
  });

  testWidgets('new steps redraw a page once and leave its scroll alone', (
    tester,
  ) async {
    await open(tester);
    await tester.tap(find.text('Reports').last);
    await tester.pumpAndSettle();
    final position = page(tester).position;
    final theme = Theme.of(tester.element(find.byType(Panel).first));
    // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
    app.notifyListeners();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 8));
    expect(tester.binding.hasScheduledFrame, isFalse);
    expect(page(tester).position, same(position));
    expect(Theme.of(tester.element(find.byType(Panel).first)), same(theme));
  });

  testWidgets('new steps wait for the end of a scroll', (tester) async {
    await open(tester);
    await tester.tap(find.text('Reports').last);
    await tester.pumpAndSettle();
    final hold = await tester.startGesture(const Offset(200, 500));
    await hold.moveBy(const Offset(0, -80));
    await tester.pump();
    final before = app.history.totalSteps;
    source.rows.add(HourStat(hourOf(DateTime.now()), 5000, 60000));
    source.live.add(null);
    await tester.pump(const Duration(seconds: 3));
    expect(app.history.totalSteps, before);
    await hold.up();
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(app.history.totalSteps, greaterThan(before));
  });

  test('remembered streaks stay right after any change', () {
    final rnd = math.Random(7), h = StepHistory();
    final now = DateTime.now(), today = dayOf(now);
    for (var i = 0; i < 1500; i++) {
      final day = addDays(today, -rnd.nextInt(40));
      final hour = DateTime(day.year, day.month, day.day, rnd.nextInt(24));
      switch (rnd.nextInt(12)) {
        case 0:
          h.goals[day] = 2000 + rnd.nextInt(3000);
        case 1 || 2:
          h.setEdit(hour, rnd.nextInt(4000) - 2500);
        case _:
          h.merge([HourStat(hour, rnd.nextInt(4000), 1000)]);
      }
      var best = 0, run = 0, met = 0, rests = 0;
      for (final d in h.range(addDays(today, -45), addDays(today, 1))) {
        if (h.metGoal(d.day)) {
          met++;
          run++;
          if (run % 7 == 0 && rests < 2) rests++;
        } else if (d.day != today) {
          rests > 0 ? rests-- : run = 0;
        }
        best = math.max(best, run);
      }
      expect(
        (h.longestStreak(now), h.goalDays, h.currentStreak(now)),
        (best, met, run),
        reason: 'change $i',
      );
    }
  });
}
