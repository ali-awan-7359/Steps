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
        ),
    ];
  }

  /// Gives the notification and widget what they need while the app is closed.
  Future<void> configure({
    required int goal,
    required BodyMetrics body,
    required bool imperial,
    required (int, int) accent,
  }) async {
    if (!Platform.isAndroid) return;
    await _channel.invokeMethod('configure', {
      'goal': goal,
      'strideM': body.strideM,
      'kcalPerStep': body.stepKcal(1000) / 1000,
      'imperial': imperial,
      'accentFrom': accent.$1,
      'accentTo': accent.$2,
    });
  }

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
