import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../logic/rewards.dart';
import '../theme.dart';

(IconData, Color) _style(BadgeKind b) => switch (b) {
  BadgeKind.day => (Icons.directions_walk, Hue.time),
  BadgeKind.streak => (Icons.local_fire_department, Hue.energy),
  BadgeKind.distance => (Icons.public, Hue.distance),
  BadgeKind.workout => (Icons.fitness_center, Hue.mood),
  BadgeKind.water => (Icons.water_drop, Hue.water),
  BadgeKind.quest => (Icons.auto_awesome, Hue.fast),
  BadgeKind.level => (Icons.military_tech, Hue.sleep),
};

/// A badge: bright when earned, otherwise grey with its progress around it.
class Medal extends StatelessWidget {
  const Medal(this.a, {super.key, this.size = 84});

  final Achievement a;
  final double size;

  @override
  Widget build(BuildContext context) {
    final (icon, color) = _style(a.kind);
    final c = Theme.of(context).colorScheme;
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: _MedalPainter(
          a.done ? color : c.surfaceContainerHighest,
          a.done ? null : a.fraction,
          color,
        ),
        child: Icon(
          icon,
          size: size * .42,
          color: a.done ? onAccent : c.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _MedalPainter extends CustomPainter {
  _MedalPainter(this.fill, this.progress, this.ink);

  final Color fill, ink;
  final double? progress;

  Path _hexagon(Offset c, double r) {
    final corners = [
      for (var i = 0; i < 6; i++)
        c + Offset.fromDirection(math.pi / 3 * i - math.pi / 2, r),
    ];
    final p = Path();
    for (var i = 0; i < 6; i++) {
      final a = corners[i], before = corners[(i + 5) % 6];
      final after = corners[(i + 1) % 6];
      final from = Offset.lerp(a, before, .22)!;
      final to = Offset.lerp(a, after, .22)!;
      i == 0 ? p.moveTo(from.dx, from.dy) : p.lineTo(from.dx, from.dy);
      p.quadraticBezierTo(a.dx, a.dy, to.dx, to.dy);
    }
    return p..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero), r = size.width / 2 - 3;
    final outline = _hexagon(c, r);
    if (progress == null) {
      canvas
        ..drawPath(outline, Paint()..color = fill)
        ..drawPath(
          _hexagon(c, r * .8),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..color = onAccent.withValues(alpha: .35),
        );
      return;
    }
    canvas.drawPath(_hexagon(c, r * .84), Paint()..color = fill);
    final metric = outline.computeMetrics().first;
    canvas.drawPath(
      metric.extractPath(0, metric.length * progress!),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round
        ..color = ink,
    );
  }

  @override
  bool shouldRepaint(_MedalPainter o) =>
      o.fill != fill || o.progress != progress;
}
