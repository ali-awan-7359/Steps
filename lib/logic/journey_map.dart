import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';

import 'journeys.dart';

/// The real ground under a journey: heights, a lit satellite picture and the
/// path. Made by tool/journey_maps.py. The Moon has only a picture.
///
/// Positions: x to the east and y to the north, the longer side from -1 to 1.
class JourneyMap {
  JourneyMap._(
    this.photo, {
    this.cols = 0,
    this.rows = 0,
    this.wide = 1,
    this.high = 1,
    this.z = const [],
    this.route = const [],
  });

  final ui.Image photo;
  final int cols, rows;
  final double wide, high;

  /// Heights of the corners, row by row from the north-west.
  final List<double> z;
  final List<(double x, double y, double km)> route;

  static final _loading = <(String, bool), Future<JourneyMap>>{};
  static final _ready = <(String, bool), JourneyMap>{};

  /// The map if it was loaded before. [small] is a lighter one for lists.
  static JourneyMap? ready(Journey j, {bool small = false}) =>
      _ready[(j.id, small)];

  static Future<JourneyMap> load(Journey j, {bool small = false}) =>
      _loading[(j.id, small)] ??= _load(
        j,
        small,
      ).then((m) => _ready[(j.id, small)] = m);

  static Future<ui.Image> _picture(String file, {int? width}) async {
    final data = await rootBundle.load('assets/journeys/$file');
    final codec = await ui.instantiateImageCodec(
      data.buffer.asUint8List(),
      targetWidth: width,
    );
    final frame = await codec.getNextFrame();
    codec.dispose();
    return frame.image;
  }

  static Future<JourneyMap> _load(Journey j, bool small) async {
    if (j.onMoon) {
      return JourneyMap._(
        await _picture('moon.webp', width: small ? 1024 : null),
      );
    }
    final about = jsonDecode(
      await rootBundle.loadString('assets/journeys/${j.id}.json'),
    ) as Map;
    double number(String k) => (about[k] as num).toDouble();
    final wide = number('wide'), high = number('high');
    final photo = await _picture(
      '${j.id}.webp',
      width: small ? (760 * wide).round() : null,
    );
    final grid = await _picture('${j.id}.png');
    final bytes = (await grid.toByteData(
      format: ui.ImageByteFormat.rawStraightRgba,
    ))!;
    final low = number('low'), span = number('metres');
    final range = math.max(1.0, number('top') - low);
    // True to scale in high mountains; gentler land is raised to be seen.
    final tall = (range / span * 2 * 1.7).clamp(.10, .36);
    // Half as fine for lists, where all maps are drawn at once.
    final step = small ? 2 : 1;
    final cols = (grid.width - 1) ~/ step, rows = (grid.height - 1) ~/ step;
    final z = Float32List((cols + 1) * (rows + 1));
    for (var j = 0, k = 0; j <= rows; j++) {
      for (var i = 0; i <= cols; i++, k++) {
        final at =
            ((j * (grid.height - 1) / rows).round() * grid.width +
                (i * (grid.width - 1) / cols).round()) *
            4;
        final m = bytes.getUint8(at) * 256 + bytes.getUint8(at + 1);
        z[k] = (m - low) / range * tall;
      }
    }
    final map = JourneyMap._(
      photo,
      cols: cols,
      rows: rows,
      wide: wide,
      high: high,
      z: z,
      route: [
        for (final p in about['route'] as List)
          (
            ((p as List)[0] as num) * 2 * wide - wide,
            high - (p[1] as num) * 2 * high,
            (p[2] as num).toDouble(),
          ),
      ],
    );
    grid.dispose();
    return map;
  }

  /// The height of the ground at a position.
  double ground(double x, double y) {
    final u = ((x + wide) / (2 * wide) * cols).clamp(0.0, cols - 1e-6);
    final v = ((high - y) / (2 * high) * rows).clamp(0.0, rows - 1e-6);
    final i = u.floor(), j = v.floor(), a = u - i, b = v - j;
    final k = j * (cols + 1) + i;
    return (z[k] * (1 - a) + z[k + 1] * a) * (1 - b) +
        (z[k + cols + 1] * (1 - a) + z[k + cols + 2] * a) * b;
  }

  /// Where the path is after [km], on the ground.
  (double, double, double) at(double km) {
    var a = 0, b = route.length - 1;
    while (b - a > 1) {
      final m = (a + b) ~/ 2;
      if (route[m].$3 <= km) {
        a = m;
      } else {
        b = m;
      }
    }
    final (ax, ay, ak) = route[a];
    final (bx, by, bk) = route[b];
    final t = bk == ak ? 0.0 : ((km - ak) / (bk - ak)).clamp(0.0, 1.0);
    final x = ax + (bx - ax) * t, y = ay + (by - ay) * t;
    return (x, y, ground(x, y));
  }
}
