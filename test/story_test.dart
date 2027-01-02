// Pictures for stories, and what earns one.
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:steps/app_state.dart';
import 'package:steps/data/database.dart';
import 'package:steps/data/models.dart';
import 'package:steps/logic/dates.dart';
import 'package:steps/logic/rewards.dart';
import 'package:steps/logic/story.dart';
import 'package:steps/logic/win.dart';
import 'package:steps/ui/screens/share_story.dart';
import 'package:steps/ui/stories.dart';
import 'package:steps/ui/theme.dart';
import 'package:steps/ui/widgets/story_art.dart';

import 'fakes.dart';

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfiNoIsolate;

  Future<(AppState, FakeSource)> start() async {
    final source = FakeSource();
    final app = AppState(
      await AppDatabase.open(inMemoryDatabasePath),
      source,
      FakeReminders(),
      FakeHealth(),
    );
    await app.load();
    await app.setGoal(8000);
    await app.set('onboarded', '1');
    return (app, source);
  }

  Future<Win?> walk(AppState app, FakeSource source, int steps) async {
    app.celebration.value = null;
    source.rows
      ..clear()
      ..add(HourStat(hourOf(DateTime.now()), steps, steps * 500));
    await app.resume();
    return app.celebration.value;
  }

  test('a new badge is celebrated once, old ones are not', () async {
    final (app, source) = await start();
    // Earned before the first look.
    await walk(app, source, 6000);
    expect(app.awards.first.done, isTrue);
    expect(app.celebration.value?.badge, isNull);

    // With a big win, the badge is told along with it.
    final goal = await walk(app, source, 10500);
    expect(goal!.title, 'Goal reached');
    expect(goal.detail, contains('New badge: Five figures'));
    expect(winStory(app, goal).big, '10,500');

    final badge = await walk(app, source, 15200);
    expect(badge!.badge!.title, 'Long way round');
    expect(winStory(app, badge).badge, BadgeKind.day);
    expect(await walk(app, source, 15300), isNull);
  });

  testWidgets('every design holds very long and very short content', (
    tester,
  ) async {
    tester.view.physicalSize = StoryArt.size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Story story(String big, int n) => Story(
      name: 'x.png',
      over: 'My week, 28 Sep – 4 Oct',
      big: big,
      under: 'Walk 1,000 km in total, which is a very long way to go',
      words: '',
      note: 'A note',
      stats: const [('1,234.56', 'km'), ('12,345', 'kcal'), ('1000', 'days')],
      fraction: n / 50,
      bars: [n, 0, 3, 0, 0, 0, 1],
      labels: const ['M', 'T', 'W', 'T', 'F', 'S', 'S'],
      tally: n,
      badge: BadgeKind.streak,
    );
    for (final s in [
      story('1', 1),
      story('1,234,567', 1999),
      story('The longest badge title of all', 40),
    ]) {
      for (final d in StoryDesign.values) {
        if (d == StoryDesign.place) continue;
        await tester.pumpWidget(
          MaterialApp(
            theme: buildTheme(0, Brightness.dark),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: const TextScaler.linear(2)),
              child: child!,
            ),
            home: StoryArt(s, design: d, paper: Paper.all(accents.first).first),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '${s.big} ${d.name}');
      }
    }
  });

  testWidgets('apps get a picture of full size and the link', (tester) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final sent = <Map>[];
    String? copied;
    final dot = base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhg'
      'GAWjR9awAAAABJRU5ErkJggg==',
    );
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(const MethodChannel('steps/stories'), (
      call,
    ) async {
      if (call.method == 'options') {
        return {
          'save': true,
          'apps': [
            for (final (id, name) in const [
              ('com.instagram.android', 'Instagram'),
              ('com.whatsapp', 'WhatsApp'),
            ])
              {'id': id, 'name': name, 'icon': dot},
          ],
        };
      }
      sent.add(call.arguments as Map);
      return true;
    });
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied = (call.arguments as Map)['text'] as String;
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );

    final (app, _) = await start();
    await tester.pumpWidget(
      AppScope(
        state: app,
        child: MaterialApp(
          theme: buildTheme(0, Brightness.dark),
          home: ShareStoryScreen(streakStory(12)),
        ),
      ),
    );
    await tester.pumpAndSettle();

    Future<void> tapAndDraw(String name, {required bool Function() until}) =>
        tester.runAsync(() async {
          await tester.tap(find.text(name));
          for (var i = 0; i < 100 && !until(); i++) {
            await Future<void>.delayed(const Duration(milliseconds: 20));
            await tester.pump();
          }
        });

    // The first time, Instagram's link sticker is explained.
    await tapAndDraw(
      'Instagram',
      until: () => find.text('Open Instagram').evaluate().isNotEmpty,
    );
    await tester.pumpAndSettle();
    expect(copied, storyLink);
    expect(sent, isEmpty);
    await tapAndDraw('Open Instagram', until: () => sent.isNotEmpty);
    await tester.pumpAndSettle();
    expect(sent.single['text'], isNull);
    final png = ByteData.sublistView(sent.single['png'] as Uint8List);
    expect((png.getUint32(16), png.getUint32(20)), (1080, 1920));
    expect(app.storyHintSeen, isTrue);

    await tapAndDraw('WhatsApp', until: () => sent.length > 1);
    await tester.pumpAndSettle();
    expect(sent.last['text'], contains(storyLink));
  });
}
