import 'dart:math' as math;

import '../data/models.dart';

/// Turns noisy GPS fixes into distance, moving time, climb and splits.
///
/// Fixes that are inaccurate or imply an impossible speed are ignored, and time
/// spent standing still is left out of the moving time (auto-pause).
class RouteRecorder {
  RouteRecorder(this.type);

  final WorkoutType type;
  final List<List<RoutePoint>> segments = [];
  final List<int> splitsMs = [];
  double distanceM = 0;
  double ascentM = 0;
  int movingMs = 0;
  bool moving = false;

  static const maxAccuracyM = 25.0;
  static const minMoveM = 4.0;

  /// Standing longer than this without covering [minMoveM] counts as stopped.
  static const stillMs = 12000;

  RoutePoint? _last;
  double? _altRef;
  double? _altSmooth;
  int _splitStartMs = 0;

  /// Call on pause, so the gap is neither measured nor drawn.
  void breakSegment() {
    _last = null;
    _altRef = null;
    _altSmooth = null;
    moving = false;
  }

  void add(RoutePoint p, double accuracyM) {
    if (accuracyM > maxAccuracyM) return;
    final last = _last;
    if (last == null) {
      segments.add([p]);
      _last = p;
      _climb(p.alt);
      return;
    }
    final dt = p.tMs - last.tMs;
    if (dt <= 0) return;
    final d = metresBetween(last.lat, last.lng, p.lat, p.lng);
    if (d < minMoveM) {
      if (dt > stillMs) moving = false;
      return;
    }
    if (d / (dt / 1000) > type.maxSpeed) return;

    // After standing still, only count the time this distance plausibly took.
    final countedMs = dt > stillMs
        ? math.min(dt, math.max(stillMs, (d / 0.8 * 1000).round()))
        : dt;
    final before = distanceM, beforeMs = movingMs;
    distanceM += d;
    movingMs += countedMs;
    moving = true;
    while (distanceM >= (splitsMs.length + 1) * 1000) {
      final frac = ((splitsMs.length + 1) * 1000 - before) / d;
      final at = beforeMs + (countedMs * frac).round();
      splitsMs.add(at - _splitStartMs);
      _splitStartMs = at;
    }
    _climb(p.alt);
    segments.last.add(p);
    _last = p;
  }

  void _climb(double alt) {
    final s = _altSmooth = _altSmooth == null
        ? alt
        : _altSmooth! * 0.7 + alt * 0.3;
    final ref = _altRef ??= s;
    if (s - ref >= 3) {
      ascentM += s - ref;
      _altRef = s;
    } else if (s < ref) {
      _altRef = s;
    }
  }
}

double metresBetween(double lat1, double lng1, double lat2, double lng2) {
  const r = 6371000.0, rad = math.pi / 180;
  final dLat = (lat2 - lat1) * rad, dLng = (lng2 - lng1) * rad;
  final a =
      math.pow(math.sin(dLat / 2), 2) +
      math.cos(lat1 * rad) *
          math.cos(lat2 * rad) *
          math.pow(math.sin(dLng / 2), 2);
  return 2 * r * math.asin(math.min(1, math.sqrt(a)));
}
