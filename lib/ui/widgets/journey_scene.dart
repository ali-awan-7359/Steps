import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../logic/journey_map.dart';
import '../../logic/journeys.dart';
import '../theme.dart';

/// A journey as a 3D model of its real ground, or the Moon. When it opens, the
/// camera flies along the route and then pulls back to show all of it.
class JourneyScene extends StatefulWidget {
  const JourneyScene({
    super.key,
    required this.journey,
    this.doneKm,
    this.selected,
    this.height = 300,
    this.live = true,
    this.sharp = false,
  });

  final Journey journey;

  /// How far the user is; null when they are not on this journey.
  final double? doneKm;

  /// A stop to fly to.
  final Stop? selected;
  final double height;

  /// False for a still picture, as in lists.
  final bool live;

  /// Gives a still picture the full detail and the name pins.
  final bool sharp;

  @override
  State<JourneyScene> createState() => _JourneySceneState();
}

class _JourneySceneState extends State<JourneyScene>
    with TickerProviderStateMixin {
  /// How much of the flight along the route has been shown.
  late final _fly = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 7500),
  )..addListener(_steer);

  /// The kilometre the camera looks at, how near it is, and its direction.
  late final _km = AnimationController.unbounded(vsync: this);
  late final _near = AnimationController(vsync: this);
  late final _turn = AnimationController.unbounded(vsync: this);

  _View? _view;
  bool _started = false;

  Journey get j => widget.journey;

  /// The direction that shows a journey best: mostly looking north, or along
  /// the route when that runs far from west to east.
  double get _rest => j.onMoon ? 0 : .42;

  bool get _still => !widget.live || MediaQuery.disableAnimationsOf(context);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _turn.value = _rest;
    _km.value = _home;
    if (_still) _fly.value = 1;
    final small = !widget.live && !widget.sharp;
    final map = JourneyMap.ready(j, small: small);
    if (map != null) {
      _show(map);
    } else {
      JourneyMap.load(j, small: small).then((m) {
        if (mounted) setState(() => _show(m));
      });
    }
  }

  /// Where the Moon rests: at the user's position, or at Apollo 11's.
  double get _home => widget.doneKm ?? (j.onMoon ? 713 : 0);

  void _show(JourneyMap map) {
    _view = j.onMoon ? _Globe(map) : _Ground(map);
    if (!_still) _play();
  }

  void _play() {
    _km.stop();
    _near.stop();
    _turn.stop();
    _fly.forward(from: 0);
  }

  static double _part(double v, double from, double to) =>
      Curves.easeInOutCubic.transform(((v - from) / (to - from)).clamp(0, 1));

  /// The share of the route drawn at a moment of the flight.
  double get _shown => _part(_fly.value, 0, .78);

  void _steer() {
    if (!_fly.isAnimating) return;
    final v = _fly.value;
    if (j.onMoon) {
      _km.value = _home - (1 - _part(v, 0, .8)) * j.km;
      return;
    }
    _km.value = _shown * j.km;
    _near.value = 1 - _part(v, .70, 1);
    _turn.value = _rest + .75 * (1 - _part(v, 0, 1));
  }

  @override
  void didUpdateWidget(JourneyScene old) {
    super.didUpdateWidget(old);
    final s = widget.selected;
    if (s == old.selected) return;
    if (_fly.isAnimating) _fly.value = 1;
    var to = s?.km ?? _home;
    // The short way round the Moon.
    if (j.onMoon) {
      to = _km.value + (to - _km.value + j.km / 2) % j.km - j.km / 2;
    }
    // From far out, straight to the stop; from another stop, along the path.
    final close = _near.value > .3;
    if (_still) {
      _km.value = to;
      _near.value = s == null ? 0 : 1;
      return;
    }
    const time = Duration(milliseconds: 1300);
    if (j.onMoon || close && s != null) {
      _km.animateTo(to, duration: time, curve: Curves.easeInOutCubic);
    } else if (s != null) {
      _km.value = to;
    }
    _near.animateTo(
      s == null ? 0 : 1,
      duration: time,
      curve: Curves.easeInOutCubic,
    );
  }

  @override
  void dispose() {
    _fly.dispose();
    _km.dispose();
    _near.dispose();
    _turn.dispose();
    super.dispose();
  }

  void _hold(DragStartDetails _) {
    if (_fly.isAnimating) {
      _fly.value = 1;
      if (!j.onMoon) {
        _near.animateTo(0, duration: const Duration(milliseconds: 700));
      }
    }
    _turn.stop();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final view = _view;
    final scene = SizedBox(
      width: double.infinity,
      height: widget.height,
      child: AnimatedOpacity(
        opacity: view == null ? 0 : 1,
        duration: Duration(milliseconds: _still ? 0 : 350),
        child: view == null
            ? null
            : RepaintBoundary(
                child: CustomPaint(
                  painter: _ScenePainter(
                    view: view,
                    journey: j,
                    fly: _fly,
                    shown: () => _shown,
                    km: _km,
                    near: _near,
                    turn: _turn,
                    doneKm: widget.doneKm,
                    selected: widget.selected,
                    labels: widget.live || widget.sharp,
                    accent: Look.of(context).accent.color,
                    earth: t.brightness == Brightness.dark
                        ? const Color(0xFF2B2622)
                        : const Color(0xFFB9AE9C),
                  ),
                ),
              ),
      ),
    );
    if (!widget.live) return ExcludeSemantics(child: scene);
    return Semantics(
      image: true,
      label: '3D model of ${j.name}',
      child: GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          _play();
        },
        onHorizontalDragStart: _hold,
        onHorizontalDragUpdate: (d) => _turn.value += d.delta.dx * .008,
        onHorizontalDragEnd: (d) => _turn.animateWith(
          FrictionSimulation(
            .05,
            _turn.value,
            (d.primaryVelocity ?? 0) * .008,
            tolerance: const Tolerance(velocity: .02, distance: .001),
          ),
        ),
        child: scene,
      ),
    );
  }
}

/// Where the camera is.
class _Camera {
  const _Camera(this.size, this.km, this.near, this.turn);

  final Size size;
  final double km, near, turn;
}

typedef _Seen = ({Offset at, bool front});

abstract class _View {
  /// Has to be called before the rest, once for every picture.
  void look(_Camera camera);
  void paint(Canvas canvas, Color earth);
  _Seen point(double km, {double lift = 0});
}

final _identity = Float64List.fromList([
  1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, //
]);

Paint _photoPaint(ui.Image photo) => Paint()
  ..shader = ui.ImageShader(
    photo,
    TileMode.clamp,
    TileMode.clamp,
    _identity,
    filterQuality: FilterQuality.medium,
  );

/// A block of real ground.
class _Ground extends _View {
  _Ground(this.map) : _paint = _photoPaint(map.photo) {
    final across = map.cols + 1, n = across * (map.rows + 1);
    _x = Float32List(n);
    _y = Float32List(n);
    _photo = Float32List(n * 2);
    for (var j = 0, k = 0; j <= map.rows; j++) {
      for (var i = 0; i <= map.cols; i++, k++) {
        final u = i / map.cols, v = j / map.rows;
        _x[k] = (u * 2 - 1) * map.wide;
        _y[k] = (1 - v * 2) * map.high;
        _photo[k * 2] = u * map.photo.width;
        _photo[k * 2 + 1] = v * map.photo.height;
      }
    }
    _at = Float32List(n * 2);
  }

  final JourneyMap map;
  final Paint _paint;
  late final Float32List _x, _y, _photo, _at;

  static const _away = 3.4, _base = -.14;

  late double _sin, _cos, _sinP, _cosP, _scale, _ox, _oy;
  var _tx = 0.0, _ty = 0.0, _tz = 0.0;

  Offset _project(double x, double y, double z) {
    final dx = x - _tx, dy = y - _ty, dz = z - _tz;
    final right = dx * _cos - dy * _sin, far = dx * _sin + dy * _cos;
    final k = _scale / (_away + far * _cosP - dz * _sinP);
    return Offset(_ox + right * k, _oy - (far * _sinP + dz * _cosP) * k);
  }

  @override
  void look(_Camera c) {
    _sin = math.sin(c.turn);
    _cos = math.cos(c.turn);
    // Lower down when near, for a sense of height.
    final pitch = .80 - .26 * c.near;
    _sinP = math.sin(pitch);
    _cosP = math.cos(pitch);

    // First the whole block, fitted into the picture.
    _tx = _ty = _tz = _ox = _oy = 0;
    _scale = 1;
    var box = Rect.zero;
    for (final x in [-map.wide, map.wide]) {
      for (final y in [-map.high, map.high]) {
        for (final z in [_base, .12]) {
          final p = _project(x, y, z);
          box = box == Rect.zero
              ? Rect.fromCircle(center: p, radius: 1e-6)
              : box.expandToInclude(Rect.fromCircle(center: p, radius: 1e-6));
        }
      }
    }
    final fit = math.min(
      c.size.width * .97 / box.width,
      c.size.height * .94 / box.height,
    );
    final (x, y, z) = map.at(c.km);
    final n = c.near;
    _tx = x * n;
    _ty = y * n;
    _tz = z * n;
    final close = math.max(fit * 2.4, c.size.width * 3.6 / 2);
    // Zooming feels even when the scale grows by a constant factor.
    _scale = fit * math.pow(close / fit, n);
    _ox = c.size.width / 2 - box.center.dx * fit * (1 - n);
    _oy = c.size.height / 2 - box.center.dy * fit * (1 - n) + 24 * n;
  }

  static final _orders = <(int, int, bool, bool, bool), Uint16List>{};

  /// The squares from the farthest to the nearest, so nearer hills cover those
  /// behind them.
  Uint16List _order() {
    final right = _sin > 0, up = _cos > 0;
    final rowsFirst = _cos.abs() > _sin.abs();
    return _orders[(map.cols, map.rows, rowsFirst, right, up)] ??= () {
      final out = Uint16List(map.cols * map.rows * 6);
      var n = 0;
      void square(int i, int j) {
        final a = j * (map.cols + 1) + i, d = a + map.cols + 1;
        out
          ..[n++] = a
          ..[n++] = a + 1
          ..[n++] = d
          ..[n++] = a + 1
          ..[n++] = d + 1
          ..[n++] = d;
      }

      int col(int i) => right ? map.cols - 1 - i : i;
      int row(int j) => up ? j : map.rows - 1 - j;
      if (rowsFirst) {
        for (var j = 0; j < map.rows; j++) {
          for (var i = 0; i < map.cols; i++) {
            square(col(i), row(j));
          }
        }
      } else {
        for (var i = 0; i < map.cols; i++) {
          for (var j = 0; j < map.rows; j++) {
            square(col(i), row(j));
          }
        }
      }
      return out;
    }();
  }

  @override
  void paint(Canvas canvas, Color earth) {
    for (var k = 0; k < _x.length; k++) {
      final p = _project(_x[k], _y[k], map.z[k]);
      _at[k * 2] = p.dx;
      _at[k * 2 + 1] = p.dy;
    }
    final land = ui.Vertices.raw(
      ui.VertexMode.triangles,
      _at,
      textureCoordinates: _photo,
      indices: _order(),
    );
    canvas.drawVertices(land, BlendMode.srcOver, _paint);
    land.dispose();

    // The cut sides that face the camera.
    void side(int first, int step, int count, double shade) {
      final path = Path();
      for (var i = 0; i <= count; i++) {
        final k = first + step * i;
        i == 0
            ? path.moveTo(_at[k * 2], _at[k * 2 + 1])
            : path.lineTo(_at[k * 2], _at[k * 2 + 1]);
      }
      for (final k in [first + step * count, first]) {
        final p = _project(_x[k], _y[k], _base);
        path.lineTo(p.dx, p.dy);
      }
      canvas.drawPath(
        path..close(),
        Paint()..color = Color.lerp(earth, Colors.black, shade)!,
      );
    }

    final across = map.cols + 1;
    if (_cos > 0) side(map.rows * across, 1, map.cols, .0);
    if (_cos < 0) side(0, 1, map.cols, .0);
    if (_sin > 0) side(0, across, map.rows, .3);
    if (_sin < 0) side(map.cols, across, map.rows, .3);
  }

  @override
  _Seen point(double km, {double lift = 0}) {
    final (x, y, z) = map.at(km);
    return (at: _project(x, y, z + .004 + lift), front: true);
  }
}

/// The Moon with its real face.
class _Globe extends _View {
  _Globe(this.map) : _paint = _photoPaint(map.photo) {
    for (var j = 0; j <= _rows; j++) {
      for (var i = 0; i <= _cols; i++) {
        final (x, y, z) = _unit(90 - 180 * j / _rows, 360 * i / _cols - 180);
        _dots.addAll([x, y, z]);
        _photo.addAll([
          i / _cols * map.photo.width,
          j / _rows * map.photo.height,
        ]);
      }
    }
  }

  static const _rows = 48, _cols = 96, _deg = math.pi / 180, _tilt = .22;

  final JourneyMap map;
  final Paint _paint;
  final _dots = <double>[], _photo = <double>[];
  late double _r, _sin, _cos;
  late Offset _middle;

  static (double, double, double) _unit(double lat, double lng) => (
    math.cos(lat * _deg) * math.sin(lng * _deg),
    math.sin(lat * _deg),
    math.cos(lat * _deg) * math.cos(lng * _deg),
  );

  @override
  void look(_Camera c) {
    _r = math.min(c.size.width, c.size.height) * (.44 + .1 * c.near);
    _middle = c.size.center(Offset.zero);
    final turn = c.turn - c.km / Journey.byId('moon')!.km * 2 * math.pi;
    _sin = math.sin(turn);
    _cos = math.cos(turn);
  }

  (double, double, double) _rotate(double x, double y, double z) {
    final rx = x * _cos + z * _sin, rz = z * _cos - x * _sin;
    final ct = math.cos(_tilt), st = math.sin(_tilt);
    return (rx, y * ct - rz * st, y * st + rz * ct);
  }

  @override
  void paint(Canvas canvas, Color earth) {
    final n = _dots.length ~/ 3;
    final at = Float32List(n * 2), colors = Int32List(n);
    final depth = Float32List(n);
    for (var k = 0; k < n; k++) {
      final (x, y, z) = _rotate(
        _dots[k * 3],
        _dots[k * 3 + 1],
        _dots[k * 3 + 2],
      );
      // Points just behind the edge are brought onto it, for a round outline.
      final out = z < 0 ? 1 / math.sqrt(math.max(1e-6, x * x + y * y)) : 1.0;
      at[k * 2] = _middle.dx + x * out * _r;
      at[k * 2 + 1] = _middle.dy - y * out * _r;
      depth[k] = z;
      final sun = (x * -.62 + y * .34 + z * .72).clamp(0.0, 1.0);
      final v = (255 * (.05 + .95 * math.pow(sun, .75))).round();
      colors[k] = 0xFF000000 | v << 16 | v << 8 | v;
    }
    final faces = <int>[];
    for (var j = 0; j < _rows; j++) {
      for (var i = 0; i < _cols; i++) {
        final a = j * (_cols + 1) + i, b = a + 1, d = a + _cols + 1;
        if (math.max(
              math.max(depth[a], depth[b]),
              math.max(depth[d], depth[d + 1]),
            ) >
            0) {
          faces.addAll([a, b, d, b, d + 1, d]);
        }
      }
    }
    final ball = ui.Vertices.raw(
      ui.VertexMode.triangles,
      at,
      textureCoordinates: Float32List.fromList(_photo),
      colors: colors,
      indices: Uint16List.fromList(faces),
    );
    canvas.drawVertices(ball, BlendMode.modulate, _paint);
    ball.dispose();
  }

  @override
  _Seen point(double km, {double lift = 0}) {
    final (ux, uy, uz) = _unit(0, 360 * km / Journey.byId('moon')!.km);
    final (x, y, z) = _rotate(ux, uy, uz);
    return (at: _middle + Offset(x, -y) * _r * (1.01 + lift), front: z > 0);
  }
}

class _ScenePainter extends CustomPainter {
  _ScenePainter({
    required this.view,
    required this.journey,
    required this.fly,
    required this.shown,
    required this.km,
    required this.near,
    required this.turn,
    required this.doneKm,
    required this.selected,
    required this.labels,
    required this.accent,
    required this.earth,
  }) : super(repaint: Listenable.merge([fly, km, near, turn]));

  final _View view;
  final Journey journey;
  final Animation<double> fly, km, near, turn;
  final double Function() shown;
  final double? doneKm;
  final Stop? selected;
  final bool labels;
  final Color accent, earth;

  @override
  void paint(Canvas canvas, Size size) {
    final j = journey;
    canvas.clipRect(Offset.zero & size);
    view
      ..look(_Camera(size, km.value, near.value, turn.value))
      ..paint(canvas, earth);

    final flying = fly.isAnimating;
    final head = shown() * j.km;
    final done = math.min(doneKm ?? j.km, j.km);
    final thick = labels ? 1 + .5 * near.value : .7;
    final path = _path(head);
    void line(Path p, Color color, double width) => canvas.drawPath(
      p,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = width * thick
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    line(path, onAccent.withValues(alpha: .75), 6.5);
    line(path, Colors.white, 3.4);
    line(_path(math.min(done, head)), accent, 4);

    for (final s in j.stops) {
      if (s.km > head + .01) continue;
      final p = view.point(s.km);
      if (!p.front) continue;
      canvas
        ..drawCircle(p.at, 4.6 * thick, Paint()..color = onAccent)
        ..drawCircle(p.at, 2.8 * thick, Paint()..color = Colors.white);
    }
    if (!labels) return;

    if (flying && !j.onMoon) {
      // The place being passed is named, so the flight tells the story.
      final here = j.stops.reduce(
        (a, b) => (b.km - head).abs() < (a.km - head).abs() ? b : a,
      );
      final off = (here.km - head).abs() / j.km;
      if (near.value > .5 && off < .055) {
        _pin(canvas, size, here.name, here.km, false, 1 - off / .055);
      } else if (near.value <= .5) {
        _pin(canvas, size, j.stops.last.name, j.km, false, 1 - 2 * near.value);
      }
      final p = view.point(head).at;
      canvas
        ..drawCircle(p, 9, Paint()..color = onAccent)
        ..drawCircle(p, 6.5, Paint()..color = accent);
    } else if (selected case final s?) {
      _pin(canvas, size, s.name, s.km, true, 1);
    } else if (doneKm != null) {
      _pin(canvas, size, done >= j.km ? 'Finished!' : 'You', done, true, 1);
    } else {
      _pin(canvas, size, j.stops.first.name, 0, false, 1);
      if (!j.onMoon) _pin(canvas, size, j.stops.last.name, j.km, false, 1);
    }
  }

  void _pin(
    Canvas canvas,
    Size size,
    String text,
    double km,
    bool strong,
    double seen,
  ) {
    final foot = view.point(km);
    if (!foot.front || seen <= 0) return;
    final tip = foot.at + const Offset(0, -30);
    final a = Curves.easeOut.transform(seen.clamp(0, 1));
    final fill = (strong ? accent : Colors.white).withValues(alpha: a);
    canvas
      ..drawLine(
        foot.at,
        tip,
        Paint()
          ..color = Colors.white.withValues(alpha: a)
          ..strokeWidth = 2,
      )
      ..drawCircle(foot.at, 7, Paint()..color = onAccent.withValues(alpha: a))
      ..drawCircle(foot.at, 5, Paint()..color = fill);
    final t = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: onAccent.withValues(alpha: a),
          fontFamily: 'Archivo',
          fontSize: 14,
          fontWeight: FontWeight.w700,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: size.width * .6);
    final w = t.width + 22, h = t.height + 12;
    final box = Rect.fromLTWH(
      (tip.dx - w / 2).clamp(6.0, math.max(6.0, size.width - w - 6)),
      math.max(4, tip.dy - h),
      w,
      h,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(box, const Radius.circular(12)),
      Paint()..color = fill,
    );
    t
      ..paint(canvas, box.topLeft + const Offset(11, 6))
      ..dispose();
  }

  Path _path(double to) {
    final path = Path();
    if (to <= 0) return path;
    var down = false;
    const n = 400;
    for (var i = 0; i <= n; i++) {
      final p = view.point(to * i / n);
      if (!p.front) {
        down = false;
      } else if (down) {
        path.lineTo(p.at.dx, p.at.dy);
      } else {
        path.moveTo(p.at.dx, p.at.dy);
        down = true;
      }
    }
    return path;
  }

  @override
  bool shouldRepaint(_ScenePainter o) =>
      o.view != view ||
      o.doneKm != doneKm ||
      o.selected != selected ||
      o.accent != accent ||
      o.earth != earth;
}
