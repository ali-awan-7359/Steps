import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../logic/rewards.dart';
import '../theme.dart';

(IconData, Color, Color) _style(BadgeKind b) => switch (b) {
  BadgeKind.day => (
    Icons.directions_walk,
    const Color(0xFF38F0B0),
    const Color(0xFF0E9E86),
  ),
  BadgeKind.streak => (
    Icons.local_fire_department,
    const Color(0xFFFFB84D),
    const Color(0xFFFF4F4F),
  ),
  BadgeKind.distance => (
    Icons.public,
    const Color(0xFF5CC8FF),
    const Color(0xFF3B63F5),
  ),
  BadgeKind.workout => (
    Icons.fitness_center,
    const Color(0xFFFF8CC6),
    const Color(0xFFD93A8C),
  ),
  BadgeKind.water => (
    Icons.water_drop,
    const Color(0xFF6FE9FF),
    const Color(0xFF1896E0),
  ),
  BadgeKind.quest => (
    Icons.auto_awesome,
    const Color(0xFFFFE566),
    const Color(0xFFF09A1A),
  ),
  BadgeKind.level => (
    Icons.military_tech,
    const Color(0xFFC7A6FF),
    const Color(0xFF7A4DF0),
  ),
};

/// A badge: bright when earned, otherwise grey with its progress around it.
class Medal extends StatelessWidget {
  const Medal(this.a, {super.key, this.size = 84});

  final Achievement a;
  final double size;

  @override
  Widget build(BuildContext context) {
    final (icon, light, deep) = _style(a.kind);
    final c = Theme.of(context).colorScheme;
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: _MedalPainter(
          a.done ? light : c.surfaceContainerHighest,
          a.done ? deep : c.surfaceContainerHighest,
          a.done ? null : a.fraction,
          light,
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
  _MedalPainter(this.light, this.deep, this.progress, this.ink);

  final Color light, deep, ink;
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
    final gradient = LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [light, deep],
    ).createShader(Offset.zero & size);
    final outline = _hexagon(c, r);
    if (progress == null) {
      canvas
        ..drawPath(outline, Paint()..shader = gradient)
        ..drawPath(
          _hexagon(c, r * .8),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..color = Colors.white.withValues(alpha: .55),
        );
      return;
    }
    canvas.drawPath(_hexagon(c, r * .84), Paint()..color = light);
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
      o.light != light || o.progress != progress;
}
