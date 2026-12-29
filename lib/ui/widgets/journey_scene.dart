import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/physics.dart';
import 'package:material_ui/material_ui.dart';

import '../../logic/journeys.dart';
import '../theme.dart';

/// A journey as a small 3D model: its landscape, or the Moon. The route draws
/// itself once, then the model rests until it is dragged.
class JourneyScene extends StatefulWidget {
  const JourneyScene({
    super.key,
    required this.journey,
    this.doneKm,
    this.selected,
    this.height = 300,
    this.live = true,
  });

  final Journey journey;

  /// How far the user is; null when they are not on this journey.
  final double? doneKm;

  /// A stop to point out.
  final Stop? selected;
  final double height;

  /// False for a still picture, as in lists.
  final bool live;

  @override
  State<JourneyScene> createState() => _JourneySceneState();
}

class _JourneySceneState extends State<JourneyScene>
    with TickerProviderStateMixin {
  late final AnimationController _draw = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3200),
  );
  late final AnimationController _turn = AnimationController.unbounded(
    vsync: this,
  );
  late final _Model _model = widget.journey.onMoon
      ? _Moon(widget.journey)
      : _Land(widget.journey);
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _turn.value = _rest;
    if (widget.live && !MediaQuery.disableAnimationsOf(context)) {
      _play();
    } else {
      _draw.value = 1;
    }
  }

  /// Where the model comes to rest: for the Moon, facing the user's position.
  double get _rest => widget.journey.onMoon
      ? -((widget.doneKm ?? 713) / widget.journey.km) * 2 * math.pi
      : -.32;

  void _play() {
    _draw.forward(from: 0);
    _turn.value = _rest - (widget.journey.onMoon ? 2 * math.pi : 1.9);
    _turn.animateTo(
      _rest,
      duration: const Duration(milliseconds: 3600),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  void didUpdateWidget(JourneyScene old) {
    super.didUpdateWidget(old);
    final s = widget.selected;
    if (s == null || s == old.selected || !widget.journey.onMoon) return;
    final to = -s.lng * math.pi / 180;
    // The short way round.
    final now = _turn.value;
    final by = (to - now + math.pi) % (2 * math.pi) - math.pi;
    if (MediaQuery.disableAnimationsOf(context)) {
      _turn.value = now + by;
    } else {
      _turn.animateTo(
        now + by,
        duration: const Duration(milliseconds: 700),
        curve: Curves.easeInOutCubic,
      );
    }
  }

  @override
  void dispose() {
    _draw.dispose();
    _turn.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final scene = RepaintBoundary(
      child: CustomPaint(
        size: Size(double.infinity, widget.height),
        painter: _ScenePainter(
          model: _model,
          draw: _draw,
          turn: _turn,
          doneKm: widget.doneKm,
          selected: widget.selected,
          labels: widget.live,
          accent: Look.of(context).accent.color,
          line: c.onSurface,
          card: c.surface,
        ),
      ),
    );
    if (!widget.live) return ExcludeSemantics(child: scene);
    return Semantics(
      image: true,
      label: '3D model of ${widget.journey.name}',
      child: GestureDetector(
        onTap: _play,
        onHorizontalDragStart: (_) => _turn.stop(),
        onHorizontalDragUpdate: (d) => _turn.value += d.delta.dx * .01,
        onHorizontalDragEnd: (d) => _turn.animateWith(
          FrictionSimulation(
            .05,
            _turn.value,
            (d.primaryVelocity ?? 0) * .01,
            tolerance: const Tolerance(velocity: .02, distance: .001),
          ),
        ),
        child: scene,
      ),
    );
  }
}

/// A point on screen and how far away it is.
typedef _Seen = ({Offset at, double depth, bool front});

abstract class _Model {
  Journey get journey;

  /// The model's faces for this view, ready to draw back to front.
  ui.Vertices faces(double turn, Size size);

  /// Where the route is after [km].
  _Seen point(double km, double turn, Size size, {double lift = 0});
}

/// A slab of low-poly land around the route. Land beside the route is made up;
/// along the route it follows the heights of the stops, exaggerated.
class _Land extends _Model {
  _Land(this.journey) {
    final stops = journey.stops;
    final squeeze = math.cos(
      stops.map((s) => s.lat).reduce((a, b) => a + b) /
          stops.length *
          math.pi /
          180,
    );
    // Turned so the route runs from left to right.
    final dx = (stops.last.lng - stops.first.lng) * squeeze;
    final dy = stops.last.lat - stops.first.lat;
    final a = -math.atan2(dy, dx);
    final raw = [
      for (final s in stops)
        Offset(
          s.lng * squeeze * math.cos(a) - s.lat * math.sin(a),
          s.lng * squeeze * math.sin(a) + s.lat * math.cos(a),
        ),
    ];
    final box = Rect.fromLTRB(
      raw.map((p) => p.dx).reduce(math.min),
      raw.map((p) => p.dy).reduce(math.min),
      raw.map((p) => p.dx).reduce(math.max),
      raw.map((p) => p.dy).reduce(math.max),
    );
    final k = 2 / box.longestSide;
    final top = journey.highest.height;
    _zPerM = .46 / math.max(top, 200);
    final places = [for (final p in raw) (p - box.center) * k];
    for (var i = 0; i <= _samples; i++) {
      final km = journey.km * i / _samples;
      var n = 0;
      while (n < stops.length - 2 && stops[n + 1].km < km) {
        n++;
      }
      final t = ((km - stops[n].km) / (stops[n + 1].km - stops[n].km)).clamp(
        0.0,
        1.0,
      );
      final s = t * t * (3 - 2 * t);
      _route.add((
        _curve(
          places[math.max(0, n - 1)],
          places[n],
          places[n + 1],
          places[math.min(stops.length - 1, n + 2)],
          t,
        ),
        stops[n].height + (stops[n + 1].height - stops[n].height) * s,
      ));
    }
    _build(Size(1.32, math.max(.62, box.height * k / 2 + .34)));
  }

  static const _samples = 90, _cols = 40;

  @override
  final Journey journey;
  final _route = <(Offset, double)>[];
  late final double _zPerM;

  /// Corners of every face as x, y, z, with its colour.
  final _faces = <(List<double>, Color)>[];

  static Offset _curve(Offset a, Offset b, Offset c, Offset d, double t) =>
      (b * 2 +
          (c - a) * t +
          (a * 2 - b * 5 + c * 4 - d) * (t * t) +
          (b * 3 - a - c * 3 + d) * (t * t * t)) *
      .5;

  double _metres(double x, double y) {
    var sum = 0.0, weight = 0.0, near = 9.0;
    for (final (p, h) in _route) {
      final d2 = (p.dx - x) * (p.dx - x) + (p.dy - y) * (p.dy - y);
      final w = 1 / (d2 * d2 + 1e-6);
      sum += h * w;
      weight += w;
      near = math.min(near, d2);
    }
    final away = (math.sqrt(near) / .32).clamp(0.0, 1.0);
    final hills =
        math.sin(x * 9 + 1.3) * math.cos(y * 11 + .4) +
        .6 * math.sin(x * 17 - y * 13);
    return math.max(
      0,
      sum / weight * (1 - .35 * away) +
          hills * away * .22 * math.max(journey.highest.height, 200),
    );
  }

  static Color _ground(double m) {
    const steps = [
      (0.0, Color(0xFF5E9E63)),
      (250.0, Color(0xFF86AE5C)),
      (800.0, Color(0xFFD3B163)),
      (1700.0, Color(0xFFB98254)),
      (2700.0, Color(0xFF9A8576)),
      (3500.0, Color(0xFFF3EDE2)),
    ];
    for (var i = 1; i < steps.length; i++) {
      final (a, from) = steps[i - 1];
      final (b, to) = steps[i];
      if (m < b) return Color.lerp(from, to, (m - a) / (b - a))!;
    }
    return steps.last.$2;
  }

  void _build(Size half) {
    final rows = (_cols * half.height / half.width).round();
    final grid = [
      for (var j = 0; j <= rows; j++)
        [
          for (var i = 0; i <= _cols; i++)
            () {
              final x = (i / _cols * 2 - 1) * half.width;
              final y = (j / rows * 2 - 1) * half.height;
              return (x, y, _metres(x, y));
            }(),
        ],
    ];
    void face(List<(double, double, double)> p) {
      final v = [
        for (final (x, y, m) in p) ...[x, y, m * _zPerM],
      ];
      final ax = v[3] - v[0], ay = v[4] - v[1], az = v[5] - v[2];
      final bx = v[6] - v[0], by = v[7] - v[1], bz = v[8] - v[2];
      final nx = ay * bz - az * by, ny = az * bx - ax * bz;
      final nz = ax * by - ay * bx;
      final n = math.sqrt(nx * nx + ny * ny + nz * nz);
      final light = ((-nx * .55 + ny * .35 + nz * .76) / n).clamp(0.0, 1.0);
      final m = (p[0].$3 + p[1].$3 + p[2].$3) / 3;
      _faces.add((
        v,
        Color.lerp(const Color(0xFF1B1917), _ground(m), .5 + .5 * light)!,
      ));
    }

    for (var j = 0; j < rows; j++) {
      for (var i = 0; i < _cols; i++) {
        final a = grid[j][i], b = grid[j][i + 1];
        final c = grid[j + 1][i + 1], d = grid[j + 1][i];
        face([a, b, c]);
        face([a, c, d]);
      }
    }
    // The cut sides of the slab.
    void wall((double, double, double) a, (double, double, double) b, Color c) {
      const base = -.16;
      final (ax, ay, am) = a;
      final (bx, by, bm) = b;
      final az = am * _zPerM, bz = bm * _zPerM;
      _faces
        ..add(([ax, ay, az, bx, by, bz, bx, by, base], c))
        ..add(([ax, ay, az, bx, by, base, ax, ay, base], c));
    }

    const earth = Color(0xFF7A5238), shade = Color(0xFF5E3F2C);
    for (var i = 0; i < _cols; i++) {
      wall(grid[0][i], grid[0][i + 1], earth);
      wall(grid[rows][i], grid[rows][i + 1], earth);
    }
    for (var j = 0; j < rows; j++) {
      wall(grid[j][0], grid[j + 1][0], shade);
      wall(grid[j][_cols], grid[j + 1][_cols], shade);
    }
  }

  static const _pitch = .62;
  static final _up = math.cos(_pitch), _in = math.sin(_pitch);

  _Seen _see(double x, double y, double z, double turn, Size size) {
    final cx = math.cos(turn), sx = math.sin(turn);
    final rx = x * cx - y * sx, ry = x * sx + y * cx;
    final depth = ry * _up - z * _in;
    final k = math.min(size.width / 2.95, size.height / 1.9) / (1 + depth * .2);
    return (
      at: Offset(
        size.width / 2 + rx * k,
        size.height * .52 - (ry * _in + z * _up) * k,
      ),
      depth: depth,
      front: true,
    );
  }

  @override
  ui.Vertices faces(double turn, Size size) {
    final seen = [
      for (final (v, color) in _faces)
        () {
          final a = _see(v[0], v[1], v[2], turn, size);
          final b = _see(v[3], v[4], v[5], turn, size);
          final c = _see(v[6], v[7], v[8], turn, size);
          return (a.depth + b.depth + c.depth, a.at, b.at, c.at, color);
        }(),
    ]..sort((a, b) => b.$1.compareTo(a.$1));
    return ui.Vertices(
      ui.VertexMode.triangles,
      [
        for (final (_, a, b, c, _) in seen) ...[a, b, c],
      ],
      colors: [
        for (final (_, _, _, _, color) in seen) ...[color, color, color],
      ],
    );
  }

  @override
  _Seen point(double km, double turn, Size size, {double lift = 0}) {
    final at = (km / journey.km).clamp(0.0, 1.0) * _samples;
    final i = math.min(at.floor(), _samples - 1);
    final p = Offset.lerp(_route[i].$1, _route[i + 1].$1, at - i)!;
    return _see(
      p.dx,
      p.dy,
      _metres(p.dx, p.dy) * _zPerM + .012 + lift,
      turn,
      size,
    );
  }
}

/// The Moon with its seas in their real places. Craters are scattered freely.
class _Moon extends _Model {
  _Moon(this.journey) {
    final rnd = math.Random(4);
    final craters = [
      for (var i = 0; i < 150; i++)
        (
          _unit(
            math.asin(rnd.nextDouble() * 2 - 1) * 180 / math.pi,
            rnd.nextDouble() * 360,
          ),
          math.cos((1.5 + 5 * rnd.nextDouble() * rnd.nextDouble()) * _deg),
        ),
    ];
    final seas = [
      for (final (lng, lat, r) in const [
        (31.0, 8.0, 14.0), // Tranquillity
        (18.0, 28.0, 11.0), // Serenity
        (59.0, 17.0, 9.0), // Crises
        (-16.0, 33.0, 18.0), // Rains
        (-57.0, 18.0, 24.0), // Ocean of Storms
        (-16.0, -21.0, 11.0), // Clouds
        (-39.0, -24.0, 7.0), // Moisture
        (51.0, -8.0, 12.0), // Fertility
        (-93.0, -19.0, 5.0), // Eastern Sea
        (148.0, 27.0, 5.0), // Moscow Sea
      ])
        (_unit(lat, lng), r),
    ];
    for (var j = 0; j <= _rows; j++) {
      for (var i = 0; i <= _cols; i++) {
        final p = _unit(90 - 180 * j / _rows, 360 * i / _cols);
        var tone = .80;
        for (final (s, r) in seas) {
          final d = math.acos(_dot(p, s).clamp(-1.0, 1.0)) / _deg;
          if (d < r * 1.15) {
            tone = math.min(tone, .46 + .34 * ((d / r - .8) / .35).clamp(0, 1));
          }
        }
        for (final (k, edge) in craters) {
          final d = _dot(p, k);
          if (d > edge) tone += d > 1 - (1 - edge) * .5 ? -.12 : .08;
        }
        _dots.add(p);
        _tones.add(tone.clamp(.3, .95).toDouble());
      }
    }
  }

  static const _rows = 60, _cols = 120, _deg = math.pi / 180;

  @override
  final Journey journey;
  final _dots = <(double, double, double)>[];
  final _tones = <double>[];

  static double _dot((double, double, double) a, (double, double, double) b) =>
      a.$1 * b.$1 + a.$2 * b.$2 + a.$3 * b.$3;

  static (double, double, double) _unit(double lat, double lng) => (
    math.cos(lat * _deg) * math.sin(lng * _deg),
    math.sin(lat * _deg),
    math.cos(lat * _deg) * math.cos(lng * _deg),
  );

  static const _tilt = .28;

  static (double, double, double) _rotate(
    (double, double, double) p,
    double turn,
  ) {
    final (x, y, z) = p;
    final cx = math.cos(turn), sx = math.sin(turn);
    final rx = x * cx + z * sx, rz = z * cx - x * sx;
    final ct = math.cos(_tilt), st = math.sin(_tilt);
    return (rx, y * ct - rz * st, y * st + rz * ct);
  }

  double _radius(Size s) => math.min(s.width, s.height) * .40;

  @override
  ui.Vertices faces(double turn, Size size) {
    final r = _radius(size), c = size.center(Offset.zero);
    final at = <Offset>[], colors = <Color>[], front = <bool>[];
    for (var i = 0; i < _dots.length; i++) {
      final (x, y, z) = _rotate(_dots[i], turn);
      at.add(c + Offset(x, -y) * r);
      final light = (x * -.45 + y * .4 + z * .8).clamp(0.0, 1.0);
      colors.add(
        Color.lerp(
          const Color(0xFF26231F),
          const Color(0xFFF6F0E4),
          _tones[i] * (.18 + .82 * light),
        )!,
      );
      front.add(z > -.12);
    }
    final faces = <int>[];
    for (var j = 0; j < _rows; j++) {
      for (var i = 0; i < _cols; i++) {
        final a = j * (_cols + 1) + i, b = a + 1;
        final d = a + _cols + 1, e = d + 1;
        if (front[a] && front[b] && front[d] && front[e]) {
          // Faces just past the edge fold back; skip those turned away.
          final u = at[b] - at[d], v = at[a] - at[e];
          if (u.dx * v.dy - u.dy * v.dx > 0) continue;
          faces.addAll([a, b, d, b, e, d]);
        }
      }
    }
    return ui.Vertices(
      ui.VertexMode.triangles,
      at,
      colors: colors,
      indices: faces,
    );
  }

  @override
  _Seen point(double km, double turn, Size size, {double lift = 0}) {
    final (x, y, z) = _rotate(_unit(0, 360 * km / journey.km), turn);
    return (
      at:
          size.center(Offset.zero) +
          Offset(x, -y) * _radius(size) * (1.015 + lift),
      depth: -z,
      front: z > 0,
    );
  }
}

class _ScenePainter extends CustomPainter {
  _ScenePainter({
    required this.model,
    required this.draw,
    required this.turn,
    required this.doneKm,
    required this.selected,
    required this.labels,
    required this.accent,
    required this.line,
    required this.card,
  }) : super(repaint: Listenable.merge([draw, turn]));

  final _Model model;
  final Animation<double> draw, turn;
  final double? doneKm;
  final Stop? selected;
  final bool labels;
  final Color accent, line, card;

  @override
  void paint(Canvas canvas, Size size) {
    final j = model.journey, t = turn.value;
    final faces = model.faces(t, size);
    canvas.drawVertices(faces, BlendMode.dst, Paint());
    faces.dispose();

    final shown = Curves.easeInOut.transform(draw.value) * j.km;
    final done = math.min(doneKm ?? j.km, j.km);
    _route(canvas, size, 0, shown, onAccent, 7);
    _route(canvas, size, 0, shown, Colors.white, 3.5);
    _route(canvas, size, 0, math.min(done, shown), accent, 4.5);

    for (final s in j.stops) {
      if (s.km > shown + .01) continue;
      final p = model.point(s.km, t, size);
      if (!p.front) continue;
      canvas
        ..drawCircle(p.at, 5, Paint()..color = onAccent)
        ..drawCircle(p.at, 3, Paint()..color = Colors.white);
    }
    if (!labels) return;
    final tags = <(String, double, bool)>[
      if (selected case final s?)
        (s.name, s.km, true)
      else if (doneKm != null)
        (done >= j.km ? 'Finished!' : 'You', done, true)
      else ...[
        (j.stops.first.name, 0, false),
        if (!j.onMoon) (j.stops.last.name, j.km, false),
      ],
    ];
    for (final (text, km, strong) in tags) {
      if (km > shown + .01) continue;
      final foot = model.point(km, t, size);
      if (!foot.front) continue;
      final head = model.point(km, t, size, lift: .17).at;
      final tip = j.onMoon ? foot.at + const Offset(0, -34) : head;
      canvas
        ..drawLine(
          foot.at,
          tip,
          Paint()
            ..color = line
            ..strokeWidth = 2.5,
        )
        ..drawCircle(foot.at, 6, Paint()..color = onAccent)
        ..drawCircle(
          foot.at,
          4,
          Paint()..color = strong ? accent : Colors.white,
        );
      _tag(canvas, size, text, tip, strong ? accent : Colors.white);
    }
  }

  void _route(
    Canvas canvas,
    Size size,
    double from,
    double to,
    Color color,
    double width,
  ) {
    if (to <= from) return;
    final path = Path();
    var down = false;
    const n = 120;
    for (var i = 0; i <= n; i++) {
      final p = model.point(from + (to - from) * i / n, turn.value, size);
      if (!p.front) {
        down = false;
      } else if (down) {
        path.lineTo(p.at.dx, p.at.dy);
      } else {
        path.moveTo(p.at.dx, p.at.dy);
        down = true;
      }
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  void _tag(Canvas canvas, Size size, String text, Offset tip, Color fill) {
    final t = TextPainter(
      text: TextSpan(
        text: text,
        style: const TextStyle(
          color: onAccent,
          fontFamily: 'Archivo',
          fontSize: 13,
          fontWeight: FontWeight.w700,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: size.width * .6);
    final w = t.width + 18, h = t.height + 10;
    final left = math.max(4.0, math.min(tip.dx - w / 2, size.width - w - 4));
    final box = Rect.fromLTWH(left, math.max(2, tip.dy - h), w, h);
    canvas.drawRRect(
      RRect.fromRectAndRadius(box, const Radius.circular(8)),
      Paint()..color = fill,
    );
    t
      ..paint(canvas, box.topLeft + const Offset(9, 5))
      ..dispose();
  }

  @override
  bool shouldRepaint(_ScenePainter o) =>
      o.doneKm != doneKm || o.selected != selected || o.accent != accent;
}
