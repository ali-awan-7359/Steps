import 'package:material_ui/material_ui.dart';

import '../../logic/dates.dart';
import '../../logic/history.dart';
import '../../logic/metrics.dart';
import '../theme.dart';

/// Half a year of days, one column per week; stronger means closer to the goal.
class Heatmap extends StatefulWidget {
  const Heatmap(this.history, {super.key});

  final StepHistory history;

  @override
  State<Heatmap> createState() => _HeatmapState();
}

class _HeatmapState extends State<Heatmap> {
  static const _weeks = 22, _gap = 3.0;
  DateTime? _day;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final today = dayOf(DateTime.now());
    final first = addDays(weekStart(today), -7 * (_weeks - 1));
    final muted = t.textTheme.bodySmall?.copyWith(
      color: t.colorScheme.onSurfaceVariant,
    );
    final accent = Look.of(context).accent.color;
    final empty = t.colorScheme.surfaceContainerHighest;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        Text(
          _day == null
              ? 'Touch a day for details'
              : '${shortDay(_day!)}   '
                    '${fmtInt(widget.history.day(_day!).steps)} steps',
          style: muted,
        ),
        LayoutBuilder(
          builder: (_, box) {
            final cell = (box.maxWidth + _gap) / _weeks;
            return GestureDetector(
              onTapDown: (d) {
                final w = (d.localPosition.dx / cell).floor();
                final day = addDays(
                  first,
                  w * 7 + (d.localPosition.dy / cell).floor().clamp(0, 6),
                );
                setState(() => _day = day.isAfter(today) ? null : day);
              },
              child: Semantics(
                label:
                    'Activity calendar. The day by day list has the numbers.',
                child: CustomPaint(
                  size: Size(box.maxWidth, cell * 7 - _gap),
                  painter: _HeatPainter(
                    [
                      for (var i = 0; i < _weeks * 7; i++)
                        _strength(addDays(first, i), today),
                    ],
                    _day == null ? null : daysBetween(first, _day!),
                    cell,
                    accent,
                    empty,
                    t.colorScheme.onSurface,
                  ),
                ),
              ),
            );
          },
        ),
        Wrap(
          spacing: 4,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              'Since ${monthNames[first.month - 1]} ${first.year}',
              style: muted,
            ),
            const SizedBox(width: 16),
            Text('Less', style: muted),
            for (final a in _steps)
              Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  color: a == 0 ? empty : Color.lerp(empty, accent, a),
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            Text('Goal', style: muted),
          ],
        ),
      ],
    );
  }

  static const _steps = [0.0, .3, .5, .75, 1.0];

  /// Null for days that have not happened yet.
  double? _strength(DateTime d, DateTime today) {
    if (d.isAfter(today)) return null;
    final f = widget.history.day(d).steps / widget.history.goalOn(d);
    return switch (f) {
      <= 0 => 0,
      < .35 => .3,
      < .7 => .5,
      < 1 => .75,
      _ => 1,
    };
  }
}

class _HeatPainter extends CustomPainter {
  _HeatPainter(
    this.days,
    this.selected,
    this.cell,
    this.accent,
    this.empty,
    this.ink,
  );

  final List<double?> days;
  final int? selected;
  final double cell;
  final Color accent, empty, ink;

  @override
  void paint(Canvas canvas, Size size) {
    for (final (i, s) in days.indexed) {
      if (s == null) continue;
      final r = RRect.fromRectAndRadius(
        Rect.fromLTWH(
          (i ~/ 7) * cell,
          (i % 7) * cell,
          cell - _HeatmapState._gap,
          cell - _HeatmapState._gap,
        ),
        const Radius.circular(4),
      );
      canvas.drawRRect(
        r,
        Paint()..color = s == 0 ? empty : Color.lerp(empty, accent, s)!,
      );
      if (i == selected) {
        canvas.drawRRect(
          r,
          Paint()
            ..color = ink
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_HeatPainter o) => true;
}
