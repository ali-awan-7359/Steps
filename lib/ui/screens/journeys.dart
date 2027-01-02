import 'package:material_ui/material_ui.dart';

import '../../app_state.dart';
import '../../logic/dates.dart';
import '../../logic/journeys.dart';
import '../../logic/metrics.dart';
import '../stories.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/journey_scene.dart';
import '../widgets/touch.dart';
import 'share_story.dart';

void openJourney(BuildContext context, Journey j) => Navigator.push(
  context,
  MaterialPageRoute<void>(builder: (_) => JourneyScreen(j)),
);

/// One decimal for short distances, where it matters.
String _short(double v) => v < 100 && (v - v.round()).abs() >= .05
    ? v.toStringAsFixed(1)
    : fmtInt(v.round());

/// Such as "3 days" or "5 weeks".
String _time(int days) => days <= 1
    ? 'about a day'
    : days < 14
    ? 'about $days days'
    : days < 60
    ? 'about ${(days / 7).round()} weeks'
    : days < 700
    ? 'about ${(days / 30.4).round()} months'
    : 'about ${(days / 365).round()} years';

class JourneysScreen extends StatelessWidget {
  const JourneysScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final daily = app.usualKm;
    final others = Journey.all.where((j) => j != app.journey).toList();
    int days(Journey j) => (j.km / daily).ceil();
    return Scaffold(
      appBar: AppBar(title: const Text('Virtual journeys')),
      body: PageList(
        children: [
          const Note(
            'Real walks at their real length. Pick one, and every step moves '
            'you along it. Times are at your usual pace.',
          ),
          if (app.journey case final j?) ...[
            const _Heading('You are here'),
            _JourneyCard(j, _time(days(j))),
          ],
          for (final (name, from, to) in const [
            ('In a few days', 0, 7),
            ('In a few weeks', 7, 45),
            ('For the long run', 45, 1 << 30),
          ])
            if (others.where((j) => days(j) > from && days(j) <= to).toList()
                case final list when list.isNotEmpty) ...[
              _Heading(name),
              for (final j in list) _JourneyCard(j, _time(days(j))),
            ],
        ],
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 14),
    child: Semantics(
      header: true,
      child: Text(
        text,
        style: const TextStyle(fontSize: 21, fontVariations: wide),
      ),
    ),
  );
}

class _JourneyCard extends StatelessWidget {
  const _JourneyCard(this.journey, this.time);

  final Journey journey;
  final String time;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final c = Theme.of(context).colorScheme;
    final j = journey, on = app.journey == j;
    final km = app.units.distance(j.km * 1000);
    return Bouncy(
      scale: .98,
      child: Material(
        color: c.surfaceContainerLow,
        borderRadius: BorderRadius.circular(24),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => openJourney(context, j),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Hero(
                  tag: j.id,
                  child: JourneyScene(
                    journey: j,
                    doneKm: on ? app.journeyKm : null,
                    height: 210,
                    live: false,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 5,
                  children: [
                    Row(
                      spacing: 8,
                      children: [
                        Expanded(
                          child: Text(
                            j.name,
                            style: const TextStyle(
                              fontSize: 19,
                              fontVariations: wide,
                            ),
                          ),
                        ),
                        if (app.finishedJourneys.contains(j.id))
                          const Pill(Icons.check, 'Walked', Hue.time),
                      ],
                    ),
                    Note(j.detail),
                    Text(
                      '${_short(km)} '
                      '${app.units.distanceUnit}  ·  $time',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (on)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: ProgressBar(app.journeyKm / j.km),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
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

  Future<void> _start(AppState app) async {
    if (app.journey != null &&
        // A finished one is kept, so there is nothing to lose.
        app.journeyKm < app.journey!.km &&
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
    final days = ((j.km - done) / app.usualKm).ceil();
    String far(double km) {
      return '${_short(units.distance(km * 1000))} ${units.distanceUnit}';
    }

    String high(double m) => units.imperial
        ? '${fmtInt((m * 3.28084).round())} ft'
        : '${fmtInt(m.round())} m';
    return Scaffold(
      appBar: AppBar(
        title: FittedBox(fit: BoxFit.scaleDown, child: Text(j.name)),
        actions: [
          if (on)
            IconButton(
              tooltip: 'Share',
              icon: const Icon(Icons.ios_share),
              onPressed: () => openStory(context, journeyStory(app)!),
            ),
        ],
      ),
      body: PageList(
        children: [
          Column(
            children: [
              // Past the page's margins, from edge to edge.
              SizedBox(
                height: 420,
                child: OverflowBox(
                  maxWidth: MediaQuery.sizeOf(context).width,
                  child: Hero(
                    tag: j.id,
                    child: JourneyScene(
                      journey: j,
                      doneKm: on ? done : null,
                      selected: _selected,
                      height: 420,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              const Note('Drag to look around. Tap to fly the route again.'),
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
            'Real ground from satellites; low hills are drawn taller than they '
            'are. Distances are approximate.\n\n'
            'Pictures: Sentinel-2 cloudless by EOX, CC BY 4.0 (contains '
            'modified Copernicus Sentinel data 2016 and 2017). Heights: '
            'Terrain Tiles, from USGS, Copernicus EU-DEM and others. Paths: '
            '© OpenStreetMap contributors. The Moon: NASA Scientific '
            'Visualization Studio.',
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
