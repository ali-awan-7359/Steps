import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../logic/metrics.dart';
import '../theme.dart';

/// A single-series bar chart. Touch or drag to read a value.
class BarChart extends StatefulWidget {
  const BarChart({
    super.key,
    required this.values,
    required this.axisLabel,
    required this.describe,
    required this.summary,
    this.goal,
    this.highlight,
    this.height = 180,
    this.grow = false,
  });

  /// Lets the bars grow in, as when the user picks another period.
  final bool grow;

  final List<int> values;

  /// Label under bar i, or null to leave it blank.
  final String? Function(int i) axisLabel;

  /// Text shown while bar i is touched.
  final String Function(int i) describe;

  /// Read out by screen readers in place of the picture.
  final String summary;
  final int? goal;

  /// Bar drawn at full strength, such as today; others are slightly softer.
  final int? highlight;
  final double height;

  @override
  State<BarChart> createState() => _BarChartState();
}

class _BarChartState extends State<BarChart> {
  int? _selected;

  @override
  void didUpdateWidget(BarChart old) {
    super.didUpdateWidget(old);
    if (old.values.length != widget.values.length) _selected = null;
  }

  void _touch(double x, double width) {
    final plot = width - _BarPainter.axisWidth;
    final i = (x / plot * widget.values.length).floor();
    final next = i < 0 || i >= widget.values.length ? null : i;
    if (next == _selected) return;
    if (next != null) HapticFeedback.selectionClick();
    setState(() => _selected = next);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Semantics(
      label: widget.summary,
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: 22,
            child: Text(
              _selected == null
                  ? 'Touch a bar for details'
                  : widget.describe(_selected!),
              style: t.textTheme.bodySmall?.copyWith(
                color: _selected == null
                    ? t.colorScheme.onSurfaceVariant
                    : t.colorScheme.onSurface,
              ),
            ),
          ),
          LayoutBuilder(
            builder: (_, c) => GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (d) => _touch(d.localPosition.dx, c.maxWidth),
              onHorizontalDragUpdate: (d) =>
                  _touch(d.localPosition.dx, c.maxWidth),
              child: Rise(
                play: widget.grow,
                builder: (rise) => CustomPaint(
                  size: Size(c.maxWidth, widget.height),
                  painter: _BarPainter(
                    widget,
                    _selected,
                    rise,
                    Look.of(context).accent,
                    t.colorScheme,
                    t.textTheme.labelSmall!,
                    MediaQuery.textScalerOf(context),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Animates from 0 to 1 once, unless the phone asks for less motion.
class Rise extends StatelessWidget {
  const Rise({super.key, this.play = true, required this.builder});

  final bool play;

  final Widget Function(double) builder;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder(
    tween: Tween<double>(begin: play ? 0 : 1, end: 1),
    duration: MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 700),
    curve: Curves.easeOutCubic,
    builder: (_, v, _) => builder(v),
  );
}

/// Rounds up to a tidy axis maximum that divides into two even steps.
int niceMax(int v) {
  if (v <= 10) return 10;
  final mag = math.pow(10, (math.log(v) / math.ln10).floor()).toInt();
  for (final m in [1, 1.5, 2, 3, 4, 5, 6, 8, 10]) {
    if (m * mag >= v) return (m * mag).round();
  }
  return 10 * mag;
}

class _BarPainter extends CustomPainter {
  _BarPainter(
    this.w,
    this.selected,
    this.rise,
    this.accent,
    this.c,
    this.style,
    this.scaler,
  );

  final BarChart w;
  final int? selected;
  final double rise;
  final Accent accent;
  final ColorScheme c;
  final TextStyle style;
  final TextScaler scaler;

  static const axisWidth = 38.0;
  static const _labelHeight = 20.0;

  void _text(Canvas canvas, String s, Offset at, {bool center = false}) {
    final p = TextPainter(
      text: TextSpan(
        text: s,
        style: style.copyWith(color: c.onSurfaceVariant),
      ),
      textDirection: TextDirection.ltr,
      textScaler: scaler.clamp(maxScaleFactor: 1.3),
    )..layout();
    p.paint(
      canvas,
      center ? Offset(math.max(0, at.dx - p.width / 2), at.dy) : at,
    );
    p.dispose();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final n = w.values.length;
    if (n == 0) return;
    const top = 8.0;
    final plotW = size.width - axisWidth, bottom = size.height - _labelHeight;
    final top0 = math.max(w.values.reduce(math.max), w.goal ?? 0);
    final max = niceMax(top0);
    double y(num v) => bottom - (bottom - top) * v / max;

    final grid = Paint()
      ..color = c.outlineVariant.withValues(alpha: 0.5)
      ..strokeWidth = 1;
    for (final v in [0, max / 2, max]) {
      canvas.drawLine(Offset(0, y(v)), Offset(plotW, y(v)), grid);
      _text(canvas, fmtCompact(v), Offset(plotW + 6, y(v) - 7));
    }

    final slot = plotW / n;
    final barW = math.max(1.0, math.min(slot * .72, 24.0));
    for (var i = 0; i < n; i++) {
      final cx = slot * (i + 0.5), v = w.values[i];
      if (v > 0) {
        final strong = selected == null
            ? w.highlight == null || w.highlight == i
            : selected == i;
        final h = math.max(2.0, (bottom - y(v)) * rise);
        final r = Radius.circular(math.min(8, barW / 2));
        final bar = Rect.fromLTWH(cx - barW / 2, bottom - h, barW, h);
        final a = strong ? 1.0 : .45;
        canvas.drawRRect(
          RRect.fromRectAndCorners(bar, topLeft: r, topRight: r),
          Paint()..color = accent.color.withValues(alpha: a),
        );
      }
      final label = w.axisLabel(i);
      if (label != null) {
        _text(canvas, label, Offset(cx, bottom + 5), center: true);
      }
    }

    if (w.goal case final goal? when goal > 0) {
      final p = Paint()
        ..color = c.onSurfaceVariant
        ..strokeWidth = 1.5;
      for (var x = 0.0; x < plotW; x += 8) {
        canvas.drawLine(
          Offset(x, y(goal)),
          Offset(math.min(x + 4, plotW), y(goal)),
          p,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_BarPainter old) => true;
}
