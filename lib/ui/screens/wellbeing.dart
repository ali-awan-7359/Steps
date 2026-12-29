import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_state.dart';
import '../../data/models.dart';
import '../../logic/dates.dart';
import '../../logic/metrics.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/progress_ring.dart';
import '../widgets/rolling_number.dart';
import '../widgets/touch.dart';

const _moods = [
  (Icons.sentiment_very_dissatisfied, 'Awful'),
  (Icons.sentiment_dissatisfied, 'Low'),
  (Icons.sentiment_neutral, 'Okay'),
  (Icons.sentiment_satisfied, 'Good'),
  (Icons.sentiment_very_satisfied, 'Great'),
];

String _hm(Duration d) => '${d.inHours}h ${d.inMinutes % 60}m';

class WellbeingScreen extends StatelessWidget {
  const WellbeingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Wellbeing')),
      body: PageList(
        children: [
          _mood(context, app),
          _water(context, app),
          const _FastPanel(),
          _sleep(context, app),
          _weight(context, app),
          _heart(context, app),
          _measurements(context, app),
        ],
      ),
    );
  }

  Widget _mood(BuildContext context, AppState app) {
    final now = DateTime.now();
    final all = app.logsOf(LogKind.mood);
    LogEntry? on(DateTime d) =>
        all.where((l) => dayOf(l.at) == dayOf(d)).lastOrNull;
    final today = on(now);
    final c = Theme.of(context).colorScheme;
    return Panel(
      title: 'How do you feel?',
      icon: Icons.mood,
      color: Hue.mood,
      child: Column(
        spacing: 16,
        children: [
          Row(
            children: [
              for (final (i, (icon, label)) in _moods.indexed)
                Expanded(
                  child: InkResponse(
                    onTap: () {
                      HapticFeedback.lightImpact();
                      app.putLog(
                        LogEntry(
                          id: today?.id,
                          kind: LogKind.mood,
                          at: now,
                          value: i + 1,
                        ),
                      );
                    },
                    child: Semantics(
                      selected: today?.value == i + 1,
                      button: true,
                      child: Column(
                        spacing: 4,
                        children: [
                          AnimatedScale(
                            scale: today?.value == i + 1 ? 1.25 : 1,
                            duration: const Duration(milliseconds: 350),
                            curve: Curves.elasticOut,
                            child: Icon(
                              icon,
                              size: 38,
                              color: today?.value == i + 1
                                  ? Hue.mood
                                  : c.onSurfaceVariant,
                            ),
                          ),
                          Text(label, style: const TextStyle(fontSize: 12)),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
          if (all.length > 1)
            _WeekRow((d) {
              final m = on(d);
              return m == null
                  ? Icon(Icons.remove, color: c.outlineVariant)
                  : Icon(
                      _moods[(m.value.round() - 1).clamp(0, 4)].$1,
                      color: Hue.mood,
                      semanticLabel:
                          _moods[(m.value.round() - 1).clamp(0, 4)].$2,
                    );
            }),
        ],
      ),
    );
  }

  Future<void> _drink(BuildContext context, AppState app) async {
    unawaited(HapticFeedback.mediumImpact());
    await app.addWater(app.cupMl);
  }

  Widget _water(BuildContext context, AppState app) {
    final now = DateTime.now();
    final drunk = app.waterOn(now);
    final today = [
      for (final w in app.water)
        if (dayOf(w.at) == dayOf(now)) w,
    ];
    return Panel(
      title: 'Water',
      icon: Icons.water_drop,
      color: Hue.water,
      trailing: today.isEmpty
          ? null
          : TextButton(
              onPressed: () => app.removeWater(today.last),
              child: const Text('Undo last'),
            ),
      child: Column(
        spacing: 16,
        children: [
          Row(
            spacing: 20,
            children: [
              Tooltip(
                message: 'Tap the glass to drink ${app.cupMl} ml',
                child: Bouncy(
                  scale: .9,
                  child: GestureDetector(
                    onTap: () => _drink(context, app),
                    child: WaterGlass(drunk / app.waterGoal),
                  ),
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 10,
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: RollingNumber(
                        '${fmtInt(drunk)} ml',
                        style: const TextStyle(
                          fontSize: 32,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    Note('of ${fmtInt(app.waterGoal)} ml'),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: Hue.water,
                        foregroundColor: onAccent,
                      ),
                      onPressed: () => _drink(context, app),
                      icon: const Icon(Icons.add),
                      label: Text('${app.cupMl} ml'),
                    ),
                    OutlinedButton(
                      onPressed: () async {
                        final v = await askNumber(
                          context,
                          title: 'Add water',
                          min: 10,
                          max: 3000,
                          unit: 'ml',
                        );
                        if (v != null) await app.addWater(v.round());
                      },
                      child: const Text('Other amount'),
                    ),
                  ],
                ),
              ),
            ],
          ),
          _WeekRow((d) {
            final ml = app.waterOn(d);
            return ProgressRing(
              fraction: ml / app.waterGoal,
              size: 30,
              stroke: 5,
              color: Hue.water,
            );
          }),
        ],
      ),
    );
  }

  Widget _sleep(BuildContext context, AppState app) {
    final nights = app.logsOf(LogKind.sleep);
    Duration of(DateTime d) => nights
        .where((n) => dayOf(n.end!) == dayOf(d))
        .fold(Duration.zero, (a, n) => a + n.lengthAt(n.end!));
    final last = nights.lastOrNull;
    final week = [for (var i = 0; i < 7; i++) of(addDays(DateTime.now(), -i))]
        .where((d) => d > Duration.zero)
        .toList();
    return Panel(
      title: 'Sleep',
      icon: Icons.bedtime,
      color: Hue.sleep,
      trailing: FilledButton.tonal(
        onPressed: () => _logSleep(context, app),
        child: const Text('Log'),
      ),
      child: last == null
          ? const Note(
              'Log a night here, or connect Health Connect in Settings to '
              'bring in nights from Samsung Health.',
            )
          : Column(
              spacing: 16,
              children: [
                StatRow([
                  Stat(_hm(last.lengthAt(last.end!)), shortDay(last.end!)),
                  Stat(
                    '${clock(last.at)}–${clock(last.end!)}',
                    'asleep to awake',
                  ),
                  if (week.isNotEmpty)
                    Stat(
                      _hm(week.reduce((a, b) => a + b) ~/ week.length),
                      'this week’s average',
                    ),
                ]),
                _WeekRow(
                  (d) => ProgressRing(
                    fraction: of(d).inMinutes / 480,
                    size: 30,
                    stroke: 5,
                    color: Hue.sleep,
                  ),
                ),
                const Note('A full ring is 8 hours.'),
              ],
            ),
    );
  }

  Future<void> _logSleep(BuildContext context, AppState app) async {
    final from = await showTimePicker(
      context: context,
      helpText: 'When did you fall asleep?',
      initialTime: const TimeOfDay(hour: 23, minute: 0),
    );
    if (from == null || !context.mounted) return;
    final to = await showTimePicker(
      context: context,
      helpText: 'When did you wake up?',
      initialTime: const TimeOfDay(hour: 7, minute: 0),
    );
    if (to == null || !context.mounted) return;
    final now = DateTime.now();
    var end = DateTime(now.year, now.month, now.day, to.hour, to.minute);
    if (end.isAfter(now)) end = end.subtract(const Duration(days: 1));
    var start = DateTime(end.year, end.month, end.day, from.hour, from.minute);
    if (!start.isBefore(end)) start = start.subtract(const Duration(days: 1));
    if (end.difference(start) > const Duration(hours: 16)) {
      return toast(context, 'That is over 16 hours. Check the times.');
    }
    // Logging the same night again corrects it.
    final same = app
        .logsOf(LogKind.sleep)
        .where((n) => n.at.isBefore(end) && start.isBefore(n.end!))
        .firstOrNull;
    await app.putLog(
      LogEntry(id: same?.id, kind: LogKind.sleep, at: start, end: end),
    );
  }

  Widget _weight(BuildContext context, AppState app) {
    final bmi = app.body.bmi;
    final list = app.weights;
    return Panel(
      title: 'Weight',
      icon: Icons.monitor_weight,
      color: Hue.time,
      trailing: FilledButton.tonal(
        onPressed: () async {
          final imperial = app.units.imperial;
          final v = await pickValue(
            context,
            title: 'Today’s weight',
            value: app.units.weight(app.weightKg),
            min: imperial ? 50 : 25,
            max: imperial ? 600 : 275,
            step: imperial ? .5 : .1,
            format: (v) => '${v.toStringAsFixed(1)} ${app.units.weightUnit}',
          );
          if (v != null) {
            await app.setWeight(dayOf(DateTime.now()), app.units.toKg(v));
          }
        },
        child: const Text('Log'),
      ),
      child: list.isEmpty
          ? const Note('Log your weight to see your BMI and trend.')
          : Column(
              children: [
                StatRow([
                  Stat(app.units.weightText(list.last.kg), 'latest'),
                  Stat(bmi.toStringAsFixed(1), 'BMI, ${bmiLabel(bmi)}'),
                  Stat(
                    '${list.last.kg >= list.first.kg ? '+' : '−'}'
                        '${app.units.weightText((list.last.kg - list.first.kg).abs())}',
                    'since ${shortDay(list.first.day)}',
                  ),
                ]),
                if (list.length > 1) ...[
                  const SizedBox(height: 16),
                  CustomPaint(
                    size: const Size(double.infinity, 110),
                    painter: _TrendPainter(
                      list,
                      Hue.time,
                      Theme.of(context).colorScheme.outlineVariant,
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                for (final w in list.reversed.take(5))
                  Row(
                    children: [
                      Expanded(child: Text(shortDay(w.day))),
                      Text(app.units.weightText(w.kg)),
                      IconButton(
                        tooltip: 'Delete entry',
                        icon: const Icon(Icons.close, size: 18),
                        onPressed: () {
                          app.removeWeight(w);
                          toast(
                            context,
                            'Weight removed',
                            undo: () => app.setWeight(w.day, w.kg),
                          );
                        },
                      ),
                    ],
                  ),
              ],
            ),
    );
  }

  Widget _heart(BuildContext context, AppState app) {
    final list = app.logsOf(LogKind.heart);
    return Panel(
      title: 'Heart rate',
      icon: Icons.favorite,
      color: Hue.heart,
      trailing: FilledButton.tonal(
        onPressed: () async {
          final v = await askNumber(
            context,
            title: 'Heart rate',
            min: 30,
            max: 230,
            unit: 'bpm',
            help: 'Count your pulse for 30 seconds and double it.',
          );
          if (v != null) {
            await app.putLog(
              LogEntry(kind: LogKind.heart, at: DateTime.now(), value: v),
            );
          }
        },
        child: const Text('Log'),
      ),
      child: list.isEmpty
          ? const Note('Log your resting pulse to follow it over time.')
          : Column(
              children: [
                for (final l in list.reversed.take(5))
                  _LogRow(l, '${l.value.round()} bpm'),
              ],
            ),
    );
  }

  Widget _measurements(BuildContext context, AppState app) {
    final inch = app.units.imperial;
    final unit = inch ? 'in' : 'cm';
    double show(double cm) => inch ? cm / 2.54 : cm;
    return Panel(
      title: 'Measurements',
      icon: Icons.straighten,
      color: Hue.fast,
      child: Row(
        spacing: 8,
        children: [
          for (final (kind, label) in const [
            (LogKind.waist, 'Waist'),
            (LogKind.chest, 'Chest'),
            (LogKind.hips, 'Hips'),
          ])
            Expanded(
              child: Builder(
                builder: (_) {
                  final list = app.logsOf(kind);
                  final change = list.length < 2
                      ? null
                      : show(list.last.value - list.first.value);
                  return InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () async {
                      final v = await askNumber(
                        context,
                        title: label,
                        min: show(30).roundToDouble(),
                        max: show(250).roundToDouble(),
                        initial: list.isEmpty ? null : show(list.last.value),
                        unit: unit,
                        digits: 1,
                      );
                      if (v != null) {
                        await app.putLog(
                          LogEntry(
                            kind: kind,
                            at: DateTime.now(),
                            value: inch ? v * 2.54 : v,
                          ),
                        );
                      }
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Stat(
                        list.isEmpty
                            ? '+'
                            : '${show(list.last.value).toStringAsFixed(1)} $unit',
                        change == null
                            ? label
                            : '$label, ${change >= 0 ? '+' : '−'}'
                                  '${change.abs().toStringAsFixed(1)}',
                      ),
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

class _LogRow extends StatelessWidget {
  const _LogRow(this.entry, this.value);

  final LogEntry entry;
  final String value;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(child: Text('${shortDay(entry.at)}, ${clock(entry.at)}')),
      Text(value),
      IconButton(
        tooltip: 'Delete entry',
        icon: const Icon(Icons.close, size: 18),
        onPressed: () {
          final app = AppScope.of(context)..removeLog(entry);
          toast(context, 'Removed', undo: () => app.putLog(entry));
        },
      ),
    ],
  );
}

/// The last seven days, each with its own small picture.
class _WeekRow extends StatelessWidget {
  const _WeekRow(this.build7);

  final Widget Function(DateTime day) build7;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    return Row(
      children: [
        for (var i = 6; i >= 0; i--)
          Expanded(
            child: Column(
              spacing: 6,
              children: [
                build7(addDays(now, -i)),
                Text(
                  weekdayNames[addDays(now, -i).weekday - 1].substring(0, 1),
                  style: TextStyle(
                    fontSize: 12,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Fasting timer. Kept to everyday lengths on purpose.
class _FastPanel extends StatefulWidget {
  const _FastPanel();

  @override
  State<_FastPanel> createState() => _FastPanelState();
}

class _FastPanelState extends State<_FastPanel> {
  static const _lengths = [12, 14, 16];
  int _hours = 12;
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 30), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final now = DateTime.now();
    final fast = app.activeFast;
    final done = app.logsOf(LogKind.fast).where((f) => f.end != null).toList();
    return Panel(
      title: 'Fasting timer',
      icon: Icons.hourglass_bottom,
      color: Hue.fast,
      child: fast == null
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: [
                SegmentedButton<int>(
                  showSelectedIcon: false,
                  segments: [
                    for (final h in _lengths)
                      ButtonSegment(value: h, label: Text('$h hours')),
                  ],
                  selected: {_hours},
                  onSelectionChanged: (s) => setState(() => _hours = s.first),
                ),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: Hue.fast,
                    foregroundColor: onAccent,
                  ),
                  onPressed: () => app.putLog(
                    LogEntry(
                      kind: LogKind.fast,
                      at: now,
                      value: _hours.toDouble(),
                    ),
                  ),
                  child: const Text('Start fasting'),
                ),
                if (done.isNotEmpty)
                  Text(
                    'Last fast: ${_hm(done.last.lengthAt(now))}, '
                    '${shortDay(done.last.end!)}',
                  ),
                const Note(
                  'Not suitable if you are under 18, pregnant, diabetic or '
                  'have had an eating disorder. Stop if you feel unwell.',
                ),
              ],
            )
          : Row(
              spacing: 20,
              children: [
                ProgressRing(
                  fraction: fast.lengthAt(now).inMinutes / (fast.value * 60),
                  size: 130,
                  stroke: 13,
                  color: Hue.fast,
                  child: Text(
                    _hm(fast.lengthAt(now)),
                    style: const TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 10,
                    children: [
                      Text(
                        fast.lengthAt(now).inMinutes >= fast.value * 60
                            ? '${fast.value.round()} hours reached'
                            : 'Until ${clock(fast.at.add(Duration(hours: fast.value.round())))}',
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      FilledButton.tonal(
                        onPressed: () => app.putLog(
                          LogEntry(
                            id: fast.id,
                            kind: LogKind.fast,
                            at: fast.at,
                            value: fast.value,
                            end: now,
                          ),
                        ),
                        child: const Text('End fast'),
                      ),
                      TextButton(
                        onPressed: () => app.removeLog(fast),
                        child: const Text('Discard'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}

/// A glass that fills up, with a gentle wave on top.
class WaterGlass extends StatelessWidget {
  const WaterGlass(this.fraction, {super.key});

  final double fraction;

  @override
  Widget build(BuildContext context) => Semantics(
    label: '${(fraction * 100).round()}% of your water goal',
    child: TweenAnimationBuilder(
      tween: Tween<double>(begin: 0, end: fraction.clamp(0, 1)),
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 900),
      curve: Curves.easeOutCubic,
      builder: (context, v, _) => CustomPaint(
        size: const Size(104, 150),
        painter: _GlassPainter(
          v,
          Theme.of(context).colorScheme.surfaceContainerHighest,
        ),
      ),
    ),
  );
}

class _GlassPainter extends CustomPainter {
  _GlassPainter(this.v, this.glass);

  final double v;
  final Color glass;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final cup = Path()
      ..moveTo(4, 4)
      ..lineTo(w - 4, 4)
      ..lineTo(w - 15, h - 18)
      ..quadraticBezierTo(w - 17, h - 4, w - 31, h - 4)
      ..lineTo(31, h - 4)
      ..quadraticBezierTo(17, h - 4, 15, h - 18)
      ..close();
    canvas
      ..drawPath(cup, Paint()..color = glass)
      ..save()
      ..clipPath(cup);
    if (v > 0) {
      final y = h - 4 - (h - 24) * v;
      Path wave(double phase, double lift) {
        final p = Path()..moveTo(0, h);
        for (var x = 0.0; x <= w; x += 3) {
          p.lineTo(x, y - lift + 4 * math.sin(x / w * 2 * math.pi + phase));
        }
        return p
          ..lineTo(w, h)
          ..close();
      }

      canvas
        ..drawPath(
          wave(v * 8, 4),
          Paint()..color = Hue.water.withValues(alpha: .4),
        )
        ..drawPath(wave(v * 8 + 2, 0), Paint()..color = Hue.water);
    }
    canvas
      ..drawRRect(
        RRect.fromLTRBR(18, 16, 25, h - 40, const Radius.circular(4)),
        Paint()..color = Colors.white.withValues(alpha: .22),
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_GlassPainter o) => o.v != v || o.glass != glass;
}

/// Weight over time. Values are listed underneath, so the line has no labels.
class _TrendPainter extends CustomPainter {
  _TrendPainter(this.list, this.color, this.grid);

  final List<WeightEntry> list;
  final Color color, grid;

  @override
  void paint(Canvas canvas, Size size) {
    final lo = list.map((w) => w.kg).reduce(math.min) - 1;
    final hi = list.map((w) => w.kg).reduce(math.max) + 1;
    final span = daysBetween(list.first.day, list.last.day);
    final box = (Offset.zero & size).deflate(6);
    final points = [
      for (final w in list)
        Offset(
          box.left + box.width * daysBetween(list.first.day, w.day) / span,
          box.bottom - box.height * (w.kg - lo) / (hi - lo),
        ),
    ];
    canvas
      ..drawLine(box.bottomLeft, box.bottomRight, Paint()..color = grid)
      ..drawPath(
        Path()
          ..addPolygon(points, false)
          ..lineTo(points.last.dx, box.bottom)
          ..lineTo(points.first.dx, box.bottom)
          ..close(),
        Paint()..color = color.withValues(alpha: .16),
      )
      ..drawPath(
        Path()..addPolygon(points, false),
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      )
      ..drawCircle(points.last, 5, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_TrendPainter o) => o.list != list || o.color != color;
}
