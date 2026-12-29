import 'package:material_ui/material_ui.dart';

import '../../app_state.dart';
import '../../logic/dates.dart';
import '../../logic/metrics.dart';
import '../../logic/rewards.dart';
import '../../services/updater.dart';
import '../../services/workout_tracker.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/medal.dart';
import '../widgets/progress_ring.dart';
import 'settings.dart';

class YouScreen extends StatelessWidget {
  const YouScreen({super.key, required this.tracker, required this.updater});

  final WorkoutTracker tracker;
  final Updater updater;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final awards = app.awards;
    // Earned first, then whatever is closest.
    final shown = [...awards]..sort((a, b) => b.fraction.compareTo(a.fraction));
    void open(Widget page) =>
        Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page));
    return Scaffold(
      appBar: AppBar(
        title: const Text('You'),
        actions: [
          IconButton(
            tooltip: 'Settings',
            icon: const Icon(Icons.settings),
            onPressed: () =>
                open(SettingsScreen(tracker: tracker, updater: updater)),
          ),
        ],
      ),
      body: PageList(
        children: [
          _LevelCard(app),
          Panel(
            title: 'Badges',
            icon: Icons.emoji_events,
            color: Hue.fast,
            trailing: Text(
              '${awards.where((a) => a.done).length} of ${awards.length}',
            ),
            onTap: () => open(const AchievementsScreen()),
            child: Column(
              spacing: 14,
              children: [
                Row(
                  children: [
                    for (final a in shown.take(4))
                      Expanded(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Medal(a, size: 72),
                        ),
                      ),
                  ],
                ),
                const Note('See all badges'),
              ],
            ),
          ),
          Panel(
            title: 'Virtual journeys',
            icon: Icons.explore,
            color: Hue.distance,
            onTap: () => open(const JourneysScreen()),
            trailing: const Icon(Icons.chevron_right),
            child: app.journey == null
                ? const Note('Walk a famous route with your everyday steps.')
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 10,
                    children: [
                      Text(app.journey!.name),
                      GradientBar(
                        app.journeyKm / app.journey!.km,
                        color: Hue.distance,
                      ),
                    ],
                  ),
          ),
          Panel(
            title: 'All time',
            icon: Icons.timeline,
            child: StatRow([
              Stat(fmtCompact(app.history.totalSteps), 'steps'),
              Stat(
                app.units.distanceText(
                  app.body.distanceM(app.history.totalSteps),
                  digits: 0,
                ),
                'walked',
              ),
              Stat('${app.workouts.length}', 'workouts'),
              Stat('${app.questsFinished}', 'quests'),
            ]),
          ),
        ],
      ),
    );
  }
}

class _LevelCard extends StatelessWidget {
  const _LevelCard(this.app);

  final AppState app;

  @override
  Widget build(BuildContext context) {
    final level = app.level;
    const ink = TextStyle(color: onAccent);
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: Look.of(context).gradient,
      ),
      child: Row(
        spacing: 20,
        children: [
          Container(
            decoration: const BoxDecoration(
              color: onAccent,
              shape: BoxShape.circle,
            ),
            padding: const EdgeInsets.all(6),
            child: ProgressRing(
              fraction: level.fraction,
              size: 92,
              stroke: 9,
              child: Text(
                '${level.number}',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 36,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  level.title,
                  style: ink.copyWith(
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  '${fmtInt(level.needed - level.into)} XP to level '
                  '${level.number + 1}',
                  style: ink.copyWith(
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '1 XP for every 100 steps, plus quests, goals and workouts',
                  style: ink.copyWith(fontSize: 13),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class AchievementsScreen extends StatelessWidget {
  const AchievementsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final awards = AppScope.of(context).awards;
    return Scaffold(
      appBar: AppBar(title: const Text('Badges')),
      body: PageList(
        children: [
          TileGrid([
            for (final a in awards)
              Semantics(
                label: a.done ? 'Earned' : 'Not earned yet',
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Column(
                    children: [
                      Medal(a),
                      const SizedBox(height: 8),
                      Text(
                        a.title,
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      Text(
                        a.detail,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ]),
        ],
      ),
    );
  }
}

class JourneysScreen extends StatelessWidget {
  const JourneysScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Virtual journeys')),
      body: PageList(
        children: [
          const Note(
            'Pick a route and every step from today moves you along it. '
            'Distances are approximate.',
          ),
          for (final j in Journey.all)
            Panel(
              title: j.name,
              trailing: app.journey == j
                  ? TextButton(
                      onPressed: () => app.set('journey', null),
                      child: const Text('Stop'),
                    )
                  : FilledButton.tonal(
                      onPressed: () async {
                        if (app.journey != null &&
                            !await confirm(
                              context,
                              title: 'Switch journey?',
                              body:
                                  'Your progress on ${app.journey!.name} will '
                                  'be lost.',
                              action: 'Switch',
                            )) {
                          return;
                        }
                        await app.set('journey_start', dayKey(DateTime.now()));
                        await app.set('journey', j.id);
                      },
                      child: const Text('Start'),
                    ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 8,
                children: [
                  Text(
                    '${j.detail}  ·  '
                    '${app.units.distanceText(j.km * 1000, digits: 0)}',
                  ),
                  if (app.journey == j)
                    GradientBar(app.journeyKm / j.km, color: Hue.distance),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
