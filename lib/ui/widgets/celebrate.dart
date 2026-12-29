import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// Shows a banner and confetti over [child] whenever [message] is set.
class Celebrate extends StatefulWidget {
  const Celebrate({super.key, required this.message, required this.child});

  final ValueNotifier<String?> message;
  final Widget child;

  @override
  State<Celebrate> createState() => _CelebrateState();
}

class _CelebrateState extends State<Celebrate>
    with SingleTickerProviderStateMixin {
  late final _run =
      AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 3200),
      )..addStatusListener((s) {
        if (s == AnimationStatus.completed) widget.message.value = null;
      });

  @override
  void initState() {
    super.initState();
    widget.message.addListener(_start);
    if (widget.message.value != null) _start();
  }

  void _start() {
    if (widget.message.value == null) return;
    HapticFeedback.heavyImpact();
    Future.delayed(
      const Duration(milliseconds: 140),
      HapticFeedback.lightImpact,
    );
    Future.delayed(
      const Duration(milliseconds: 260),
      HapticFeedback.mediumImpact,
    );
    _run.forward(from: 0);
  }

  @override
  void dispose() {
    widget.message.removeListener(_start);
    _run.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    final still = MediaQuery.disableAnimationsOf(context);
    return Stack(
      children: [
        widget.child,
        AnimatedBuilder(
          animation: _run,
          builder: (context, _) {
            final text = widget.message.value;
            if (text == null) return const SizedBox.shrink();
            final v = _run.value;
            final slide = Curves.easeOutBack.transform((v * 6).clamp(0, 1));
            final fade = ((1 - v) * 6).clamp(0.0, 1.0);
            return IgnorePointer(
              child: Stack(
                children: [
                  if (!still)
                    Positioned.fill(
                      child: CustomPaint(painter: _Confetti(v, look.accent)),
                    ),
                  SafeArea(
                    child: Align(
                      alignment: Alignment.topCenter,
                      child: Opacity(
                        opacity: fade,
                        child: Transform.translate(
                          offset: Offset(0, still ? 0 : -90 * (1 - slide)),
                          child: Container(
                            margin: const EdgeInsets.all(16),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 22,
                              vertical: 16,
                            ),
                            decoration: BoxDecoration(
                              color: look.accent.color,
                              borderRadius: BorderRadius.circular(22),
                            ),
                            child: Text(
                              text,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: onAccent,
                                fontFamily: 'Archivo',
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                                decoration: TextDecoration.none,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ],
    );
  }
}

class _Confetti extends CustomPainter {
  _Confetti(this.t, this.accent);

  final double t;
  final Accent accent;

  @override
  void paint(Canvas canvas, Size size) {
    final rnd = math.Random(7);
    final colors = [accent.color, Hue.water, Hue.fast, Hue.mood, Colors.white];
    for (var i = 0; i < 90; i++) {
      final x = rnd.nextDouble(), delay = rnd.nextDouble() * .3;
      final speed = .8 + rnd.nextDouble() * .7, spin = rnd.nextDouble() * 12;
      final color = colors[i % colors.length];
      final p = ((t - delay) / (1 - delay)).clamp(0.0, 1.0) * speed;
      if (p <= 0 || p >= 1) continue;
      canvas
        ..save()
        ..translate(
          size.width * (x + .05 * math.sin(p * 9 + i)),
          size.height * p * 1.1 - 20,
        )
        ..rotate(spin * p);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(-4, -6, 8, 12),
          const Radius.circular(2),
        ),
        Paint()..color = color.withValues(alpha: 1 - p * p),
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_Confetti o) => o.t != t;
}
