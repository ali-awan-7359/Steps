import 'package:material_ui/material_ui.dart';

import '../../app_state.dart';
import '../../data/models.dart';
import '../../logic/coach.dart';
import '../../logic/dates.dart';
import '../../logic/metrics.dart';
import '../../services/workout_tracker.dart';
import '../widgets/common.dart';
import '../widgets/route_map.dart';

IconData workoutIcon(WorkoutType t) => switch (t) {
  WorkoutType.walk => Icons.directions_walk,
  WorkoutType.run => Icons.directions_run,
  WorkoutType.hike => Icons.hiking,
  WorkoutType.cycle => Icons.directions_bike,
};

class WorkoutsScreen extends StatefulWidget {
  const WorkoutsScreen({super.key, required this.tracker});

  final WorkoutTracker tracker;

  @override
  State<WorkoutsScreen> createState() => _WorkoutsScreenState();
}

class _WorkoutsScreenState extends State<WorkoutsScreen> {
  WorkoutType _type = WorkoutType.walk;
  bool _indoor = false;
  IntervalPlan? _plan;
  bool _starting = false;

  void _open() => Navigator.push(
    context,
    MaterialPageRoute<void>(builder: (_) => LiveWorkout(widget.tracker)),
  );

  Future<void> _start() async {
    setState(() => _starting = true);
    final indoor = _indoor && _type.onFoot;
    final problem = indoor ? null : await WorkoutTracker.prepareGps();
    if (problem == null) {
      await widget.tracker.start(
        _type,
        noGps: indoor,
        intervals: _type.onFoot ? _plan : null,
      );
    }
    if (!mounted) return;
    setState(() => _starting = false);
    problem == null ? _open() : toast(context, problem);
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Workouts')),
      body: ListenableBuilder(
        listenable: widget.tracker,
        builder: (context, _) => PageList(
          children: [
            if (widget.tracker.status != TrackerStatus.idle)
              Panel(
                title: '${widget.tracker.type.label} in progress',
                child: FilledButton(
                  onPressed: _open,
                  child: Text(
                    'Return to workout  ·  '
                    '${fmtStopwatch(widget.tracker.elapsedMs)}',
                  ),
                ),
              )
            else
              _setup(app),
            if (app.workouts.isEmpty)
              const Panel(
                child: Note('Your finished workouts will be listed here.'),
              ),
            for (final w in app.workouts)
              Card(
                clipBehavior: Clip.antiAlias,
                child: ListTile(
                  leading: Icon(workoutIcon(w.type)),
                  title: Text(
                    '${w.type.label}  ·  ${app.units.distanceText(w.distanceM)}',
                  ),
                  subtitle: Text(
                    '${shortDay(w.start)}, ${clock(w.start)}  ·  '
                    '${fmtStopwatch(w.movingMs)}',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(builder: (_) => WorkoutDetail(w)),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _setup(AppState app) {
    // Without GPS, iOS suspends the app once the screen is off.
    final canInterval =
        _type.onFoot && (!_indoor || app.source.runsInBackground);
    if (!canInterval) _plan = null;
    return Panel(
      title: 'New workout',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            children: [
              for (final t in WorkoutType.values)
                ChoiceChip(
                  avatar: Icon(workoutIcon(t), size: 18),
                  showCheckmark: false,
                  label: Text(t.label),
                  selected: _type == t,
                  onSelected: (_) => setState(() => _type = t),
                ),
            ],
          ),
          if (_type.onFoot)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Indoors or treadmill'),
              subtitle: const Text('Measures distance from steps, without GPS'),
              value: _indoor,
              onChanged: (v) => setState(() => _indoor = v),
            ),
          if (canInterval) ...[
            const SizedBox(height: 8),
            DropdownMenu<IntervalPlan?>(
              key: ValueKey(_type),
              expandedInsets: EdgeInsets.zero,
              label: const Text('Interval coach'),
              initialSelection: _plan,
              onSelected: (p) => setState(() => _plan = p),
              dropdownMenuEntries: [
                const DropdownMenuEntry(value: null, label: 'Off'),
                for (final p in IntervalPlan.presets)
                  DropdownMenuEntry(
                    value: p,
                    label:
                        '${p.name}: ${p.rounds} × ${p.fastSec ~/ 60} min fast, '
                        '${p.slowSec ~/ 60} min easy',
                  ),
              ],
            ),
          ],
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _starting ? null : _start,
            icon: const Icon(Icons.play_arrow),
            label: const Text('Start'),
          ),
        ],
      ),
    );
  }
}

class LiveWorkout extends StatelessWidget {
  const LiveWorkout(this.tracker, {super.key});

  final WorkoutTracker tracker;

  Future<void> _finish(BuildContext context) async {
    final navigator = Navigator.of(context);
    final choice = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Finish workout?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Discard'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Keep going'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (choice == null) return;
    await tracker.finish(save: choice);
    navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final units = app.units;
    return ListenableBuilder(
      listenable: tracker,
      builder: (context, _) {
        final t = Theme.of(context).textTheme;
        final phase = tracker.phase;
        final running = tracker.status == TrackerStatus.running;
        final status =
            tracker.gpsProblem ??
            (!running
                ? 'Paused'
                : tracker.autoPaused
                ? 'Standing still'
                : null);
        return Scaffold(
          appBar: AppBar(title: Text(tracker.type.label)),
          body: SafeArea(
            child: Column(
              children: [
                if (!tracker.indoor)
                  Expanded(
                    child: RouteMap(segments: tracker.segments, follow: true),
                  )
                else
                  const Spacer(),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      if (tracker.plan != null)
                        Text(
                          phase == null
                              ? 'Intervals complete'
                              : '${phase.fast ? 'Fast' : 'Easy'}  '
                                    '${fmtStopwatch(phase.remainingSec * 1000)}  ·  '
                                    'round ${phase.round} of ${tracker.plan!.rounds}',
                          style: t.titleLarge,
                        ),
                      Text(
                        fmtStopwatch(tracker.elapsedMs),
                        style: t.displayLarge?.copyWith(
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      SizedBox(height: 24, child: Text(status ?? '')),
                      StatRow([
                        Stat(
                          units.distance(tracker.distanceM).toStringAsFixed(2),
                          units.distanceUnit,
                        ),
                        Stat(
                          tracker.type.onFoot
                              ? units.paceText(
                                  tracker.movingMs,
                                  tracker.distanceM,
                                )
                              : units.speedText(
                                  tracker.movingMs,
                                  tracker.distanceM,
                                ),
                          tracker.type.onFoot ? 'pace' : 'speed',
                        ),
                        if (tracker.type.onFoot)
                          Stat(fmtInt(tracker.steps), 'steps'),
                        Stat('${tracker.kcal.round()}', 'kcal'),
                      ]),
                      const SizedBox(height: 16),
                      Row(
                        spacing: 12,
                        children: [
                          Expanded(
                            child: FilledButton.tonal(
                              onPressed: running
                                  ? tracker.pause
                                  : tracker.resume,
                              child: Text(running ? 'Pause' : 'Resume'),
                            ),
                          ),
                          Expanded(
                            child: FilledButton(
                              onPressed: () => _finish(context),
                              child: const Text('Finish'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                if (tracker.indoor) const Spacer(),
              ],
            ),
          ),
        );
      },
    );
  }
}

class WorkoutDetail extends StatelessWidget {
  const WorkoutDetail(this.w, {super.key});

  final Workout w;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final units = app.units;
    final minutes = w.movingMs / 60000;
    return Scaffold(
      appBar: AppBar(
        title: Text('${w.type.label}, ${shortDay(w.start)}'),
        actions: [
          IconButton(
            tooltip: 'Delete workout',
            icon: const Icon(Icons.delete_outline),
            onPressed: () async {
              final navigator = Navigator.of(context);
              if (await confirm(
                context,
                title: 'Delete this workout?',
                body: 'Your daily step count stays the same.',
                action: 'Delete',
              )) {
                await app.removeWorkout(w);
                navigator.pop();
              }
            },
          ),
        ],
      ),
      body: PageList(
        children: [
          if (w.hasRoute)
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: SizedBox(
                height: 300,
                child: RouteMap(segments: w.segments),
              ),
            ),
          Panel(
            child: Column(
              spacing: 16,
              children: [
                StatRow([
                  Stat(units.distanceText(w.distanceM), 'distance'),
                  Stat(fmtStopwatch(w.movingMs), 'moving time'),
                  Stat('${w.kcal.round()}', 'kcal'),
                ]),
                StatRow([
                  Stat(units.paceText(w.movingMs, w.distanceM), 'pace'),
                  Stat(units.speedText(w.movingMs, w.distanceM), 'speed'),
                  Stat(units.elevationText(w.ascentM), 'climbed'),
                ]),
                if (w.type.onFoot)
                  StatRow([
                    Stat(fmtInt(w.steps), 'steps'),
                    Stat(
                      minutes < 0.5 ? '–' : '${(w.steps / minutes).round()}',
                      'steps per minute',
                    ),
                    Stat('${clock(w.start)}–${clock(w.end)}', 'time of day'),
                  ]),
              ],
            ),
          ),
          if (w.splitsMs.isNotEmpty)
            Panel(
              title: 'Time per kilometre',
              child: Column(
                children: [
                  for (final (i, ms) in w.splitsMs.indexed)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        children: [
                          Expanded(child: Text('Kilometre ${i + 1}')),
                          Text(fmtStopwatch(ms)),
                        ],
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
