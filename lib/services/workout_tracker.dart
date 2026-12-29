import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';

import '../app_state.dart';
import '../data/models.dart';
import '../logic/coach.dart';
import '../logic/route_recorder.dart';

enum TrackerStatus { idle, running, paused }

/// Records one workout at a time, with GPS or (indoors) from steps alone.
class WorkoutTracker extends ChangeNotifier {
  WorkoutTracker(this.app);

  final AppState app;

  TrackerStatus status = TrackerStatus.idle;
  WorkoutType type = WorkoutType.walk;
  IntervalPlan? plan;
  bool indoor = false;
  String? gpsProblem;
  RouteRecorder _route = RouteRecorder(WorkoutType.walk);
  DateTime _start = DateTime.now();

  int _elapsedBefore = 0;
  DateTime? _resumedAt;
  int _stepsBefore = 0;
  int _stepsAtResume = 0;
  int? _phase;
  int _ticks = 0;
  Timer? _timer;
  StreamSubscription<Position>? _gps;

  List<List<RoutePoint>> get segments => _route.segments;
  List<int> get splitsMs => _route.splitsMs;
  double get ascentM => _route.ascentM;

  int get elapsedMs =>
      _elapsedBefore +
      (_resumedAt == null
          ? 0
          : DateTime.now().difference(_resumedAt!).inMilliseconds);

  int get steps =>
      _stepsBefore +
      (_resumedAt == null ? 0 : app.history.totalSteps - _stepsAtResume);

  double get distanceM => indoor ? app.body.distanceM(steps) : _route.distanceM;
  int get movingMs => indoor ? elapsedMs : _route.movingMs;
  double get kcal => app.body.kcal(type, distanceM);
  bool get autoPaused =>
      status == TrackerStatus.running &&
      !indoor &&
      !_route.moving &&
      _route.segments.isNotEmpty;
  IntervalPhase? get phase => plan?.at(elapsedMs ~/ 1000);

  /// Asks for location access. Returns a message when GPS cannot be used.
  static Future<String?> prepareGps() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      return 'Location is switched off on this phone.';
    }
    var p = await Geolocator.checkPermission();
    if (p == LocationPermission.denied) {
      p = await Geolocator.requestPermission();
    }
    return switch (p) {
      LocationPermission.always || LocationPermission.whileInUse => null,
      LocationPermission.deniedForever =>
        'Location access is blocked. Allow it in the app settings.',
      _ => 'Location access is needed to record a route.',
    };
  }

  Future<void> start(
    WorkoutType t, {
    bool noGps = false,
    IntervalPlan? intervals,
  }) async {
    if (status != TrackerStatus.idle) return;
    status = TrackerStatus.running;
    type = t;
    indoor = noGps;
    plan = intervals;
    gpsProblem = null;
    _route = RouteRecorder(t);
    _start = DateTime.now();
    _elapsedBefore = 0;
    _stepsBefore = 0;
    _phase = null;
    _ticks = 0;
    await app.source.keepAwake(true);
    await _run();
  }

  Future<void> _run() async {
    await app.sync();
    _stepsAtResume = app.history.totalSteps;
    _resumedAt = DateTime.now();
    status = TrackerStatus.running;
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
    if (!indoor) {
      _gps = Geolocator.getPositionStream(locationSettings: _gpsSettings())
          .listen(
            _onFix,
            onError: (Object e) {
              gpsProblem = 'GPS signal lost';
              notifyListeners();
            },
          );
    }
    notifyListeners();
  }

  LocationSettings _gpsSettings() => Platform.isIOS
      ? AppleSettings(
          accuracy: LocationAccuracy.best,
          activityType: ActivityType.fitness,
          allowBackgroundLocationUpdates: true,
          showBackgroundLocationIndicator: true,
          pauseLocationUpdatesAutomatically: false,
        )
      : AndroidSettings(
          accuracy: LocationAccuracy.best,
          intervalDuration: const Duration(seconds: 2),
          foregroundNotificationConfig: ForegroundNotificationConfig(
            notificationTitle: '${type.label} in progress',
            notificationText: 'Recording your route',
            enableWakeLock: true,
            setOngoing: true,
          ),
        );

  void _onFix(Position p) {
    gpsProblem = null;
    _route.add(
      RoutePoint(
        p.latitude,
        p.longitude,
        p.altitude,
        p.timestamp.millisecondsSinceEpoch,
      ),
      p.accuracy,
    );
  }

  void _tick() {
    _ticks++;
    final plan = this.plan;
    if (plan != null) {
      final now = plan.at(elapsedMs ~/ 1000);
      final index = now?.index ?? -1;
      if (index != _phase) {
        _phase = index;
        HapticFeedback.heavyImpact();
        app.reminders.cue(
          now == null
              ? 'Intervals complete'
              : now.fast
              ? 'Speed up'
              : 'Slow down',
          now == null
              ? 'Great work. Cool down at an easy pace.'
              : 'Round ${now.round} of ${plan.rounds}, '
                    '${now.remainingSec ~/ 60} min '
                    '${now.fast ? 'brisk' : 'easy'}',
        );
      }
    }
    if (_ticks % 15 == 0) {
      unawaited(app.setWorkoutDraft(jsonEncode(_build().toRow())));
    }
    notifyListeners();
  }

  Future<void> pause() async {
    if (status != TrackerStatus.running) return;
    await _halt();
    status = TrackerStatus.paused;
    notifyListeners();
  }

  Future<void> resume() async {
    if (status == TrackerStatus.paused) await _run();
  }

  Future<void> _halt() async {
    _timer?.cancel();
    final gps = _gps;
    _gps = null;
    await gps?.cancel();
    await app.sync();
    _elapsedBefore = elapsedMs;
    _stepsBefore = steps;
    _resumedAt = null;
    _route.breakSegment();
  }

  Workout _build() => Workout(
    type: type,
    start: _start,
    end: DateTime.now(),
    movingMs: movingMs,
    distanceM: distanceM,
    steps: type.onFoot ? steps : 0,
    ascentM: ascentM,
    kcal: kcal,
    splitsMs: List.of(splitsMs),
    segments: [for (final s in segments) List.of(s)],
  );

  Future<void> finish({required bool save}) async {
    if (status == TrackerStatus.idle) return;
    if (status == TrackerStatus.running) await _halt();
    if (save) await app.addWorkout(_build());
    await app.setWorkoutDraft(null);
    await app.source.keepAwake(false);
    status = TrackerStatus.idle;
    notifyListeners();
  }

  /// Saves a workout that was cut short because the app was closed.
  Future<bool> recoverDraft() async {
    final draft = app.workoutDraft;
    if (draft == null || status != TrackerStatus.idle) return false;
    try {
      final row = (jsonDecode(draft) as Map).cast<String, Object?>();
      await app.addWorkout(Workout.fromRow(row));
      return true;
    } on Object {
      return false; // An unreadable draft is not worth blocking the app for.
    } finally {
      await app.setWorkoutDraft(null);
    }
  }
}
