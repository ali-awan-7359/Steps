import 'dart:async';

import 'package:steps/data/models.dart';
import 'package:steps/logic/metrics.dart';
import 'package:steps/services/cloud_backup.dart';
import 'package:steps/services/health_link.dart';
import 'package:steps/services/reminders.dart';
import 'package:steps/services/step_source.dart';
import 'package:steps/services/updater.dart';

class FakeSource implements StepSource {
  final rows = <HourStat>[];
  bool granted = true;
  final live = StreamController<void>.broadcast();
  int? goal;
  List<int> edits = [];
  int waterMl = 0;
  List<WaterEntry> tapped = [];

  @override
  bool get canPause => true;
  @override
  bool get hasBatterySetting => true;
  @override
  bool get runsInBackground => true;
  @override
  Stream<void> get changes => live.stream;
  @override
  Future<bool> available() async => true;
  @override
  Future<bool> hasPermission() async => granted;
  @override
  Future<bool> requestPermission() async => granted = true;
  @override
  Future<List<HourStat>> hourly(DateTime from) async => [
    for (final r in rows)
      if (!r.hour.isBefore(from)) r,
  ];
  @override
  Future<List<WaterEntry>> pendingWater() async => [...tapped];
  @override
  Future<void> clearWater(DateTime last) async =>
      tapped.removeWhere((w) => !w.at.isAfter(last));
  @override
  Future<void> configure({
    required int goal,
    required BodyMetrics body,
    required bool imperial,
    required int accent,
    required List<int> edits,
    required int waterMl,
    required int cupMl,
  }) async {
    this.waterMl = waterMl;
    this.goal = goal;
    this.edits = edits;
  }

  @override
  Future<bool> isPaused() async => false;
  @override
  Future<bool> batteryUnrestricted() async => true;
  @override
  Future<void> reset() async => rows.clear();
  @override
  Future<void> start() async {}
  @override
  Future<void> setPaused(bool v) async {}
  @override
  Future<void> keepAwake(bool v) async {}
  @override
  Future<void> requestBatteryUnrestricted() async {}
  @override
  Future<void> openSettings() async {}
}

class FakeReminders implements Reminders {
  @override
  Future<void> init() async {}
  @override
  Future<bool> requestPermission() async => true;
  @override
  Future<void> cue(String title, String body) async {}
  @override
  Future<void> schedule({
    required int? walkAt,
    required bool water,
    required DateTime now,
  }) async {}
  @override
  Future<void> cancelAll() async {}
}

class FakeHealth implements HealthLink {
  HealthData data = const HealthData([], [], []);
  final written = <HourStat>[];
  bool history = false;
  DateTime? from;

  @override
  Future<HealthStatus> status() async => HealthStatus.ready;
  @override
  Future<bool> connect() async => true;
  @override
  Future<bool> hasHistory() async => history;
  @override
  Future<HealthData> read({
    required DateTime from,
    required DateTime stepsBefore,
  }) async {
    this.from = from;
    return data;
  }

  @override
  Future<void> write({
    List<HourStat> steps = const [],
    Workout? workout,
    double? weightKg,
    int? waterMl,
  }) async => written.addAll(steps);
}

class FakeCloud implements CloudBackup {
  final files = <String, String>{};
  bool broken = false;

  @override
  bool get supported => true;
  @override
  Future<({String uri, String place})?> choose(String name) async =>
      (uri: 'drive/$name', place: 'Google Drive');
  @override
  Future<void> write(String uri, String text) async {
    if (broken) throw Exception('offline');
    files[uri] = text;
  }

  @override
  Future<void> forget(String uri) async => files.remove(uri);
}

class FakeUpdater extends Updater {
  @override
  bool get supported => true;
  @override
  Future<void> check() async {}
}
