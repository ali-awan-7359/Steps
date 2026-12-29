import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../app_state.dart';
import '../../logic/coach.dart';
import '../../logic/dates.dart';
import '../../logic/metrics.dart';
import '../widgets/bar_chart.dart';
import '../widgets/common.dart';
import '../widgets/progress_ring.dart';

class TodayScreen extends StatelessWidget {
  const TodayScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final now = DateTime.now();
    final day = app.history.day(now);
    final goal = app.history.goalOn(now);
    final hours = app.history.hoursOf(now);
    final distance = app.body.distanceM(day.steps);
    final kcal = app.body.stepKcal(day.steps).round();
    final streak = app.history.currentStreak(now);
    final suggestion = suggestGoal(app.history, now);
    final left = goal - day.steps;
    final t = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: Text(shortDay(now)),
        actions: [
          IconButton(
            tooltip: 'Share today',
            icon: const Icon(Icons.share_outlined),
            onPressed: () => SharePlus.instance.share(
              ShareParams(
                text:
                    'I walked ${fmtInt(day.steps)} steps today: '
                    '${app.units.distanceText(distance)}, $kcal kcal.',
              ),
            ),
          ),
          if (app.source.canPause && app.access == StepAccess.granted)
            IconButton(
              tooltip: app.paused ? 'Resume counting' : 'Pause counting',
              icon: Icon(app.paused ? Icons.play_arrow : Icons.pause),
              onPressed: () => app.setPaused(!app.paused),
            ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: app.resume,
        child: PageList(
          children: [
            const _AccessNotice(),
            Center(
              child: Semantics(
                label: '${fmtInt(day.steps)} of ${fmtInt(goal)} steps',
                excludeSemantics: true,
                child: ProgressRing(
                  fraction: day.steps / goal,
                  child: Column(
                    children: [
                      Text(
                        fmtInt(day.steps),
                        style: t.displayMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text('of ${fmtInt(goal)} steps', style: t.bodyLarge),
                      const SizedBox(height: 4),
                      Text(
                        app.paused
                            ? 'Paused'
                            : left <= 0
                            ? 'Goal reached'
                            : '${fmtInt(left)} to go',
                        style: t.bodyMedium,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Panel(
              child: StatRow([
                Stat(
                  app.units.distance(distance).toStringAsFixed(2),
                  app.units.distanceUnit,
                  icon: Icons.place_outlined,
                ),
                Stat(
                  '$kcal',
                  'kcal',
                  icon: Icons.local_fire_department_outlined,
                ),
                Stat(
                  fmtDuration(day.activeMs),
                  'active',
                  icon: Icons.timer_outlined,
                ),
                Stat('$streak', 'day streak', icon: Icons.bolt_outlined),
              ]),
            ),
            if (suggestion != null)
              Panel(
                title: 'Goal suggestion',
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Based on your last two weeks, '
                        '${fmtInt(suggestion)} steps would suit you.',
                      ),
                    ),
                    const SizedBox(width: 12),
                    FilledButton.tonal(
                      onPressed: () => app.setGoal(suggestion),
                      child: const Text('Use it'),
                    ),
                  ],
                ),
              ),
            Panel(
              title: 'Steps by hour',
              child: BarChart(
                values: hours,
                highlight: now.hour,
                axisLabel: (i) =>
                    i % 6 == 0 ? '${i.toString().padLeft(2, '0')}:00' : null,
                describe: (i) =>
                    '${i.toString().padLeft(2, '0')}:00 – '
                    '${(i + 1).toString().padLeft(2, '0')}:00   '
                    '${fmtInt(hours[i])} steps',
                summary:
                    'Steps by hour. ${[for (var i = 0; i < 24; i++)
                      if (hours[i] > 0) '$i:00, ${hours[i]}'].join('; ')}',
              ),
            ),
            if (app.journey case final j?)
              Panel(
                title: j.name,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    LinearProgressIndicator(
                      value: (app.journeyKm / j.km).clamp(0, 1),
                      minHeight: 8,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      app.journeyKm >= j.km
                          ? 'Journey complete!'
                          : '${app.units.distanceText(app.journeyKm * 1000, digits: 1)} of '
                                '${app.units.distanceText(j.km * 1000, digits: 0)}',
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Explains what is stopping steps from being counted, and how to fix it.
class _AccessNotice extends StatelessWidget {
  const _AccessNotice();

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return switch (app.access) {
      StepAccess.unavailable => const Panel(
        title: 'No step sensor',
        child: Text(
          'This device has no step counter. Workouts, water and weight still '
          'work.',
        ),
      ),
      StepAccess.denied => Panel(
        title: 'Steps are not being counted',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Allow access to physical activity so your phone can share its '
              'step count.',
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                FilledButton(
                  onPressed: app.requestAccess,
                  child: const Text('Allow'),
                ),
                TextButton(
                  onPressed: app.source.openSettings,
                  child: const Text('Open settings'),
                ),
              ],
            ),
          ],
        ),
      ),
      StepAccess.granted when !app.batteryUnrestricted => Panel(
        title: 'Keep counting in the background',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Your phone may close the step counter to save battery. Allow '
              'unrestricted battery use to prevent that. The step sensor itself '
              'uses very little power.',
            ),
            const SizedBox(height: 8),
            FilledButton.tonal(
              onPressed: app.source.requestBatteryUnrestricted,
              child: const Text('Allow'),
            ),
          ],
        ),
      ),
      _ => const SizedBox.shrink(),
    };
  }
}
