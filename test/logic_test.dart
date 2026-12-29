import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:steps/data/models.dart';
import 'package:steps/logic/coach.dart';
import 'package:steps/logic/dates.dart';
import 'package:steps/logic/history.dart';
import 'package:steps/logic/import_steps.dart';
import 'package:steps/logic/journeys.dart';
import 'package:steps/logic/metrics.dart';
import 'package:steps/logic/plans.dart';
import 'package:steps/logic/quests.dart';
import 'package:steps/logic/recommend.dart';
import 'package:steps/logic/route_recorder.dart';
import 'package:steps/services/download.dart';
import 'package:steps/services/updater.dart';
import 'package:steps/ui/widgets/bar_chart.dart';

StepHistory historyOf(DateTime lastDay, List<int> steps) {
  final h = StepHistory()..goals[DateTime(2020)] = 1000;
  h.merge([
    for (final (i, s) in steps.indexed)
      HourStat(
        addDays(lastDay, i - steps.length + 1).add(const Duration(hours: 9)),
        s,
        s * 500,
      ),
  ]);
  return h;
}

void main() {
  final now = DateTime(2026, 6, 17, 15); // A Wednesday.
  final today = dayOf(now);

  group('history', () {
    test('merging the same reading twice counts it once', () {
      final h = StepHistory();
      final hour = DateTime(2026, 6, 17, 9);
      expect(h.merge([HourStat(hour, 500, 1000)]), hasLength(1));
      expect(h.merge([HourStat(hour, 500, 1000)]), isEmpty);
      h.merge([HourStat(hour, 300, 0)]);
      expect(h.day(now).steps, 500);
      h.merge([HourStat(hour, 800, 2000)]);
      expect(h.day(now).steps, 800);
      expect(h.day(now).activeMs, 2000);
      expect(h.totalSteps, 800);
    });

    test('an unfinished today does not break the streak', () {
      expect(historyOf(today, [1200, 1500, 10]).currentStreak(now), 2);
      expect(historyOf(today, [1200, 1500, 1000]).currentStreak(now), 3);
      expect(historyOf(today, [1200, 0, 1000]).currentStreak(now), 1);
    });

    test('longest streak is found in the past', () {
      expect(
        historyOf(today, [2000, 2000, 2000, 0, 2000]).longestStreak(now),
        3,
      );
    });

    test('changing the goal leaves earlier days alone', () {
      final h = historyOf(today, [1200, 1200]);
      h.goals[today] = 5000;
      expect(h.metGoal(addDays(today, -1)), isTrue);
      expect(h.metGoal(today), isFalse);
      expect(h.goalOn(DateTime(2019)), 1000);
    });
  });

  group('coach', () {
    test('suggests a goal from the recent median', () {
      final h = historyOf(addDays(today, -1), List.filled(10, 6000));
      expect(suggestGoal(h, now), 6500);
      h.goals[today] = 6500;
      expect(suggestGoal(h, now), isNull);
    });

    test('needs a week of data', () {
      expect(suggestGoal(historyOf(today, [9000, 9000]), now), isNull);
    });

    test('compares like with like in the week insight', () {
      final h = historyOf(addDays(today, -1), List.filled(9, 1000));
      expect(
        insights(h, now).first,
        'You are level with this point last week.',
      );
    });

    test('session stages switch and end on time', () {
      final p = SessionPlan.intervals('t', 60, 120, 2);
      expect(p.totalSec, 360);
      expect(p.at(0)!.stage.effort, Effort.brisk);
      expect(p.at(59)!.remainingSec, 1);
      expect(p.at(60)!.stage.effort, Effort.easy);
      expect(p.at(180)!.index, 2);
      expect(p.at(300)!.next, isNull);
      expect(p.at(360), isNull);
    });

    test('every plan is complete and builds up', () {
      for (final p in TrainingPlan.all) {
        expect(p.sessions.length, p.weeks * p.perWeek);
        expect(
          p.sessions.every((s) => s.stages.every((x) => x.seconds > 0)),
          isTrue,
        );
        expect(
          p.sessions.last.totalSec,
          greaterThan(p.sessions.first.totalSec),
        );
      }
      final last = TrainingPlan.byId('run5k')!.sessions.last;
      expect(last.stages.map((s) => s.seconds), [300, 1800, 300]);
    });

    test('pace compares with a usual day at this time', () {
      final h = historyOf(addDays(today, -1), [1000, 1000, 1000, 1000]);
      expect(paceReport(h, now)!.differenceAt(now), -1000);
      h.merge([HourStat(today.add(const Duration(hours: 8)), 1500, 0)]);
      final r = paceReport(h, now)!;
      expect(r.differenceAt(now), 500);
      expect(r.projected, 1500);
      expect(r.today, hasLength(16));
      expect(paceReport(historyOf(today, [5]), now), isNull);
    });
  });

  group('recommended goal', () {
    GoalAdvice advice(double cm, double kg, Activity a) =>
        recommendGoal(BodyMetrics(heightCm: cm, weightKg: kg), a);

    test('fits height, weight and activity', () {
      expect(advice(175, 70, Activity.light).steps, 7000);
      expect(
        advice(155, 55, Activity.light).steps,
        greaterThan(advice(190, 80, Activity.light).steps),
      );
      expect(
        advice(175, 100, Activity.light).steps,
        lessThan(advice(175, 70, Activity.light).steps),
      );
      expect(advice(175, 100, Activity.light).gentle, isTrue);
      var last = 0;
      for (final a in Activity.values) {
        expect(advice(175, 70, a).steps, greaterThan(last));
        last = advice(175, 70, a).steps;
      }
    });

    test('stays sensible for every body', () {
      for (var cm = 100.0; cm <= 240; cm += 10) {
        for (var kg = 25.0; kg <= 275; kg += 25) {
          for (final a in Activity.values) {
            expect(advice(cm, kg, a).steps, inInclusiveRange(4000, 13000));
          }
        }
      }
    });
  });

  group('import', () {
    final now = DateTime(2026, 12, 29, 15);
    Map<DateTime, int> read(String csv) =>
        readStepsFile(Uint8List.fromList(utf8.encode(csv)), now: now);

    test('reads our own export', () {
      expect(read('date,steps,goal\n2026-12-27,8576,8000\n'), {
        DateTime(2026, 12, 27): 8576,
      });
    });

    test('adds up parts of a day, but not repeats', () {
      expect(
        read(
          'Start time;Steps\n2026-12-27 08:00;1.200\n'
          '2026-12-27 09:00;300\n2026-12-27 09:00;300\n',
        ),
        {DateTime(2026, 12, 27): 1500},
      );
    });

    test('works out the order of day and month', () {
      expect(read('Date,Steps\n12/27/2026,"8,576"\n').keys, [
        DateTime(2026, 12, 27),
      ]);
      expect(read('Date,Steps\n27/12/2026,8576\n').keys, [
        DateTime(2026, 12, 27),
      ]);
      expect(
        read('Date,Steps\n03/04/2026,1\n03/05/2026,2\n03/06/2026,3\n').keys,
        [for (var d = 4; d < 7; d++) DateTime(2026, 3, d)],
      );
      expect(read('Day,Steps\n"Sun, Dec 27, 2026",70\n').keys, [
        DateTime(2026, 12, 27),
      ]);
    });

    test('reads a Samsung Health zip and ignores its other files', () {
      final day = DateTime.utc(2026, 12, 27).millisecondsSinceEpoch;
      final zip = Archive();
      void file(String name, String text) =>
          zip.addFile(ArchiveFile.string(name, text));
      file(
        'com.samsung.shealth.step_daily_trend.20261229.csv',
        'com.samsung.shealth.step_daily_trend,6312001,3\n'
            'source_type,count,day_time\n0,4000,$day,\n-2,9000,$day,\n',
      );
      file('com.samsung.shealth.exercise.csv', 'count,start_time\n5,$day\n');
      file('a.json', '{}');
      file('b.json', '{}');
      expect(
        readStepsFile(Uint8List.fromList(ZipEncoder().encode(zip)), now: now),
        {DateTime(2026, 12, 27): 9000},
      );
    });

    test('refuses files without steps', () {
      expect(() => read('name,age\nA,3\n'), throwsFormatException);
      expect(() => read('Date,Steps\n2030-01-01,5\n'), throwsFormatException);
    });

    test('tops days up once and leaves today alone', () {
      final h = StepHistory();
      final day = DateTime(2026, 12, 27);
      h.merge([HourStat(DateTime(2026, 12, 27, 9), 1000, 1)]);
      final days = {day: 7001, dayOf(now): 5000, DateTime(2026, 12, 26): 13};
      h.merge(hoursToAdd(h, days, now));
      expect(h.day(day).steps, 7001);
      expect(h.day(DateTime(2026, 12, 26)).steps, 13);
      expect(h.day(now).steps, 0);
      expect(hoursToAdd(h, days, now), isEmpty);
    });
  });

  group('finding an update', () {
    late HttpServer server;
    late HttpClient http;
    final asked = <String>[];
    const good =
        '{"tag_name":"v9.0.0","body":"New","assets":[{"name":"a.apk",'
        '"size":5,"digest":"sha256:ab","browser_download_url":"https://x/a"}]}';

    setUp(() async {
      asked.clear();
      http = HttpClient();
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((r) {
        asked.add(r.uri.path);
        switch (r.uri.path) {
          case '/good':
            r.response.write(good);
          case '/busy':
            r.response
              ..statusCode = 403
              ..headers.set('x-ratelimit-remaining', '0')
              ..headers.set('x-ratelimit-reset', '1798581969');
          default:
            r.response.statusCode = 404;
        }
        r.response.close();
      });
    });
    tearDown(() async {
      http.close(force: true);
      await server.close(force: true);
    });
    Future<Release?> ask(List<String> paths) => findRelease(http, [
      for (final p in paths) Uri.parse('http://127.0.0.1:${server.port}/$p'),
    ]);

    test('asks no further once it has an answer', () async {
      expect((await ask(['good', 'busy']))!.version, '9.0.0');
      expect(asked, ['/good']);
    });
    test('goes on when a source is missing or busy', () async {
      expect((await ask(['none', 'good']))!.version, '9.0.0');
      expect((await ask(['busy', 'good']))!.version, '9.0.0');
      expect(await ask(['none']), isNull);
    });
    test('says until when it has to wait', () async {
      await expectLater(
        ask(['none', 'busy']),
        throwsA(
          isA<BusyException>().having(
            (e) => e.until!.millisecondsSinceEpoch,
            'until',
            1798581969000,
          ),
        ),
      );
    });
  });

  test('journeys run from start to finish', () {
    for (final j in Journey.all) {
      expect(j.stops.first.km, 0, reason: j.id);
      expect(j.stops.last.km, j.km, reason: j.id);
      for (var i = 1; i < j.stops.length; i++) {
        expect(j.stops[i].km, greaterThan(j.stops[i - 1].km), reason: j.id);
      }
      expect(j.nextAfter(0), j.stops[1]);
      expect(j.nextAfter(j.km), isNull);
    }
  });

  group('quests and levels', () {
    test('each day has three different quests, always the same ones', () {
      for (var i = 0; i < 60; i++) {
        final d = addDays(today, i);
        final ids = [for (final q in Quest.forDay(d)) q.id];
        expect(ids.toSet(), hasLength(3));
        expect([for (final q in Quest.forDay(d)) q.id], ids);
      }
    });

    test('levels need more and more XP', () {
      expect(Level.of(0).number, 1);
      expect(Level.of(199).number, 1);
      expect(Level.of(200).number, 2);
      expect(Level.of(499).number, 2);
      expect(Level.of(500).number, 3);
      expect(Level.of(350).into, 150);
    });
  });

  group('updates', () {
    test('versions compare by number, not by text', () {
      expect(isNewer('1.10.0', '1.9.0'), isTrue);
      expect(isNewer('1.1.0', '1.1.0'), isFalse);
      expect(isNewer('1.0.9', '1.1.0'), isFalse);
      expect(isNewer('2.0', '1.9.9'), isTrue);
    });

    test('a release without a checksum is not offered', () {
      Map<String, dynamic> json(String? digest) => {
        'tag_name': 'v1.2.0',
        'body': 'New',
        'assets': [
          {
            'name': 'steps.apk',
            'size': 5,
            'digest': digest,
            'browser_download_url': 'https://example.com/steps.apk',
          },
        ],
      };
      expect(Release.fromGitHub(json(null)), isNull);
      expect(Release.fromGitHub({'message': 'Not Found'}), isNull);
      final r = Release.fromGitHub(json('sha256:ab'))!;
      expect((r.version, r.sha256), ('1.2.0', 'ab'));
    });
  });

  group('download', () {
    final body = Uint8List.fromList([
      for (var i = 0; i < 300000; i++) i * 7 % 251,
    ]);

    Future<(Object?, Uint8List)> fetch(
      Future<void> Function(HttpRequest, int from, int to) answer,
    ) async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((q) async {
        final m = RegExp(r'bytes=(\d+)-(\d+)')
            .firstMatch(q.headers.value(HttpHeaders.rangeHeader)!)!;
        try {
          await answer(q, int.parse(m[1]!), int.parse(m[2]!) + 1);
        } on Exception {
          // The client gave up.
        }
      });
      final dir = await Directory.systemTemp.createTemp('steps');
      final file = File('${dir.path}/f');
      final http = HttpClient();
      Object? error;
      try {
        await download(
          http,
          Uri.parse('http://127.0.0.1:${server.port}/'),
          body.length,
          file,
          pause: Duration.zero,
        );
      } on Exception catch (e) {
        error = e;
      }
      http.close(force: true);
      await server.close(force: true);
      final got = await file.readAsBytes();
      await dir.delete(recursive: true);
      return (error, got);
    }

    test('joins the parts and resumes one that breaks off', () async {
      var broken = 0;
      final (error, got) = await fetch((q, from, to) async {
        q.response.statusCode = HttpStatus.partialContent;
        // Every part first sends only some of what it promised.
        final cut = broken < 8 ? from + 1000 : to;
        broken++;
        q.response.add(body.sublist(from, cut));
        await q.response.close();
      });
      expect(error, isNull);
      expect(got, body);
      expect(broken, 16);
    });

    test('gives up on a server that sends something else', () async {
      final (error, _) = await fetch((q, _, _) async {
        q.response.add(body);
        await q.response.close();
      });
      expect(error, isNotNull);
    });
  });

  group('route', () {
    // One degree of latitude is about 111,195 m on the sphere used.
    RoutePoint p(double metres, int sec, [double alt = 0]) =>
        RoutePoint(metres / 111194.93, 0, alt, sec * 1000);

    test('measures distance, moving time and splits', () {
      final r = RouteRecorder(WorkoutType.run);
      for (var i = 0; i <= 420; i++) {
        r.add(p(i * 5.0, i * 2), 5); // 2.5 m/s for 2.1 km.
      }
      expect(r.distanceM, closeTo(2100, 1));
      expect(r.movingMs, 840000);
      expect(r.splitsMs, hasLength(2));
      expect(r.splitsMs[0], closeTo(400000, 1000));
      expect(r.splitsMs[1], closeTo(400000, 1000));
    });

    test('ignores poor fixes, jumps and jitter', () {
      final r = RouteRecorder(WorkoutType.walk);
      r.add(p(0, 0), 5);
      r.add(p(50, 10), 80);
      r.add(p(900, 12), 5);
      r.add(p(2, 14), 5);
      expect(r.distanceM, 0);
      r.add(p(10, 16), 5);
      expect(r.distanceM, closeTo(10, .1));
    });

    test('standing still is not moving time', () {
      final r = RouteRecorder(WorkoutType.walk);
      r.add(p(0, 0), 5);
      r.add(p(10, 8), 5);
      r.add(p(11, 200), 5);
      expect(r.moving, isFalse);
      r.add(p(20, 308), 5);
      expect(r.movingMs, lessThan(25000));
    });

    test('a pause leaves a gap', () {
      final r = RouteRecorder(WorkoutType.walk);
      r.add(p(0, 0), 5);
      r.add(p(10, 8), 5);
      r.breakSegment();
      r.add(p(500, 600), 5);
      r.add(p(510, 608), 5);
      expect(r.distanceM, closeTo(20, .1));
      expect(r.segments, hasLength(2));
    });

    test('small altitude noise is not climbing', () {
      final r = RouteRecorder(WorkoutType.hike);
      for (var i = 0; i < 100; i++) {
        r.add(p(i * 5.0, i * 4, i.isEven ? 100 : 102), 5);
      }
      expect(r.ascentM, 0);
      for (var i = 100; i < 200; i++) {
        r.add(p(i * 5.0, i * 4, 100.0 + (i - 100)), 5);
      }
      expect(r.ascentM, closeTo(97, 6));
    });
  });

  test('metrics and formatting', () {
    const b = BodyMetrics(heightCm: 175, weightKg: 70);
    expect(b.distanceM(10000), closeTo(7245, 1));
    expect(b.stepKcal(10000), closeTo(253.6, .5));
    expect(
      const BodyMetrics(heightCm: 175, weightKg: 70, strideCm: 80).strideM,
      .8,
    );
    const km = Units(imperial: false), mi = Units(imperial: true);
    expect(km.paceText(300000, 1000), '5:00 /km');
    expect(mi.paceText(300000, 1000), '8:03 /mi');
    expect(km.paceText(1000, 5), '–');
    expect(mi.toKg(mi.weight(70)), closeTo(70, 1e-9));
    expect(fmtInt(1234567), '1,234,567');
    expect(fmtCompact(1500), '1.5k');
    expect(fmtStopwatch(3723000), '1:02:03');
    expect(niceMax(8000), 8000);
    expect(niceMax(8100), 10000);
    expect(niceMax(0), 10);
  });
}
