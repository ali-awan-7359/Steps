import 'package:material_ui/material_ui.dart';

import '../../logic/coach.dart';
import '../../logic/metrics.dart';
import '../theme.dart';
import 'bar_chart.dart';

/// Today's running total against a usual day.
class PaceChart extends StatefulWidget {
  const PaceChart(this.report, {super.key});

  final PaceReport report;

  @override
  State<PaceChart> createState() => _PaceChartState();
}

class _PaceChartState extends State<PaceChart> {
  int? _hour;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final c = t.colorScheme;
    final r = widget.report;
    final h = _hour;
    final muted = t.textTheme.bodySmall?.copyWith(color: c.onSurfaceVariant);
    Widget key(Color color, String text) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 14,
          height: 4,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 6),
        Text(text, style: muted),
      ],
    );
    return Semantics(
      label:
          'Today so far ${r.today.last} steps. A usual day ends at '
          '${r.usual.last}.',
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          Wrap(
            spacing: 16,
            runSpacing: 4,
            children: [
              key(
                Look.of(context).accent.from,
                h == null || h >= r.today.length
                    ? 'Today'
                    : 'Today ${fmtInt(r.today[h])}',
              ),
              key(
                c.onSurfaceVariant,
                h == null ? 'Usual day' : 'Usual ${fmtInt(r.usual[h])}',
              ),
              if (h != null) Text('by ${h + 1}:00', style: muted),
            ],
          ),
          LayoutBuilder(
            builder: (_, box) {
              void touch(double x) => setState(
                () => _hour = (x / box.maxWidth * 24).floor().clamp(0, 23),
              );
              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapDown: (d) => touch(d.localPosition.dx),
                onHorizontalDragUpdate: (d) => touch(d.localPosition.dx),
                child: Rise(
                  builder: (v) => CustomPaint(
                    size: Size(box.maxWidth, 110),
                    painter: _PacePainter(
                      r,
                      v,
                      h,
                      Look.of(context).accent,
                      c.onSurfaceVariant,
                      c.outlineVariant,
                    ),
                  ),
                ),
              );
            },
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (final l in ['00:00', '06:00', '12:00', '18:00', '24:00'])
                Text(l, style: muted?.copyWith(fontSize: 11)),
            ],
          ),
        ],
      ),
    );
  }
}

class _PacePainter extends CustomPainter {
  _PacePainter(
    this.r,
    this.rise,
    this.hour,
    this.accent,
    this.muted,
    this.grid,
  );

  final PaceReport r;
  final double rise;
  final int? hour;
  final Accent accent;
  final Color muted, grid;

  @override
  void paint(Canvas canvas, Size size) {
    final box = Rect.fromLTRB(0, 8, size.width, size.height - 4);
    final top = [r.usual.last, r.today.last, 1].reduce((a, b) => a > b ? a : b);
    Offset at(int hoursDone, int steps) => Offset(
      box.width * hoursDone / 24,
      box.bottom - box.height * steps / top * rise,
    );
    Path line(List<int> v) {
      final p = Path()..moveTo(0, box.bottom);
      for (final (i, s) in v.indexed) {
        final o = at(i + 1, s);
        p.lineTo(o.dx, o.dy);
      }
      return p;
    }

    canvas.drawLine(box.bottomLeft, box.bottomRight, Paint()..color = grid);
    if (hour != null) {
      final x = at(hour! + 1, 0).dx;
      canvas.drawLine(
        Offset(x, 0),
        Offset(x, box.bottom),
        Paint()..color = muted,
      );
    }
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(
      line(r.usual),
      pen
        ..color = muted.withValues(alpha: .7)
        ..strokeWidth = 2,
    );
    final mine = line(r.today);
    final end = at(r.today.length, r.today.last);
    final shader = LinearGradient(colors: [accent.to, accent.from])
        .createShader(Rect.fromLTRB(0, 0, end.dx, size.height));
    canvas.drawPath(
      Path.from(mine)
        ..lineTo(end.dx, box.bottom)
        ..close(),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            accent.from.withValues(alpha: .3),
            accent.from.withValues(alpha: 0),
          ],
        ).createShader(Rect.fromLTRB(0, end.dy, size.width, box.bottom)),
    );
    canvas.drawPath(
      mine,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 4
        ..shader = shader,
    );
    canvas.drawCircle(end, 6, Paint()..color = accent.from);
    canvas.drawCircle(end, 2.5, Paint()..color = onAccent);
  }

  @override
  bool shouldRepaint(_PacePainter o) => true;
}
