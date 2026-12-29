import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../app_state.dart';
import '../../data/models.dart';
import '../../logic/dates.dart';
import '../../logic/metrics.dart';
import '../widgets/common.dart';
import '../widgets/progress_ring.dart';

class HealthScreen extends StatelessWidget {
  const HealthScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Health')),
      body: PageList(children: [_water(context, app), _weight(context, app)]),
    );
  }

  Widget _water(BuildContext context, AppState app) {
    final now = DateTime.now();
    final drunk = app.waterOn(now);
    final today = [
      for (final w in app.water)
        if (dayOf(w.at) == dayOf(now)) w,
    ];
    final t = Theme.of(context).textTheme;
    return Panel(
      title: 'Water',
      child: Column(
        children: [
          ProgressRing(
            fraction: drunk / app.waterGoal,
            size: 150,
            stroke: 12,
            child: Column(
              children: [
                Text(fmtInt(drunk), style: t.headlineMedium),
                Text('of ${fmtInt(app.waterGoal)} ml'),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            alignment: WrapAlignment.center,
            children: [
              FilledButton.icon(
                onPressed: () => app.addWater(app.cupMl),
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
              if (today.isNotEmpty)
                TextButton(
                  onPressed: () => app.removeWater(today.last),
                  child: const Text('Undo last'),
                ),
            ],
          ),
          const SizedBox(height: 12),
          StatRow([
            for (var i = 6; i >= 0; i--)
              Stat(
                '${(app.waterOn(addDays(now, -i)) / 1000).toStringAsFixed(1)} L',
                i == 0
                    ? 'Today'
                    : weekdayNames[addDays(now, -i).weekday - 1].substring(
                        0,
                        3,
                      ),
              ),
          ]),
        ],
      ),
    );
  }

  Widget _weight(BuildContext context, AppState app) {
    final bmi = app.body.bmi;
    final list = app.weights;
    return Panel(
      title: 'Weight',
      trailing: FilledButton.tonal(
        onPressed: () async {
          final v = await askNumber(
            context,
            title: "Today's weight",
            min: app.units.weight(20).roundToDouble(),
            max: app.units.weight(400).roundToDouble(),
            initial: app.units.weight(app.weightKg),
            unit: app.units.weightUnit,
            digits: 1,
          );
          if (v != null) {
            await app.setWeight(dayOf(DateTime.now()), app.units.toKg(v));
          }
        },
        child: const Text('Log weight'),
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
                    size: const Size(double.infinity, 120),
                    painter: _TrendPainter(
                      list,
                      Theme.of(context).colorScheme.primary,
                      Theme.of(context).colorScheme.outlineVariant,
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                for (final w in list.reversed.take(10))
                  Row(
                    children: [
                      Expanded(child: Text(shortDay(w.day))),
                      Text(app.units.weightText(w.kg)),
                      IconButton(
                        tooltip: 'Delete entry',
                        icon: const Icon(Icons.close, size: 18),
                        onPressed: () => app.removeWeight(w),
                      ),
                    ],
                  ),
              ],
            ),
    );
  }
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
    canvas.drawLine(box.bottomLeft, box.bottomRight, Paint()..color = grid);
    canvas.drawPath(
      Path()..addPolygon(points, false),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.drawCircle(points.last, 4, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_TrendPainter o) => o.list != list || o.color != color;
}
