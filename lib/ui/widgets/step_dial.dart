import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../logic/metrics.dart';
import '../theme.dart';

/// How far a mark at [at] is lifted by a wave whose top is at [wave].
double waveAt(double at, double wave, [double width = .05]) {
  final d = (at - wave) / width;
  return math.exp(-d * d);
}

/// The step count as a dial of a hundred marks, one for each percent of the
/// goal. New steps send a wave through the marks already reached.
class StepDial extends StatefulWidget {
  const StepDial({
    super.key,
    required this.steps,
    required this.goal,
    this.usual,
    this.size = 300,
    this.color,
    this.track,
    required this.child,
  });

  final int steps, goal;

  /// Steps on a usual day by this time, shown as a dot outside the dial.
  final int? usual;
  final double size;
  final Color? color, track;
  final Widget child;

  @override
  State<StepDial> createState() => _StepDialState();
}

class _StepDialState extends State<StepDial> with TickerProviderStateMixin {
  late final _wave = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500),
  );
  late final _fill = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1300),
  );
  late Animation<double> _reach = _to(0);
  int _gain = 0;

  /// It sweeps up once, when the app starts, not at every visit to the page.
  static bool _swept = false;

  double get _fraction => math.max(0, widget.steps / widget.goal);

  Animation<double> _to(double from) => Tween(
    begin: from,
    end: _fraction,
  ).chain(CurveTween(curve: Curves.easeInOutCubic)).animate(_fill);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_fill.value > 0) return;
    if (_swept || MediaQuery.disableAnimationsOf(context)) {
      _fill.value = 1;
    } else {
      _swept = true;
      _fill.forward();
    }
  }

  @override
  void didUpdateWidget(StepDial old) {
    super.didUpdateWidget(old);
    if (old.steps == widget.steps && old.goal == widget.goal) return;
    _reach = _to(_reach.value);
    final gain = widget.steps - old.steps;
    if (MediaQuery.disableAnimationsOf(context)) {
      _fill.value = 1;
      return;
    }
    _fill.forward(from: 0);
    if (gain <= 0) return;
    // Quick updates add up while the last one is still on screen.
    _gain = _wave.isAnimating ? _gain + gain : gain;
    _wave.forward(from: 0);
  }

  @override
  void dispose() {
    _wave.dispose();
    _fill.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final accent = widget.color ?? Look.of(context).accent.color;
    return SizedBox.square(
      dimension: widget.size,
      child: AnimatedBuilder(
        animation: Listenable.merge([_wave, _fill]),
        child: Padding(
          padding: EdgeInsets.all(widget.size * .19),
          child: Center(child: FittedBox(child: widget.child)),
        ),
        builder: (_, child) => CustomPaint(
          painter: _DialPainter(
            reach: _reach.value,
            wave: _wave.isAnimating ? _wave.value : null,
            moving: _fill.isAnimating ? math.sin(math.pi * _fill.value) : 0,
            usual: widget.usual == null ? null : widget.usual! / widget.goal,
            color: accent,
            track: widget.track ?? c.surfaceContainerHighest,
            mark: c.onSurface,
          ),
          child: Stack(
            fit: StackFit.expand,
            clipBehavior: Clip.none,
            children: [
              child!,
              if (_wave.isAnimating)
                Align(
                  alignment: Alignment(0, -.40 - .08 * _wave.value),
                  child: IgnorePointer(
                    child: ExcludeSemantics(
                      child: Opacity(
                        opacity: math.min(
                          1,
                          4 * math.min(_wave.value, 1 - _wave.value),
                        ),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: accent,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Text(
                            '+${fmtInt(_gain)}',
                            style: const TextStyle(
                              color: onAccent,
                              fontSize: 16,
                              fontVariations: wide,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DialPainter extends CustomPainter {
  _DialPainter({
    required this.reach,
    required this.wave,
    required this.moving,
    required this.usual,
    required this.color,
    required this.track,
    required this.mark,
  });

  final double reach, moving;
  final double? wave, usual;
  final Color color, track, mark;

  static const _marks = 100;

  @override
  void paint(Canvas canvas, Size size) {
    final unit = size.width / 300;
    canvas
      ..save()
      ..translate(size.width / 2, size.height / 2);
    final pen = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 4.4 * unit;
    final lap = Color.lerp(color, Colors.white, .5)!;
    final inner = 106 * unit, length = 26 * unit;
    final first = math.min(reach, 1.0);
    for (var i = 0; i < _marks; i++) {
      final at = i / _marks;
      // A mark fills gradually, so single steps can be seen too.
      final on = ((reach - at) * _marks).clamp(0.0, 1.0);
      final again = ((reach - 1 - at) * _marks).clamp(0.0, 1.0);
      var lift = moving * waveAt(at, reach > 1 ? reach - 1 : reach, .035);
      if (wave case final w?) {
        lift += waveAt(at, w * (first + .2) - .1, .06) * (on > 0 ? 1 : 0);
      }
      final angle = 2 * math.pi * at - math.pi / 2;
      final way = Offset(math.cos(angle), math.sin(angle));
      canvas.drawLine(
        way * (inner + (1 - on) * 7 * unit),
        way *
            (inner +
                length +
                9 * unit * math.min(lift, 1.2) -
                (1 - on) * 7 * unit),
        pen..color = Color.lerp(Color.lerp(track, color, on), lap, again)!,
      );
    }
    if (usual case final u? when u > 0 && u < 1) {
      final angle = 2 * math.pi * u - math.pi / 2;
      canvas.drawCircle(
        Offset(math.cos(angle), math.sin(angle)) * (inner + length + 11 * unit),
        3.6 * unit,
        Paint()..color = mark,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_DialPainter o) =>
      o.reach != reach ||
      o.wave != wave ||
      o.moving != moving ||
      o.usual != usual ||
      o.color != color ||
      o.track != track;
}
