import 'package:material_ui/material_ui.dart';

import '../../logic/metrics.dart';
import '../theme.dart';

/// Shows "+12" floating up and a ring spreading out each time [steps] grows.
class StepBurst extends StatefulWidget {
  const StepBurst({super.key, required this.steps, required this.child});

  final int steps;
  final Widget child;

  @override
  State<StepBurst> createState() => _StepBurstState();
}

class _StepBurstState extends State<StepBurst>
    with SingleTickerProviderStateMixin {
  late final AnimationController _run = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500),
  );
  int _gain = 0;

  @override
  void didUpdateWidget(StepBurst old) {
    super.didUpdateWidget(old);
    final gain = widget.steps - old.steps;
    if (gain <= 0) return;
    // Quick updates add up while the last one is still on screen.
    _gain = _run.isAnimating ? _gain + gain : gain;
    if (!MediaQuery.disableAnimationsOf(context)) _run.forward(from: 0);
  }

  @override
  void dispose() {
    _run.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final accent = Look.of(context).accent.color;
    return AnimatedBuilder(
      animation: _run,
      child: widget.child,
      builder: (_, child) {
        final v = _run.value, on = _run.isAnimating;
        final out = Curves.easeOutCubic.transform(v);
        return Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.center,
          children: [
            if (on)
              Positioned.fill(
                child: IgnorePointer(
                  child: Transform.scale(
                    scale: 1 + .16 * out,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: accent.withValues(alpha: .5 * (1 - v)),
                          width: 6 * (1 - v),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            child!,
            if (on)
              Positioned(
                top: 6 - 26 * out,
                right: 6,
                child: IgnorePointer(
                  child: ExcludeSemantics(
                    child: Opacity(
                      opacity: ((1 - v) * 3).clamp(0, 1),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: accent,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Text(
                          '+${fmtInt(_gain)}',
                          style: const TextStyle(
                            color: onAccent,
                            fontSize: 17,
                            fontVariations: wide,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
