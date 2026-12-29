import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_state.dart';
import '../../data/models.dart';
import '../../logic/coach.dart';
import '../../logic/dates.dart';
import '../../logic/metrics.dart';
import '../../logic/plans.dart';
import '../../services/workout_tracker.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/route_map.dart';
import '../widgets/touch.dart';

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
  SessionPlan? _plan;
  bool _starting = false;

  void _open() => Navigator.push(
    context,
    MaterialPageRoute<void>(builder: (_) => LiveWorkout(widget.tracker)),
  );

  Future<void> _startSession(TrainingPlan plan, SessionPlan session) {
    setState(() {
      _type = plan.type;
      _plan = session;
    });
    return _start();
  }

  Future<void> _start() async {
    setState(() => _starting = true);
    final indoor = _indoor && _type.onFoot;
    final problem = indoor ? null : await WorkoutTracker.prepareGps();
    if (problem == null) {
      if (!mounted) return;
      if (!await countdown(context)) {
        if (mounted) setState(() => _starting = false);
        return;
      }
      await widget.tracker.start(
        _type,
        noGps: indoor,
        session: _type.onFoot ? _plan : null,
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
      appBar: AppBar(title: const Text('Train')),
      body: ListenableBuilder(
        listenable: widget.tracker,
        builder: (context, _) => PageList(
          children: [
            if (widget.tracker.status != TrackerStatus.idle)
              Panel(
                title: '${widget.tracker.type.label} in progress',
                icon: workoutIcon(widget.tracker.type),
                child: MainButton(
                  onPressed: _open,
                  label:
                      'Return to workout  ·  '
                      '${fmtStopwatch(widget.tracker.elapsedMs)}',
                ),
              )
            else
              _setup(app),
            _plans(app),
            if (app.workouts.isEmpty)
              const Panel(
                child: Note('Your finished workouts will be listed here.'),
              ),
            for (final w in app.workouts)
              Panel(
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(builder: (_) => WorkoutDetail(w)),
                ),
                child: Row(
                  spacing: 14,
                  children: [
                    if (w.hasRoute)
                      RouteSketch(w.segments)
                    else
                      IconBubble(
                        workoutIcon(w.type),
                        Look.of(context).accent.color,
                        size: 56,
                      ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            app.units.distanceText(w.distanceM),
                            style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Note(
                            '${w.type.label}  ·  ${fmtStopwatch(w.movingMs)}  ·  '
                            '${w.kcal.round()} kcal',
                          ),
                          Note('${shortDay(w.start)}, ${clock(w.start)}'),
                        ],
                      ),
                    ),
                    const Icon(Icons.chevron_right),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _typeButton(WorkoutType t, Accent accent) {
    final on = _type == t;
    final c = Theme.of(context).colorScheme;
    return Semantics(
      selected: on,
      button: true,
      child: Bouncy(
        scale: .9,
        child: GestureDetector(
          onTap: () {
            HapticFeedback.selectionClick();
            setState(() => _type = t);
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: const EdgeInsets.symmetric(vertical: 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              color: on ? accent.color : c.surfaceContainerHighest,
            ),
            child: Column(
              spacing: 4,
              children: [
                Icon(
                  workoutIcon(t),
                  size: 28,
                  color: on ? onAccent : c.onSurfaceVariant,
                ),
                FittedBox(
                  child: Text(
                    t.label,
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: on ? onAccent : c.onSurface,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _plans(AppState app) {
    final plan = app.plan;
    final next = app.nextSession;
    if (plan != null) {
      final busy = _starting || widget.tracker.status != TrackerStatus.idle;
      return Panel(
        title: plan.name,
        icon: Icons.flag,
        color: Hue.mood,
        trailing: TextButton(
          onPressed: () async {
            if (next == null ||
                await confirm(
                  context,
                  title: 'Leave ${plan.name}?',
                  body: 'Your place in the plan will be forgotten.',
                  action: 'Leave',
                )) {
              await app.startPlan(null);
            }
          },
          child: Text(next == null ? 'Done' : 'Leave'),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            ProgressBar(app.planDone / plan.sessions.length, color: Hue.mood),
            Text(
              next == null
                  ? 'You finished the whole plan. Brilliant!'
                  : '${app.planDone} of ${plan.sessions.length} sessions done',
            ),
            if (next != null) ...[
              Text(
                '${next.name}  ·  ${next.totalSec ~/ 60} min',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              StageStrip(next),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: Hue.mood,
                  foregroundColor: onAccent,
                ),
                onPressed: busy ? null : () => _startSession(plan, next),
                child: const Text('Start session'),
              ),
            ],
          ],
        ),
      );
    }
    return Panel(
      title: 'Training plans',
      icon: Icons.flag,
      color: Hue.mood,
      child: Column(
        spacing: 16,
        children: [
          for (final p in TrainingPlan.all)
            Row(
              spacing: 12,
              children: [
                IconBubble(workoutIcon(p.type), Hue.mood, size: 44),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        p.name,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Note(
                        '${p.detail}. ${p.weeks} weeks, ${p.perWeek} a week.',
                      ),
                    ],
                  ),
                ),
                FilledButton.tonal(
                  onPressed: () => app.startPlan(p),
                  child: const Text('Join'),
                ),
              ],
            ),
          const Note(
            'If you have a health condition or have not exercised for a long '
            'time, check with your doctor first.',
          ),
        ],
      ),
    );
  }

  Widget _setup(AppState app) {
    // Without GPS, iOS suspends the app once the screen is off.
    final canInterval =
        _type.onFoot && (!_indoor || app.source.runsInBackground);
    if (!canInterval) _plan = null;
    final accent = Look.of(context).accent;
    return Panel(
      title: 'New workout',
      icon: Icons.play_arrow,
      color: accent.color,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            spacing: 8,
            children: [
              for (final t in WorkoutType.values)
                Expanded(child: _typeButton(t, accent)),
            ],
          ),
          const SizedBox(height: 8),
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
            DropdownMenu<SessionPlan?>(
              key: ValueKey(_type),
              expandedInsets: EdgeInsets.zero,
              label: const Text('Coach'),
              initialSelection: _plan,
              onSelected: (p) => setState(() => _plan = p),
              dropdownMenuEntries: [
                const DropdownMenuEntry(value: null, label: 'Off'),
                for (final p in SessionPlan.presets)
                  DropdownMenuEntry(
                    value: p,
                    label: '${p.name}, ${p.totalSec ~/ 60} min',
                  ),
              ],
            ),
          ],
          const SizedBox(height: 16),
          MainButton(
            onPressed: _starting ? null : _start,
            icon: Icons.play_arrow,
            label: 'Start ${_type.label.toLowerCase()}',
          ),
        ],
      ),
    );
  }
}

Color effortColor(Effort e) => switch (e) {
  Effort.easy => Hue.distance,
  Effort.brisk => Hue.fast,
  Effort.run => Hue.heart,
};

/// The stages of a session side by side, as wide as they are long.
class StageStrip extends StatelessWidget {
  const StageStrip(this.plan, {super.key, this.current});

  final SessionPlan plan;
  final int? current;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: 8,
    children: [
      Row(
        spacing: 2,
        children: [
          for (final (i, s) in plan.stages.indexed)
            Expanded(
              flex: s.seconds,
              child: Container(
                height: s.effort == Effort.easy ? 14 : 26,
                decoration: BoxDecoration(
                  color: effortColor(s.effort).withValues(
                    alpha: current == null || current == i ? 1 : .35,
                  ),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
        ],
      ),
      Wrap(
        spacing: 14,
        children: [
          for (final e in Effort.values)
            if (plan.stages.any((s) => s.effort == e))
              Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 5,
                children: [
                  Icon(Icons.circle, size: 10, color: effortColor(e)),
                  Note(e.label),
                ],
              ),
        ],
      ),
    ],
  );
}

/// The route as a small drawing, without loading a map.
class RouteSketch extends StatelessWidget {
  const RouteSketch(this.segments, {super.key});

  final List<List<RoutePoint>> segments;

  @override
  Widget build(BuildContext context) => Container(
    width: 56,
    height: 56,
    padding: const EdgeInsets.all(9),
    decoration: BoxDecoration(
      color: Look.of(context).accent.color.withValues(alpha: .14),
      borderRadius: BorderRadius.circular(18),
    ),
    child: CustomPaint(
      painter: _SketchPainter(segments, Look.of(context).accent),
    ),
  );
}

class _SketchPainter extends CustomPainter {
  _SketchPainter(this.segments, this.accent);

  final List<List<RoutePoint>> segments;
  final Accent accent;

  @override
  void paint(Canvas canvas, Size size) {
    final all = [for (final s in segments) ...s];
    double lo(num Function(RoutePoint) f) => all.map(f).reduce(math.min) + .0;
    double hi(num Function(RoutePoint) f) => all.map(f).reduce(math.max) + .0;
    final south = lo((p) => p.lat), north = hi((p) => p.lat);
    final west = lo((p) => p.lng), east = hi((p) => p.lng);
    // Longitude degrees are narrower away from the equator.
    final squeeze = math.cos((south + north) / 2 * math.pi / 180);
    final span = math.max(
      math.max(north - south, (east - west) * squeeze),
      1e-6,
    );
    final k = size.width / span;
    final dx = (size.width - (east - west) * squeeze * k) / 2;
    final dy = (size.height - (north - south) * k) / 2;
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = accent.color;
    for (final s in segments) {
      canvas.drawPath(
        Path()..addPolygon([
          for (final p in s)
            Offset(dx + (p.lng - west) * squeeze * k, dy + (north - p.lat) * k),
        ], false),
        pen,
      );
    }
  }

  @override
  bool shouldRepaint(_SketchPainter o) => o.segments != segments;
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
                      if (tracker.plan case final plan?) ...[
                        Text(
                          phase == null
                              ? 'Session complete'
                              : '${phase.stage.effort.label}  '
                                    '${fmtStopwatch(phase.remainingSec * 1000)}',
                          style: t.headlineMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: phase == null
                                ? null
                                : effortColor(phase.stage.effort),
                          ),
                        ),
                        Note(
                          phase?.next == null
                              ? ' '
                              : 'Next: ${phase!.next!.effort.label.toLowerCase()} '
                                    'for ${fmtStopwatch(phase.next!.seconds * 1000)}',
                        ),
                        const SizedBox(height: 8),
                        StageStrip(plan, current: phase?.index ?? -1),
                      ],
                      Text(
                        fmtStopwatch(tracker.elapsedMs),
                        style: t.displayLarge?.copyWith(
                          fontWeight: FontWeight.w800,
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
                            child: HoldButton(
                              label: 'Finish',
                              onDone: () => _finish(context),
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
