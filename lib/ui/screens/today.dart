import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_state.dart';
import '../../logic/coach.dart';
import '../../logic/dates.dart';
import '../../logic/metrics.dart';
import '../../logic/quests.dart';
import '../../logic/recommend.dart';
import '../../services/updater.dart';
import '../theme.dart';
import '../widgets/bar_chart.dart';
import '../widgets/common.dart';
import '../widgets/edit_steps.dart';
import '../widgets/pace_chart.dart';
import '../widgets/progress_ring.dart';
import '../widgets/rolling_number.dart';
import '../widgets/step_dial.dart';
import '../widgets/streak.dart';
import '../widgets/support.dart';
import '../widgets/touch.dart';
import '../widgets/update_card.dart';
import 'journeys.dart';
import 'recap.dart';
import 'share_card.dart';

class TodayScreen extends StatefulWidget {
  const TodayScreen({super.key, required this.updater, required this.onTrain});

  final Updater updater;
  final VoidCallback onTrain;

  @override
  State<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends State<TodayScreen> {
  /// The dial has scrolled out of sight, so the title takes over its number.
  final _past = ValueNotifier(false);

  bool _onScroll(ScrollNotification n) {
    if (n.metrics.axis == Axis.vertical) _past.value = n.metrics.pixels > 250;
    return false;
  }

  @override
  void dispose() {
    _past.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final updater = widget.updater;
    final app = AppScope.of(context);
    final now = DateTime.now();
    final day = app.history.day(now);
    final goal = app.history.goalOn(now);
    final hours = app.history.hoursOf(now);
    final suggestion = suggestGoal(app.history, now);
    final pace = paceReport(app.history, now);
    final t = Theme.of(context).textTheme;
    final streak = app.history.streak(now);
    final recap = app.newRecap;
    final session = app.nextSession;

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 72,
        title: _Title(
          past: _past,
          steps: day.steps,
          goal: goal,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(switch (now.hour) {
                < 5 => 'Night owl',
                < 12 => 'Good morning',
                < 18 => 'Good afternoon',
                _ => 'Good evening',
              }),
              Text(
                shortDay(now),
                style: t.bodyMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        actions: [
          Semantics(
            label: '${streak.days} day streak',
            button: true,
            excludeSemantics: true,
            onTap: () => showStreak(context),
            child: InkWell(
              borderRadius: BorderRadius.circular(24),
              onTap: () => showStreak(context),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Pill(
                  Icons.local_fire_department,
                  '${streak.days}',
                  Hue.energy,
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Share today',
            icon: const Icon(Icons.ios_share),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<void>(builder: (_) => const ShareScreen()),
            ),
          ),
        ],
      ),
      body: NotificationListener<ScrollNotification>(
        onNotification: _onScroll,
        child: RefreshIndicator(
          onRefresh: app.resume,
          child: PageList(
            children: [
              ListenableBuilder(
                listenable: updater,
                builder: (_, _) {
                  final r = updater.release;
                  final show = switch (updater.stage) {
                    UpdateStage.available => r!.version != app.skippedUpdate,
                    UpdateStage.downloading || UpdateStage.installing => true,
                    _ => false,
                  };
                  return show
                      ? UpdateCard(
                          updater,
                          onLater: () => app.set('skipped_update', r!.version),
                        )
                      : const SizedBox.shrink();
                },
              ),
              const _AccessNotice(),
              if (recap != null)
                Panel(
                  title: 'Your week in steps',
                  icon: Icons.auto_awesome,
                  color: Hue.sleep,
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => openRecap(context, recap),
                  child: const Text('See how your week went, card by card.'),
                ),
              if (streak.rested.contains(addDays(dayOf(now), -1)))
                Panel(
                  title: 'Your streak is safe',
                  icon: Icons.bedtime,
                  color: Hue.sleep,
                  child: Text(
                    'Yesterday was a rest day, so your ${streak.days}-day '
                    'streak goes on. Rest days left: ${streak.rests}.',
                  ),
                ),
              _hero(context, app, day.steps, goal, pace?.differenceAt(now)),
              _week(context, app, now),
              TileGrid([
                MetricTile(
                  Icons.place,
                  Hue.distance,
                  app.units
                      .distance(app.body.distanceM(day.steps))
                      .toStringAsFixed(2),
                  app.units.distanceUnit,
                ),
                MetricTile(
                  Icons.local_fire_department,
                  Hue.energy,
                  fmtInt(app.body.stepKcal(day.steps).round()),
                  'kcal',
                ),
                MetricTile(
                  Icons.timer,
                  Hue.time,
                  fmtDuration(day.activeMs),
                  'active',
                ),
              ]),
              _quests(context, app),
              if (pace != null) _race(pace, now),
              if (session != null)
                Panel(
                  title: app.plan!.name,
                  icon: Icons.flag,
                  color: Hue.mood,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 12,
                    children: [
                      Text('${session.name}  ·  ${session.totalSec ~/ 60} min'),
                      ProgressBar(
                        app.planDone / app.plan!.sessions.length,
                        color: Hue.mood,
                      ),
                      FilledButton.tonal(
                        onPressed: widget.onTrain,
                        child: const Text('Go to session'),
                      ),
                    ],
                  ),
                ),
              if (suggestion != null)
                Panel(
                  title: 'New goal?',
                  icon: Icons.lightbulb,
                  color: Hue.fast,
                  trailing: FilledButton.tonal(
                    onPressed: () => app.setGoal(suggestion),
                    child: const Text('Use it'),
                  ),
                  child: Text(
                    'Going by your last two weeks, ${fmtInt(suggestion)} steps '
                    'would suit you.',
                  ),
                ),
              Panel(
                title: 'Steps by hour',
                icon: Icons.bar_chart,
                child: BarChart(
                  values: hours,
                  highlight: now.hour,
                  height: 160,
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
                  onTap: () => openJourney(context, j),
                  trailing: const Icon(Icons.chevron_right),
                  icon: Icons.explore,
                  color: Hue.distance,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 10,
                    children: [
                      ProgressBar(app.journeyKm / j.km, color: Hue.distance),
                      Text(
                        app.journeyKm >= j.km
                            ? 'Journey complete!'
                            : '${app.units.distanceText(app.journeyKm * 1000, digits: 1)} of '
                                  '${app.units.distanceText(j.km * 1000, digits: 0)}',
                      ),
                    ],
                  ),
                ),
              if (supportUrl.isNotEmpty && app.askSupport(DateTime.now()))
                const SupportCard(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _hero(
    BuildContext context,
    AppState app,
    int steps,
    int goal,
    int? ahead,
  ) {
    final c = Theme.of(context).colorScheme;
    final left = goal - steps;
    final skipped = app.history.skippedOn(DateTime.now());
    return Column(
      children: [
        const SizedBox(height: 8),
        _HeroRing(
          steps: steps,
          goal: goal,
          usual: ahead == null ? null : steps - ahead,
        ),
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          spacing: 6,
          children: [
            Flexible(
              child: Text(
                app.paused
                    ? 'Counting is paused'
                    : left <= 0
                    ? 'Goal reached!'
                    : '${fmtInt(left)} to go  ·  '
                          '${walkingMinutes(left)} min walk',
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            IconButton(
              tooltip: 'Edit steps',
              icon: const Icon(Icons.edit),
              color: c.onSurfaceVariant,
              onPressed: () => editSteps(context),
            ),
            if (app.source.canPause && app.access == StepAccess.granted)
              IconButton(
                tooltip: app.paused ? 'Resume counting' : 'Pause counting',
                icon: Icon(app.paused ? Icons.play_circle : Icons.pause_circle),
                color: c.onSurfaceVariant,
                onPressed: () => app.setPaused(!app.paused),
              ),
          ],
        ),
        if (ahead != null)
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            spacing: 8,
            children: [
              // The same dot marks the usual pace on the dial.
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  color: c.onSurface,
                  shape: BoxShape.circle,
                ),
              ),
              Flexible(
                child: Note(
                  ahead == 0
                      ? 'Right on your usual pace'
                      : '${fmtInt(ahead.abs())} '
                            '${ahead > 0 ? 'ahead of' : 'behind'} your usual',
                ),
              ),
            ],
          ),
        if (skipped > 0)
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.two_wheeler, size: 18, color: c.onSurfaceVariant),
              const SizedBox(width: 8),
              Flexible(child: Note('${fmtInt(skipped)} left out while riding')),
              TextButton(
                onPressed: app.countRides,
                child: const Text('Count them'),
              ),
            ],
          ),
        const SizedBox(height: 8),
      ],
    );
  }

  Widget _week(BuildContext context, AppState app, DateTime now) {
    final c = Theme.of(context).colorScheme;
    final start = weekStart(now);
    final rested = app.history.streak(now).rested;
    return Panel(
      child: Row(
        children: [
          for (var i = 0; i < 7; i++)
            Expanded(
              child: Builder(
                builder: (_) {
                  final d = addDays(start, i);
                  final f = app.history.day(d).steps / app.history.goalOn(d);
                  final today = i == now.weekday - 1;
                  return Semantics(
                    label:
                        '${weekdayNames[i]}, '
                        '${app.history.day(d).steps} steps'
                        '${rested.contains(d) ? ', rest day' : ''}',
                    excludeSemantics: true,
                    child: Column(
                      spacing: 8,
                      children: [
                        Text(
                          weekdayNames[i].substring(0, 1),
                          style: TextStyle(
                            fontWeight: today
                                ? FontWeight.w800
                                : FontWeight.w400,
                            color: today ? c.primary : c.onSurfaceVariant,
                          ),
                        ),
                        ProgressRing(
                          fraction: f,
                          size: 32,
                          stroke: 5,
                          child: f >= 1
                              ? const Icon(Icons.check)
                              : rested.contains(d)
                              ? const Icon(Icons.bedtime, color: Hue.sleep)
                              : null,
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }

  Widget _quests(BuildContext context, AppState app) {
    final level = app.level;
    final facts = app.facts;
    final c = Theme.of(context).colorScheme;
    return Panel(
      title: 'Today’s quests',
      icon: Icons.auto_awesome,
      color: Hue.fast,
      trailing: Pill(Icons.military_tech, 'Level ${level.number}', Hue.sleep),
      child: Column(
        spacing: 14,
        children: [
          for (final q in Quest.forDay(dayOf(DateTime.now())))
            Builder(
              builder: (_) {
                final done = app.questDone(q);
                return Row(
                  spacing: 12,
                  children: [
                    ProgressRing(
                      fraction: done ? 1 : q.progress(facts).clamp(0, .99),
                      size: 40,
                      stroke: 5,
                      color: Hue.fast,
                      child: done
                          ? const Icon(
                              Icons.check,
                              color: Hue.fast,
                              semanticLabel: 'Finished',
                            )
                          : null,
                    ),
                    Expanded(
                      child: Text(
                        q.title,
                        style: TextStyle(
                          fontSize: 16,
                          color: done ? c.onSurfaceVariant : null,
                        ),
                      ),
                    ),
                    Text(
                      '+${q.xp} XP',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ],
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _race(PaceReport pace, DateTime now) {
    final d = pace.differenceAt(now);
    return Panel(
      title: 'Race your usual day',
      icon: Icons.speed,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Text(
            d == 0
                ? 'You are right on your usual pace.'
                : '${fmtInt(d.abs())} steps ${d > 0 ? 'ahead of' : 'behind'} '
                      'your usual. Heading for about '
                      '${fmtInt((pace.projected / 100).round() * 100)}.',
            style: const TextStyle(fontSize: 16),
          ),
          PaceChart(pace),
        ],
      ),
    );
  }
}

/// The greeting, or the step count once the dial has scrolled out of sight.
class _Title extends StatelessWidget {
  const _Title({
    required this.past,
    required this.steps,
    required this.goal,
    required this.child,
  });

  final ValueNotifier<bool> past;
  final int steps, goal;
  final Widget child;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: past,
    builder: (context, on, _) => AnimatedSwitcher(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 260),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      layoutBuilder: (now, before) =>
          Stack(alignment: Alignment.centerLeft, children: [...before, ?now]),
      transitionBuilder: (child, a) => FadeTransition(
        opacity: a,
        child: SlideTransition(
          position: Tween(
            begin: const Offset(0, .35),
            end: Offset.zero,
          ).animate(a),
          child: child,
        ),
      ),
      child: on
          ? Row(
              key: const ValueKey(true),
              mainAxisSize: MainAxisSize.min,
              spacing: 12,
              children: [
                ProgressRing(fraction: steps / goal, size: 34, stroke: 6),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(fmtInt(steps)),
                  ),
                ),
              ],
            )
          : KeyedSubtree(key: const ValueKey(false), child: child),
    ),
  );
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
        icon: Icons.sensors_off,
        color: Hue.heart,
        child: Text(
          'This device has no step counter. Workouts and wellbeing still work.',
        ),
      ),
      StepAccess.denied => Panel(
        title: 'Steps are not being counted',
        icon: Icons.sensors_off,
        color: Hue.heart,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 12,
          children: [
            const Text(
              'Allow access to physical activity so your phone can share its '
              'step count.',
            ),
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
        icon: Icons.battery_saver,
        color: Hue.time,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 12,
          children: [
            const Text(
              'Your phone may close the step counter to save battery. Allow '
              'unrestricted battery use to prevent that. The step sensor itself '
              'uses very little power.',
            ),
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

/// The big ring. Each tap turns it to the next measure of the day.
class _HeroRing extends StatefulWidget {
  const _HeroRing({required this.steps, required this.goal, this.usual});

  final int steps;
  final int goal;
  final int? usual;

  @override
  State<_HeroRing> createState() => _HeroRingState();
}

class _HeroRingState extends State<_HeroRing> {
  int _face = 0;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final c = Theme.of(context).colorScheme;
    final still = MediaQuery.disableAnimationsOf(context);
    final units = app.units;
    final (steps, goal) = (widget.steps, widget.goal);
    String km(int s) =>
        units.distance(app.body.distanceM(s)).toStringAsFixed(2);
    final (icon, number, below) = [
      (Icons.directions_walk, null, 'of ${fmtInt(goal)} steps'),
      (Icons.place, km(steps), 'of ${km(goal)} ${units.distanceUnit}'),
      (
        Icons.local_fire_department,
        '${app.body.stepKcal(steps).round()}',
        'of ${app.body.stepKcal(goal).round()} kcal',
      ),
      (Icons.percent, '${steps * 100 ~/ goal}', 'percent of your goal'),
    ][_face];
    const big = TextStyle(fontSize: 60, height: 1.05, fontVariations: wide);
    return Semantics(
      button: true,
      label: '${fmtInt(steps)} of ${fmtInt(goal)} steps',
      hint: 'Shows distance, calories and percent',
      value: _face == 0 ? null : '$number $below',
      excludeSemantics: true,
      onTap: _next,
      child: Bouncy(
        child: GestureDetector(
          onTap: _next,
          onLongPress: () {
            HapticFeedback.mediumImpact();
            editSteps(context);
          },
          child: StepDial(
            steps: steps,
            goal: goal,
            usual: widget.usual,
            child: AnimatedSwitcher(
              duration: Duration(milliseconds: still ? 0 : 380),
              switchInCurve: Curves.easeOutBack,
              transitionBuilder: (child, a) => ScaleTransition(
                scale: a,
                child: FadeTransition(opacity: a, child: child),
              ),
              child: Column(
                key: ValueKey(_face),
                children: [
                  Icon(icon, color: c.primary, size: 30),
                  if (number != null)
                    Text(number, style: big)
                  else
                    RollingNumber(fmtInt(steps), style: big),
                  Text(
                    below,
                    style: TextStyle(fontSize: 17, color: c.onSurfaceVariant),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    spacing: 5,
                    children: [
                      for (var i = 0; i < 4; i++)
                        Container(
                          width: i == _face ? 14 : 6,
                          height: 6,
                          decoration: BoxDecoration(
                            color: i == _face ? c.primary : c.outlineVariant,
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _next() {
    HapticFeedback.lightImpact();
    setState(() => _face = (_face + 1) % 4);
  }
}
