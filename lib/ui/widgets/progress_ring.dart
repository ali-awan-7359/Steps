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
    this.glow = false,
  });

  final double fraction;
  final double size;
  final double stroke;

  /// One flat colour in place of the accent gradient.
  final Color? color;
  final bool glow;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final accent = Look.of(context).accent;
    final dark = Theme.of(context).brightness == Brightness.dark;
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
            color ?? accent.from,
            color ?? accent.to,
            Theme.of(context).colorScheme.surfaceContainerHighest,
            glow && dark,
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
  _RingPainter(this.v, this.stroke, this.from, this.to, this.track, this.glow);

  final double v, stroke;
  final Color from, to, track;
  final bool glow;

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
    // The gradient starts a little before the top so the round cap matches.
    const lead = .06;
    final shader = SweepGradient(
      colors: [from, from, to, from],
      stops: [0, lead, lead + (1 - lead) * math.max(turn, .5) * .98, 1],
      transform: const GradientRotation(-math.pi / 2 - lead * 2 * math.pi),
    ).createShader(rect);
    if (glow) {
      canvas.drawArc(
        rect,
        -math.pi / 2,
        2 * math.pi * turn,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke * .9
          ..strokeCap = StrokeCap.round
          ..shader = shader
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, stroke * .7),
      );
    }
    canvas.drawArc(
      rect,
      -math.pi / 2,
      2 * math.pi * turn,
      false,
      pen
        ..color = Colors.white
        ..shader = shader,
    );
  }

  @override
  bool shouldRepaint(_RingPainter o) =>
      o.v != v || o.from != from || o.to != to || o.track != track;
}
