import 'package:material_ui/material_ui.dart';

import '../../app_state.dart';
import '../../logic/dates.dart';
import '../../logic/journeys.dart';
import '../../logic/metrics.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/journey_scene.dart';

void openJourney(BuildContext context, Journey j) => Navigator.push(
  context,
  MaterialPageRoute<void>(builder: (_) => JourneyScreen(j)),
);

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
            'Pick a famous route, and every step from then on moves you '
            'along it.',
          ),
          for (final j in [
            ?app.journey,
            ...Journey.all.where((j) => j != app.journey),
          ])
            Panel(
              onTap: () => openJourney(context, j),
              title: j.name,
              trailing: const Icon(Icons.chevron_right),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 8,
                children: [
                  Hero(
                    tag: j.id,
                    child: JourneyScene(
                      journey: j,
                      doneKm: app.journey == j ? app.journeyKm : null,
                      height: 150,
                      live: false,
                    ),
                  ),
                  Text(
                    '${j.detail}  ·  '
                    '${fmtInt(app.units.distance(j.km * 1000).round())} '
                    '${app.units.distanceUnit}',
                  ),
                  if (app.journey == j)
                    ProgressBar(app.journeyKm / j.km, color: Hue.distance),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class JourneyScreen extends StatefulWidget {
  const JourneyScreen(this.journey, {super.key});

  final Journey journey;

  @override
  State<JourneyScreen> createState() => _JourneyScreenState();
}

class _JourneyScreenState extends State<JourneyScreen> {
  Stop? _selected;

  Journey get j => widget.journey;

  /// Steps on an ordinary day, from the last four weeks.
  int _usual(AppState app) {
    final now = DateTime.now();
    final days = app.history
        .range(addDays(now, -28), dayOf(now))
        .where((d) => d.steps > 0)
        .toList();
    if (days.isEmpty) return app.history.goalOn(now);
    return days.fold(0, (a, d) => a + d.steps) ~/ days.length;
  }

  Future<void> _start(AppState app) async {
    if (app.journey != null &&
        !await confirm(
          context,
          title: 'Switch journey?',
          body: 'Your progress on ${app.journey!.name} will be lost.',
          action: 'Switch',
        )) {
      return;
    }
    await app.set('journey_start', dayKey(DateTime.now()));
    await app.set('journey', j.id);
  }

  Future<void> _stop(AppState app) async {
    if (await confirm(
      context,
      title: 'Stop this journey?',
      body: 'Your progress on ${j.name} will be lost.',
      action: 'Stop',
    )) {
      await app.set('journey', null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final c = Theme.of(context).colorScheme;
    final units = app.units;
    final on = app.journey == j;
    final done = on ? app.journeyKm : 0.0;
    final next = j.nextAfter(done);
    final perDay = app.body.distanceM(_usual(app)) / 1000;
    final days = ((j.km - done) / perDay).ceil();
    String far(double km) =>
        '${fmtInt(units.distance(km * 1000).round())} ${units.distanceUnit}';
    String high(double m) => units.imperial
        ? '${fmtInt((m * 3.28084).round())} ft'
        : '${fmtInt(m.round())} m';
    return Scaffold(
      appBar: AppBar(
        title: FittedBox(fit: BoxFit.scaleDown, child: Text(j.name)),
      ),
      body: PageList(
        children: [
          Column(
            children: [
              Hero(
                tag: j.id,
                child: JourneyScene(
                  journey: j,
                  doneKm: on ? done : null,
                  selected: _selected,
                  height: 320,
                ),
              ),
              const Note('Drag to turn it. Tap to play it again.'),
            ],
          ),
          if (on)
            Panel(
              title: next == null ? 'Journey complete!' : 'Next: ${next.name}',
              icon: next == null ? Icons.flag : Icons.near_me,
              color: Hue.distance,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 10,
                children: [
                  ProgressBar(done / j.km, color: Hue.distance),
                  Text(
                    next == null
                        ? 'You walked all ${far(j.km)}.'
                        : '${far(next.km - done)} away. ${units.distanceText(done * 1000, digits: 1)} '
                              'of ${far(j.km)} walked.',
                  ),
                ],
              ),
            )
          else
            MainButton(
              label: 'Start this journey',
              icon: Icons.near_me,
              onPressed: () => _start(app),
            ),
          TileGrid([
            MetricTile(Icons.straighten, Hue.distance, far(j.km), 'long'),
            MetricTile(
              Icons.calendar_month,
              Hue.fast,
              next == null ? 'Done' : fmtInt(days),
              next == null
                  ? 'finished'
                  : days == 1
                  ? 'day to walk'
                  : 'days to walk',
            ),
            if (j.onMoon)
              MetricTile(
                Icons.directions_walk,
                Hue.energy,
                fmtCompact(j.km * 1000 / app.body.strideM),
                'steps',
              )
            else
              MetricTile(
                Icons.terrain,
                Hue.energy,
                high(j.highest.height),
                'highest point',
              ),
          ]),
          Text(j.about, style: const TextStyle(fontSize: 16, height: 1.5)),
          Panel(
            title: 'Along the way',
            icon: Icons.signpost,
            color: Hue.time,
            child: Column(
              children: [
                for (final s in j.stops)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    selected: s == _selected,
                    leading: Icon(
                      on && done >= s.km
                          ? Icons.check_circle
                          : Icons.circle_outlined,
                      color: on && done >= s.km ? Hue.time : c.outline,
                      semanticLabel: on && done >= s.km ? 'Reached' : null,
                    ),
                    title: Text(s.name),
                    subtitle: Text(
                      j.onMoon
                          ? far(s.km)
                          : '${far(s.km)}  ·  ${high(s.height)}',
                    ),
                    onTap: () =>
                        setState(() => _selected = s == _selected ? null : s),
                  ),
              ],
            ),
          ),
          const Note(
            'Distances, heights and positions are approximate. Hills are drawn '
            'taller than they are, and land beside the route is made up.',
          ),
          if (on)
            TextButton(
              onPressed: () => _stop(app),
              child: const Text('Stop this journey'),
            ),
        ],
      ),
    );
  }
}
