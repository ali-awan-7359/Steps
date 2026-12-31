import 'dart:io';

import 'package:flutter/services.dart';

import '../data/models.dart';
import '../logic/dates.dart';
import '../logic/metrics.dart';

/// The platform's step sensor. Android runs a foreground service on the
/// hardware step counter; iOS reads the history that Core Motion keeps.
class StepSource {
  static const _channel = MethodChannel('steps/sensor');
  static const _live = EventChannel('steps/live');

  bool get canPause => Platform.isAndroid;
  bool get hasBatterySetting => Platform.isAndroid;

  /// Whether workout cues work with the screen off and no GPS running.
  bool get runsInBackground => Platform.isAndroid;

  Future<bool> available() async => await _channel.invokeMethod('available');
  Future<bool> hasPermission() async =>
      await _channel.invokeMethod('hasPermission');
  Future<bool> requestPermission() async =>
      await _channel.invokeMethod('requestPermission');
  Future<void> start() => _channel.invokeMethod('start');

  /// Fires whenever new steps may be available.
  Stream<void> get changes => _live.receiveBroadcastStream();

  Future<List<HourStat>> hourly(DateTime from) async {
    final rows = await _channel.invokeListMethod<List<Object?>>('hourly', {
      'from': from.millisecondsSinceEpoch,
    });
    return [
      for (final r in rows ?? const <List<Object?>>[])
        HourStat(
          hourOf(DateTime.fromMillisecondsSinceEpoch((r[0]! as num).toInt())),
          (r[1]! as num).toInt(),
          (r[2]! as num).toInt(),
          r.length > 3 ? (r[3]! as num).toInt() : null,
        ),
    ];
  }

  /// Water added from the notification and not yet passed to [clearWater].
  Future<List<WaterEntry>> pendingWater() async {
    if (!Platform.isAndroid) return const [];
    final rows = await _channel.invokeListMethod<List<Object?>>('pendingWater');
    return [
      for (final r in rows ?? const <List<Object?>>[])
        WaterEntry(
          at: DateTime.fromMillisecondsSinceEpoch((r[0]! as num).toInt()),
          ml: (r[1]! as num).toInt(),
        ),
    ];
  }

  Future<void> clearWater(DateTime last) =>
      _channel.invokeMethod('clearWater', last.millisecondsSinceEpoch);

  /// Gives the notification and widget what they need while the app is closed.
  Future<void> configure({
    required int goal,
    required BodyMetrics body,
    required bool imperial,
    required int accent,
    required List<int> edits,
    required int waterMl,
    required int cupMl,
    required bool skipRides,
    required List<int>? nudgeAt,
    required int streak,
    required String journey,
    required List<(double, String, double)> stops,
    required int journeySteps,
  }) async {
    if (!Platform.isAndroid) return;
    await _channel.invokeMethod('configure', {
      'goal': goal,
      'strideM': body.strideM,
      'kcalPerStep': body.stepKcal(1000) / 1000,
      'imperial': imperial,
      'accent': accent,
      'editDay': dayOf(DateTime.now()).millisecondsSinceEpoch,
      'edits': edits.join(','),
      'waterMl': waterMl,
      'cupMl': cupMl,
      'skipVehicle': skipRides,
      'nudge': nudgeAt != null,
      'nudgeAt': nudgeAt?.join(','),
      'streak': streak,
      'journeyName': journey,
      'journeyStops': [
        for (final (km, name, height) in stops) '$km|$name|$height',
      ].join('\n'),
      'journeySteps': journeySteps,
    });
  }

  /// Nudges, ride detection and widgets need a service that never sleeps.
  bool get hasCompanions => Platform.isAndroid;

  /// Counts the steps left out during rides since [from] after all.
  Future<void> countSkipped(DateTime from) =>
      _channel.invokeMethod('countSkipped', from.millisecondsSinceEpoch);

  /// Offers to put a widget on the home screen. False if that is impossible.
  Future<bool> pinWidget(String name) async =>
      await _channel.invokeMethod('pinWidget', name);

  Future<bool> isPaused() async =>
      Platform.isAndroid && await _channel.invokeMethod('isPaused');
  Future<void> setPaused(bool v) => _channel.invokeMethod('setPaused', v);

  Future<void> reset() async {
    if (Platform.isAndroid) await _channel.invokeMethod('reset');
  }

  Future<void> keepAwake(bool v) async {
    if (Platform.isAndroid) await _channel.invokeMethod('keepAwake', v);
  }

  Future<bool> batteryUnrestricted() async =>
      !Platform.isAndroid || await _channel.invokeMethod('batteryUnrestricted');
  Future<void> requestBatteryUnrestricted() =>
      _channel.invokeMethod('requestBatteryUnrestricted');
  Future<void> openSettings() => _channel.invokeMethod('openSettings');
}
