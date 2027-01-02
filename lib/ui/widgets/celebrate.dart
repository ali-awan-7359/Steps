import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../logic/metrics.dart';
import '../../logic/win.dart';
import '../theme.dart';
import 'step_dial.dart';

/// Celebrates each [win] over [child]. A big one opens out of the step dial
/// until its colour fills the screen; a small one shows in a capsule.
class Celebrate extends StatefulWidget {
  const Celebrate({
    super.key,
    required this.win,
    required this.onShare,
    required this.child,
  });

  final ValueNotifier<Win?> win;
  final ValueChanged<Win> onShare;
  final Widget child;

  @override
  State<Celebrate> createState() => _CelebrateState();
}

class _CelebrateState extends State<Celebrate>
    with SingleTickerProviderStateMixin {
  static const _big = 7000, _small = 3600;

  late final _run = AnimationController(vsync: this)
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed) widget.win.value = null;
    });

  @override
  void initState() {
    super.initState();
    widget.win.addListener(_start);
    if (widget.win.value != null) _start();
  }

  void _start() {
    final win = widget.win.value;
    if (win == null) return _run.reset();
    _run.duration = Duration(milliseconds: win.big ? _big : _small);
    HapticFeedback.lightImpact();
    if (win.big) {
      for (final (ms, beat) in [
        (220, HapticFeedback.mediumImpact),
        (460, HapticFeedback.heavyImpact),
      ]) {
        Future.delayed(Duration(milliseconds: ms), beat);
      }
    }
    _run.forward(from: 0);
  }

  /// Goes straight to the closing part.
  void _close() {
    const end = 1 - 600 / _big;
    if (_run.value < end) _run.forward(from: end);
  }

  @override
  void dispose() {
    widget.win.removeListener(_start);
    _run.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      widget.child,
      AnimatedBuilder(
        animation: Listenable.merge([_run, widget.win]),
        builder: (context, _) {
          final win = widget.win.value;
          if (win == null) return const SizedBox.shrink();
          final ms = _run.value * _run.duration!.inMilliseconds;
          return win.big
              ? Positioned.fill(child: _full(context, win, ms))
              : _capsule(context, win, ms);
        },
      ),
    ],
  );

  static double _part(double ms, double from, double length, Curve curve) =>
      curve.transform(((ms - from) / length).clamp(0, 1));

  Widget _full(BuildContext context, Win win, double ms) {
    final color = Look.of(context).accent.color;
    final still = MediaQuery.disableAnimationsOf(context);
    final open = still ? 1.0 : _part(ms, 0, 800, Curves.easeInOutCubic);
    final close = _part(ms, _big - 600, 600, Curves.easeInOutCubic);
    // Each line rises into place a moment after the one above it.
    Widget line(int order, Widget child) {
      final v = still
          ? 1.0
          : _part(ms, 520 + order * 110, 620, Curves.easeOutCubic);
      return Opacity(
        opacity: v,
        child: Transform.translate(
          offset: Offset(0, 36 * (1 - v)),
          child: child,
        ),
      );
    }

    final count = still ? 1.0 : _part(ms, 560, 1500, Curves.easeOutCubic);
    return Semantics(
      liveRegion: true,
      scopesRoute: true,
      explicitChildNodes: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _close,
        child: Opacity(
          opacity: still ? 1 - close : 1,
          child: ClipPath(
            clipper: _Iris(open * (still ? 1 : 1 - close)),
            child: Material(
              color: color,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  CustomPaint(painter: _Rays(still ? null : ms)),
                  SafeArea(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
                      child: Column(
                        children: [
                          Expanded(
                            child: Center(
                              child: SingleChildScrollView(
                                child: Column(
                                  children: [
                                    if (win.number != null)
                                      line(
                                        0,
                                        FittedBox(
                                          fit: BoxFit.scaleDown,
                                          child: Text(
                                            fmtInt(
                                              (win.number! * count).round(),
                                            ),
                                            style: const TextStyle(
                                              color: onAccent,
                                              fontSize: 92,
                                              height: 1,
                                              fontVariations: wide,
                                              fontFeatures: [
                                                FontFeature.tabularFigures(),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    const SizedBox(height: 10),
                                    line(
                                      1,
                                      Text(
                                        win.title,
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          color: onAccent,
                                          fontSize: win.number == null
                                              ? 44
                                              : 30,
                                          height: 1.1,
                                          fontVariations: wide,
                                        ),
                                      ),
                                    ),
                                    if (win.detail != null) ...[
                                      const SizedBox(height: 14),
                                      line(
                                        2,
                                        Text(
                                          win.detail!,
                                          textAlign: TextAlign.center,
                                          style: const TextStyle(
                                            color: onAccent,
                                            fontSize: 18,
                                            height: 1.4,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                          ),
                          line(
                            4,
                            Row(
                              spacing: 10,
                              children: [
                                Expanded(
                                  child: FilledButton(
                                    style: FilledButton.styleFrom(
                                      backgroundColor: onAccent,
                                      foregroundColor: Colors.white,
                                      minimumSize: const Size(48, 56),
                                    ),
                                    onPressed: _close,
                                    child: const Text('Keep walking'),
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Share',
                                  style: IconButton.styleFrom(
                                    foregroundColor: onAccent,
                                    minimumSize: const Size(56, 56),
                                    side: const BorderSide(
                                      color: onAccent,
                                      width: 2,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(16),
                                    ),
                                  ),
                                  onPressed: () {
                                    _close();
                                    widget.onShare(win);
                                  },
                                  icon: const Icon(Icons.ios_share),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _capsule(BuildContext context, Win win, double ms) {
    final c = Theme.of(context).colorScheme;
    final still = MediaQuery.disableAnimationsOf(context);
    final open = _part(ms, 0, 520, Curves.easeOutBack);
    final close = _part(ms, _small - 320, 320, Curves.easeInCubic);
    final tick = still ? 1.0 : _part(ms, 260, 700, Curves.easeInOutCubic);
    return IgnorePointer(
      child: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: Transform.translate(
            offset: Offset(0, still ? 0 : -110 * (1 - open + close)),
            child: Opacity(
              opacity: still ? 1 - close : 1,
              child: Semantics(
                liveRegion: true,
                child: Material(
                  type: MaterialType.transparency,
                  child: Container(
                    margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                    padding: const EdgeInsets.fromLTRB(10, 10, 20, 10),
                    decoration: BoxDecoration(
                      color: c.onSurface,
                      borderRadius: BorderRadius.circular(30),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 12,
                      children: [
                        CustomPaint(
                          size: const Size.square(38),
                          painter: _Tick(tick, Look.of(context).accent.color),
                        ),
                        Flexible(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                win.title,
                                style: TextStyle(
                                  color: c.surface,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              if (win.detail != null)
                                Text(
                                  win.detail!,
                                  style: TextStyle(
                                    color: c.surface.withValues(alpha: .7),
                                    fontSize: 14,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Where the step dial is on the Today screen, more or less.
Offset _heart(Size size) =>
    Offset(size.width / 2, math.min(260, size.height * .4));

/// A round opening that grows from the dial to the farthest corner.
class _Iris extends CustomClipper<Path> {
  _Iris(this.open);

  final double open;

  @override
  Path getClip(Size size) {
    final at = Offset.lerp(_heart(size), size.center(Offset.zero), open)!;
    return Path()..addOval(
      Rect.fromCircle(center: at, radius: size.longestSide * .62 * open),
    );
  }

  @override
  bool shouldReclip(_Iris o) => o.open != open;
}

/// The marks of the dial spreading to the edges, ring after ring.
class _Rays extends CustomPainter {
  _Rays(this.ms);

  /// Null draws them at rest.
  final double? ms;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.translate(size.width / 2, size.height * .45);
    final far = size.longestSide * .62;
    final pen = Paint()..strokeCap = StrokeCap.round;
    // One wave after another runs outwards.
    final wave = ms == null ? null : ((ms! - 500) / 2100) % 1.0 * 1.3 - .15;
    var r = size.width * .47;
    for (var ring = 0; r < far; ring++) {
      final length = 20.0 + ring * 7, at = r / far;
      final lift = wave == null || ms! < 500 ? 0.0 : waveAt(at, wave, .1);
      pen
        ..strokeWidth = 4 + ring * .8
        ..color = onAccent.withValues(alpha: .09 + .3 * lift);
      for (var i = 0; i < 60; i++) {
        final a = 2 * math.pi * (i + (ring.isOdd ? .5 : 0)) / 60;
        final way = Offset(math.cos(a), math.sin(a));
        canvas.drawLine(way * r, way * (r + length * (1 + .25 * lift)), pen);
      }
      r += length + 20;
    }
  }

  @override
  bool shouldRepaint(_Rays o) => o.ms != ms;
}

/// A check mark drawing itself on a disc.
class _Tick extends CustomPainter {
  _Tick(this.v, this.color);

  final double v;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawCircle(
      size.center(Offset.zero),
      size.width / 2,
      Paint()..color = color,
    );
    final path = Path()
      ..moveTo(size.width * .29, size.height * .52)
      ..lineTo(size.width * .44, size.height * .66)
      ..lineTo(size.width * .71, size.height * .36);
    final line = path.computeMetrics().first;
    canvas.drawPath(
      line.extractPath(0, line.length * v),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = onAccent,
    );
  }

  @override
  bool shouldRepaint(_Tick o) => o.v != v || o.color != color;
}
