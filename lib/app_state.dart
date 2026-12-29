import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'data/database.dart';
import 'data/models.dart';
import 'logic/dates.dart';
import 'logic/history.dart';
import 'logic/metrics.dart';
import 'logic/rewards.dart';
import 'services/backup.dart';
import 'services/reminders.dart';
import 'services/step_source.dart';

enum StepAccess { unknown, unavailable, denied, granted }

/// Everything the screens show, loaded once and kept in step with the database.
class AppState extends ChangeNotifier {
  AppState(this.db, this.source, this.reminders);

  final AppDatabase db;
  final StepSource source;
  final Reminders reminders;

  final history = StepHistory();
  List<WaterEntry> water = [];
  List<WeightEntry> weights = [];
  List<Workout> workouts = [];
  Map<String, String> _settings = {};

  StepAccess access = StepAccess.unknown;
  bool paused = false;
  bool batteryUnrestricted = true;

  StreamSubscription<void>? _live;
  Timer? _throttle;
  Future<void>? _syncing;

  // --- Settings -----------------------------------------------------------

  bool get onboarded => _settings['onboarded'] == '1';
  double get heightCm => double.tryParse(_settings['height_cm'] ?? '') ?? 170;
  double? get strideCm => double.tryParse(_settings['stride_cm'] ?? '');
  double get weightKg => weights.isEmpty ? 70 : weights.last.kg;
  int get waterGoal => int.tryParse(_settings['water_goal'] ?? '') ?? 2000;
  int get cupMl => int.tryParse(_settings['cup_ml'] ?? '') ?? 250;
  int get accent => int.tryParse(_settings['accent'] ?? '') ?? 0;
  bool get pureBlack => _settings['pure_black'] == '1';
  ThemeMode get themeMode =>
      ThemeMode.values.asNameMap()[_settings['theme']] ?? ThemeMode.system;
  bool get waterReminders => _settings['water_reminders'] == '1';

  /// Minutes after midnight for the daily walk reminder, or null when off.
  int? get walkReminder => int.tryParse(_settings['walk_reminder'] ?? '');
  Units get units => Units(imperial: _settings['imperial'] == '1');
  BodyMetrics get body =>
      BodyMetrics(heightCm: heightCm, weightKg: weightKg, strideCm: strideCm);
  String? get workoutDraft => _settings['workout_draft'];

  Journey? get journey {
    for (final j in Journey.all) {
      if (j.id == _settings['journey']) return j;
    }
    return null;
  }

  DateTime? get journeyStart {
    final s = _settings['journey_start'];
    return s == null ? null : parseDay(s);
  }

  double get journeyKm => journeyStart == null
      ? 0
      : body.distanceM(history.stepsSince(journeyStart!)) / 1000;

  Future<void> set(String key, String? value) async {
    if (value == null) {
      _settings.remove(key);
    } else {
      _settings[key] = value;
    }
    notifyListeners();
    await db.setSetting(key, value);
    if (const {'height_cm', 'stride_cm', 'imperial'}.contains(key)) {
      await _configure();
    }
    if (const {'water_reminders', 'walk_reminder'}.contains(key)) {
      await _schedule();
    }
  }

  /// Saved without rebuilding the screens; written every few seconds.
  Future<void> setWorkoutDraft(String? json) async {
    if (json == null) {
      _settings.remove('workout_draft');
    } else {
      _settings['workout_draft'] = json;
    }
    await db.setSetting('workout_draft', json);
  }

  // --- Lifecycle ----------------------------------------------------------

  Future<void> load() async {
    history.clear();
    _settings = await db.settings();
    history.goals.addAll(await db.goals());
    history.merge(await db.hours());
    water = await db.water();
    weights = await db.weights();
    workouts = await db.workouts();
    notifyListeners();
  }

  /// Checks permissions, starts counting and catches up on missed steps.
  Future<void> resume() async {
    if (!await source.available()) {
      access = StepAccess.unavailable;
    } else if (await source.hasPermission()) {
      access = StepAccess.granted;
      paused = await source.isPaused();
      batteryUnrestricted = await source.batteryUnrestricted();
      await source.start();
      await _configure();
      await sync();
      _live ??= source.changes.listen((_) => _onChange(), onError: (_) {});
    } else {
      access = StepAccess.denied;
    }
    notifyListeners();
    await _schedule();
  }

  Future<void> requestAccess() async {
    await source.requestPermission();
    await resume();
  }

  void _onChange() {
    _throttle ??= Timer(const Duration(seconds: 1), () {
      _throttle = null;
      unawaited(sync());
    });
  }

  /// Copies new hours from the sensor. Overlaps the last sync by an hour so an
  /// hour that was still running is completed.
  Future<void> sync() => _syncing ??= _sync().whenComplete(() {
    _syncing = null;
  });

  Future<void> _sync() async {
    final now = DateTime.now();
    final last = int.tryParse(_settings['last_sync'] ?? '');
    final from = last == null
        ? DateTime(2000)
        : hourOf(DateTime.fromMillisecondsSinceEpoch(last))
              .subtract(const Duration(hours: 1));
    final changed = history.merge(await source.hourly(from));
    if (changed.isEmpty) return;
    await db.putHours(changed);
    _settings['last_sync'] = '${now.millisecondsSinceEpoch}';
    await db.setSetting('last_sync', _settings['last_sync']);
    notifyListeners();
  }

  Future<void> _configure() async {
    if (access != StepAccess.granted) return;
    await source.configure(
      goal: history.goalOn(DateTime.now()),
      body: body,
      imperial: units.imperial,
    );
  }

  Future<void> _schedule() => reminders.schedule(
    walkAt: walkReminder,
    water: waterReminders,
    now: DateTime.now(),
  );

  Future<void> setPaused(bool v) async {
    await sync();
    await source.setPaused(v);
    paused = v;
    notifyListeners();
  }

  // --- Records ------------------------------------------------------------

  Future<void> setGoal(int goal) async {
    final today = dayOf(DateTime.now());
    history.goals[today] = goal;
    notifyListeners();
    await db.putGoal(today, goal);
    await _configure();
  }

  int waterOn(DateTime day) =>
      water.where((w) => dayOf(w.at) == dayOf(day)).fold(0, (a, w) => a + w.ml);

  int get waterGoalDays {
    final byDay = <DateTime, int>{};
    for (final w in water) {
      byDay.update(dayOf(w.at), (v) => v + w.ml, ifAbsent: () => w.ml);
    }
    return byDay.values.where((v) => v >= waterGoal).length;
  }

  Future<void> addWater(int ml) async {
    water.add(await db.addWater(DateTime.now(), ml));
    notifyListeners();
  }

  Future<void> removeWater(WaterEntry w) async {
    water.remove(w);
    notifyListeners();
    await db.deleteWater(w.id!);
  }

  Future<void> setWeight(DateTime day, double kg) async {
    await db.putWeight(day, kg);
    weights = await db.weights();
    notifyListeners();
    await _configure();
  }

  Future<void> removeWeight(WeightEntry w) async {
    await db.deleteWeight(w.day);
    weights = await db.weights();
    notifyListeners();
    await _configure();
  }

  Future<void> addWorkout(Workout w) async {
    await db.addWorkout(w);
    workouts = await db.workouts();
    notifyListeners();
  }

  Future<void> removeWorkout(Workout w) async {
    await db.deleteWorkout(w.id!);
    workouts = await db.workouts();
    notifyListeners();
  }

  List<Achievement> get awards => achievements(
    bestDaySteps: history.bestDay?.steps ?? 0,
    longestStreak: history.longestStreak(DateTime.now()),
    totalKm: body.distanceM(history.totalSteps) / 1000,
    workouts: workouts.length,
    waterGoalDays: waterGoalDays,
  );

  // --- Backup -------------------------------------------------------------

  Future<String> backup() => encodeBackup(db);

  Future<void> restore(String text) async {
    await db.restore(decodeBackup(text));
    await load();
    // Fetch everything again: the backup may be older than the sensor's data.
    _settings.remove('last_sync');
    await resume();
  }

  Future<void> deleteEverything() async {
    await source.reset();
    await db.wipe();
    await load();
    await reminders.cancelAll();
  }

  @override
  void dispose() {
    _live?.cancel();
    _throttle?.cancel();
    super.dispose();
  }
}

/// Makes [AppState] available to every screen and rebuilds them on change.
class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child})
    : super(notifier: state);

  static AppState of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;
}
