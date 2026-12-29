import 'dart:io';

import 'package:flutter/services.dart';

import '../data/models.dart';

enum HealthStatus { missing, update, ready }

class HealthData {
  const HealthData(this.steps, this.weights, this.sleep);

  final List<HourStat> steps;
  final List<WeightEntry> weights;
  final List<LogEntry> sleep;
}

/// Health Connect on Android, which Samsung Health and others also use.
class HealthLink {
  static const _channel = MethodChannel('steps/health');

  Future<HealthStatus> status() async => !Platform.isAndroid
      ? HealthStatus.missing
      : HealthStatus.values.byName(
          await _channel.invokeMethod<String>('status') ?? 'missing',
        );

  /// Opens the permission screen. True when at least one kind was allowed.
  Future<bool> connect() async =>
      (await _channel.invokeMethod<int>('request') ?? 0) > 0;

  /// Whether data from more than 30 days back may be read.
  Future<bool> hasHistory() async =>
      await _channel.invokeMethod<bool>('history') ?? false;

  Future<HealthData> read({
    required DateTime from,
    required DateTime stepsBefore,
  }) async {
    final m = await _channel.invokeMapMethod<String, List<Object?>>('read', {
      'from': from.millisecondsSinceEpoch,
      'stepsBefore': stepsBefore.millisecondsSinceEpoch,
    });
    DateTime at(Object? ms) =>
        DateTime.fromMillisecondsSinceEpoch((ms! as num).toInt());
    List<List<Object?>> rows(String k) => [
      for (final r in m?[k] ?? const <Object?>[]) (r! as List).cast<Object?>(),
    ];
    return HealthData(
      [
        for (final r in rows('steps'))
          HourStat(
            at(r[0]),
            (r[1]! as num).toInt(),
            // Active time is not shared, so assume an ordinary cadence.
            ((r[1]! as num) * 545).clamp(0, 3600000).toInt(),
          ),
      ],
      [
        for (final r in rows('weights'))
          WeightEntry(at(r[0]), (r[1]! as num).toDouble()),
      ],
      [
        for (final r in rows('sleep'))
          LogEntry(kind: LogKind.sleep, at: at(r[0]), end: at(r[1])),
      ],
    );
  }

  Future<void> write({
    List<HourStat> steps = const [],
    Workout? workout,
    double? weightKg,
    int? waterMl,
  }) => _channel.invokeMethod('write', {
    'steps': [
      for (final h in steps) [h.hour.millisecondsSinceEpoch, h.steps],
    ],
    'workout': workout == null
        ? null
        : {
            'type': workout.type.name,
            'start': workout.start.millisecondsSinceEpoch,
            'end': workout.end.millisecondsSinceEpoch,
          },
    'weight': weightKg,
    'waterMl': waterMl,
  });
}
