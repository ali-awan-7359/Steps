import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme.dart';

class ProgressRing extends StatelessWidget {
  const ProgressRing({
    super.key,
    required this.fraction,
    this.child,
    this.size = 260,
    this.stroke = 24,
    this.color,
    this.track,
  });

  final double fraction;
  final double size;
  final double stroke;

  /// One flat colour in place of the accent.
  final Color? color;

  /// The unfilled part.
  final Color? track;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final accent = Look.of(context).accent;
    return SizedBox.square(
      dimension: size,
      child: TweenAnimationBuilder(
        tween: Tween<double>(begin: 0, end: math.max(0, fraction)),
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 900),
        curve: Curves.easeOutCubic,
        builder: (_, v, child) => CustomPaint(
          painter: _RingPainter(
            v,
            stroke,
            color ?? accent.color,
            track ?? Theme.of(context).colorScheme.surfaceContainerHighest,
          ),
          child: child,
        ),
        child: child == null
            ? null
            : Padding(
                padding: EdgeInsets.all(stroke + size * .06),
                child: Center(child: FittedBox(child: child)),
              ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.v, this.stroke, this.color, this.track);

  final double v, stroke;
  final Color color, track;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(stroke / 2);
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, 0, 2 * math.pi, false, pen..color = track);
    if (v <= 0) return;
    final turn = math.min(v, 1.0);
    canvas.drawArc(
      rect,
      -math.pi / 2,
      2 * math.pi * turn,
      false,
      pen..color = color,
    );
    // Past the goal, a second lap in a lighter tone.
    if (v > 1.005) {
      canvas.drawArc(
        rect,
        -math.pi / 2,
        2 * math.pi * math.min(v - 1, 1),
        false,
        pen..color = Color.lerp(color, Colors.white, .45)!,
      );
    }
  }

  @override
  bool shouldRepaint(_RingPainter o) =>
      o.v != v || o.color != color || o.track != track;
}
