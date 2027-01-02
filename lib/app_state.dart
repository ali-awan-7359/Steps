import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'data/database.dart';
import 'data/models.dart';
import 'logic/coach.dart';
import 'logic/dates.dart';
import 'logic/history.dart';
import 'logic/import_steps.dart';
import 'logic/journeys.dart';
import 'logic/metrics.dart';
import 'logic/plans.dart';
import 'logic/quests.dart';
import 'logic/recap.dart';
import 'logic/recommend.dart';
import 'logic/win.dart';
import 'logic/rewards.dart';
import 'services/backup.dart';
import 'services/cloud_backup.dart';
import 'services/health_link.dart';
import 'services/reminders.dart';
import 'services/step_source.dart';
import 'ui/theme.dart';

enum StepAccess { unknown, unavailable, denied, granted }

/// Everything the screens show, loaded once and kept in step with the database.
class AppState extends ChangeNotifier {
  AppState(
    this.db,
    this.source,
    this.reminders,
    this.health, [
    CloudBackup? cloud,
  ]) : cloud = cloud ?? CloudBackup();

  final AppDatabase db;
  final StepSource source;
  final Reminders reminders;
  final HealthLink health;
  final CloudBackup cloud;

  final history = StepHistory();
  List<WaterEntry> water = [];
  List<WeightEntry> weights = [];
  List<Workout> workouts = [];
  List<LogEntry> logs = [];
  Map<(String, String), int> _quests = {};

  /// Set when something worth celebrating happens; the home screen shows it.
  final celebration = ValueNotifier<Win?>(null);
  Map<String, String> _settings = {};

  StepAccess access = StepAccess.unknown;
  bool paused = false;
  bool batteryUnrestricted = true;

  StreamSubscription<void>? _live;
  Timer? _throttle;
  Future<void>? _syncing;
  DateTime _healthAt = DateTime(2000);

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
      ThemeMode.values.asNameMap()[_settings['theme']] ?? ThemeMode.dark;
  bool get waterReminders => _settings['water_reminders'] == '1';

  /// Minutes after midnight for the daily walk reminder, or null when off.
  int? get walkReminder => int.tryParse(_settings['walk_reminder'] ?? '');
  bool get skipRides => _settings['skip_rides'] != '0';
  bool get nudges => _settings['nudges'] != '0';
  bool get weeklyRecap => _settings['weekly_recap'] != '0';

  /// The week whose recap is waiting to be opened.
  DateTime? get newRecap {
    final start = Recap.due(history, DateTime.now());
    return start == null || _settings['recap_seen'] == dayKey(start)
        ? null
        : start;
  }

  Future<void> recapSeen(DateTime start) => set('recap_seen', dayKey(start));

  Units get units => Units(imperial: _settings['imperial'] == '1');
  BodyMetrics get body =>
      BodyMetrics(heightCm: heightCm, weightKg: weightKg, strideCm: strideCm);
  String? get workoutDraft => _settings['workout_draft'];

  Activity? get activity => Activity.values.asNameMap()[_settings['activity']];
  GoalAdvice get goalAdvice => recommendGoal(body, activity ?? Activity.light);

  bool get healthLinked => _settings['health'] == '1';
  String? get skippedUpdate => _settings['skipped_update'];

  /// The version that was last announced in a sheet.
  String? get announcedUpdate => _settings['announced_update'];

  // --- Training plan --------------------------------------------------------

  TrainingPlan? get plan => TrainingPlan.byId(_settings['plan']);
  int get planDone => int.tryParse(_settings['plan_done'] ?? '') ?? 0;
  SessionPlan? get nextSession => plan?.sessions.elementAtOrNull(planDone);

  Future<void> startPlan(TrainingPlan? p) async {
    await set('plan_done', null);
    await set('plan', p?.id);
  }

  Future<void> finishSession(SessionPlan session) async {
    if (!identical(session, nextSession)) return;
    await set('plan_done', '${planDone + 1}');
    celebration.value = nextSession == null
        ? Win(
            'You finished ${plan!.name}',
            detail: 'All ${plan!.sessions.length} sessions done.',
            big: true,
          )
        : Win('${session.name} done', detail: 'Next: ${nextSession!.name}');
  }

  // --- Levels and quests ----------------------------------------------------

  Level get level => Level.of(
    experience(
      steps: history.totalSteps,
      goalDays: history.goalDays,
      workouts: workouts.length,
      questXp: _quests.values.fold(0, (a, b) => a + b),
    ),
  );

  int get questsFinished => _quests.length;

  bool questDone(Quest q) =>
      _quests.containsKey((dayKey(DateTime.now()), q.id));

  DayFacts get facts {
    final now = DateTime.now(), today = dayOf(now);
    final day = history.day(now);
    return DayFacts(
      hours: history.hoursOf(now),
      goal: history.goalOn(now),
      activeMin: day.activeMs ~/ 60000,
      yesterday: history.day(addDays(now, -1)).steps,
      waterFraction: waterOn(now) / waterGoal,
      workouts: workouts.where((w) => dayOf(w.start) == today).length,
      moodLogged: logs.any(
        (l) => l.kind == LogKind.mood && dayOf(l.at) == today,
      ),
    );
  }

  /// Rewards what was finished today. Finished quests stay finished.
  Future<void> _reward() async {
    if (!onboarded) return;
    final today = dayKey(DateTime.now());
    final f = facts;
    final wins = <Win>[], xp = <String>[];
    for (final q in Quest.forDay(dayOf(DateTime.now()))) {
      if (questDone(q) || q.progress(f) < 1) continue;
      _quests[(today, q.id)] = q.xp;
      await db.putQuest(today, q.id, q.xp);
      wins.add(Win(q.title, detail: 'Quest done, +${q.xp} XP'));
      xp.add('${q.title}, +${q.xp} XP');
    }
    if (f.steps >= f.goal && _settings['celebrated'] != today) {
      _settings['celebrated'] = today;
      await db.setSetting('celebrated', today);
      final days = history.currentStreak(DateTime.now());
      wins.insert(
        0,
        Win(
          'Goal reached',
          number: f.steps,
          detail: [
            if (days > 1) '$days days in a row',
            // Quests finished along with it would go unseen otherwise.
            ...xp,
          ].join('\n'),
          big: true,
        ),
      );
    }
    if (journey case final j?) {
      if (journeyKm >= j.km && !finishedJourneys.contains(j.id)) {
        final all = [...finishedJourneys, j.id].join(',');
        _settings['journeys_done'] = all;
        await db.setSetting('journeys_done', all);
      }
      final reached = j.stops.where((s) => s.km > 0 && s.km <= journeyKm);
      final mark = '${j.id}:${reached.length}';
      final seen = _settings['journey_seen'];
      if (seen != mark) {
        _settings['journey_seen'] = mark;
        await db.setSetting('journey_seen', mark);
        // Silent the first time, when the journey was already under way.
        if (reached.isNotEmpty && seen != null && seen.startsWith('${j.id}:')) {
          wins.add(
            Win(
              reached.last.name,
              detail: 'You got there on foot: ${j.name}',
              big: true,
              arrival: true,
            ),
          );
        }
      }
    }
    await _newBadges(wins);
    if (wins.isEmpty) return;
    celebration.value = wins.where((w) => w.big).firstOrNull ?? wins.first;
    notifyListeners();
  }

  /// Adds badges earned since the last look to [wins].
  Future<void> _newBadges(List<Win> wins) async {
    final earned = awards.where((a) => a.done).toList();
    final before = _settings['badges_seen'];
    final seen = {...?before?.split('|')};
    final fresh = [
      for (final a in earned)
        if (!seen.contains(a.title)) a,
    ];
    if (fresh.isEmpty && before != null) return;
    final all = {...seen, for (final a in fresh) a.title}.join('|');
    _settings['badges_seen'] = all;
    await db.setSetting('badges_seen', all);
    // Silent the first time, when there may be many from before.
    if (fresh.isEmpty || before == null) return;
    final i = wins.indexWhere((w) => w.big);
    if (i < 0) {
      final others = fresh.length - 1;
      wins.add(
        Win(
          fresh.last.title,
          detail: [
            'New badge: ${fresh.last.detail}',
            if (others > 0) 'and $others more',
          ].join('\n'),
          big: true,
          badge: fresh.last,
        ),
      );
      return;
    }
    final w = wins[i];
    wins[i] = Win(
      w.title,
      number: w.number,
      detail: [
        if (w.detail case final d? when d.isNotEmpty) d,
        for (final a in fresh.reversed.take(2)) 'New badge: ${a.title}',
      ].join('\n'),
      big: true,
      arrival: w.arrival,
    );
  }

  // --- Journey --------------------------------------------------------------

  Journey? get journey => Journey.byId(_settings['journey']);

  /// The ids of journeys walked to the end.
  Set<String> get finishedJourneys => {
    for (final id in (_settings['journeys_done'] ?? '').split(','))
      if (id.isNotEmpty) id,
  };

  /// Whether the user knows how to add the link on Instagram.
  bool get storyHintSeen => _settings['story_hint'] == '1';

  /// Kilometres on an ordinary day, from the last four weeks.
  double get usualKm {
    final now = DateTime.now();
    final days = history
        .range(addDays(now, -28), dayOf(now))
        .where((d) => d.steps > 0)
        .toList();
    final steps = days.isEmpty
        ? history.goalOn(now)
        : days.fold(0, (a, d) => a + d.steps) / days.length;
    return math.max(.5, body.distanceM(steps.round()) / 1000);
  }

  DateTime? get journeyStart {
    final s = _settings['journey_start'];
    return s == null ? null : parseDay(s);
  }

  double get journeyKm => journeyStart == null
      ? 0
      : body.distanceM(history.stepsSince(journeyStart!)) / 1000;

  /// True once, from a week after the first start until the user has answered.
  bool askSupport(DateTime now) {
    final since = int.tryParse(_settings['first_start'] ?? '');
    return onboarded &&
        since != null &&
        _settings['support_asked'] != '1' &&
        now.difference(DateTime.fromMillisecondsSinceEpoch(since)).inDays >= 7;
  }

  Future<void> supportAsked() => set('support_asked', '1');

  Future<void> set(String key, String? value) async {
    if (value == null) {
      _settings.remove(key);
    } else {
      _settings[key] = value;
    }
    notifyListeners();
    await db.setSetting(key, value);
    if (const {
      'height_cm',
      'stride_cm',
      'imperial',
      'accent',
      'cup_ml',
      'skip_rides',
      'nudges',
      'journey',
      'journey_start',
    }.contains(key)) {
      await _configure();
    }
    if (const {
      'water_reminders',
      'walk_reminder',
      'weekly_recap',
    }.contains(key)) {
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
    (await db.edits()).forEach(history.setEdit);
    water = await db.water();
    weights = await db.weights();
    workouts = await db.workouts();
    logs = await db.logs();
    _quests = await db.quests();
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
    await _reward();
    await _schedule();
    final now = DateTime.now();
    if (_settings['first_start'] == null) {
      await set('first_start', '${now.millisecondsSinceEpoch}');
    }
    if (now.difference(_healthAt).inMinutes >= 30) {
      await syncHealth();
    }
    if (onboarded &&
        cloudPlace != null &&
        now.difference(cloudAt ?? DateTime(2000)).inHours >= 20) {
      await backUpToCloud();
    }
  }

  Future<void> requestAccess() async {
    await source.requestPermission();
    await resume();
  }

  /// A page is moving. New steps wait until it rests, as redrawing the page
  /// takes longer than one frame of a smooth scroll.
  bool scrolling = false;

  void _onChange() {
    _throttle ??= Timer(const Duration(seconds: 1), () {
      _throttle = null;
      if (scrolling) return _onChange();
      unawaited(sync());
    });
  }

  /// Copies new hours from the sensor. Overlaps the last sync by an hour so an
  /// hour that was still running is completed.
  Future<void> sync() => _syncing ??= _sync().whenComplete(() {
    _syncing = null;
  });

  /// Stores water added from the notification.
  Future<void> _takeWater() async {
    final taps = await source.pendingWater();
    if (taps.isEmpty) return;
    // Already stored if the app was closed before it could say so.
    final known = {for (final w in water) w.at.millisecondsSinceEpoch};
    final fresh = [
      for (final t in taps)
        if (!known.contains(t.at.millisecondsSinceEpoch)) t,
    ];
    for (final t in fresh) {
      water.add(await db.addWater(t.at, t.ml));
    }
    await source.clearWater(taps.last.at);
    notifyListeners();
    await _configure();
    await _reward();
    final today = dayOf(DateTime.now());
    for (final t in fresh) {
      if (dayOf(t.at) == today) {
        await _share(() => health.write(waterMl: t.ml));
      }
    }
  }

  Future<void> _sync() async {
    await _takeWater();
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
    await _reward();
  }

  Future<void> _configure() async {
    if (access != StepAccess.granted) return;
    final now = DateTime.now();
    await source.configure(
      goal: history.goalOn(now),
      body: body,
      imperial: units.imperial,
      accent: accentOf(accent).color.toARGB32(),
      waterMl: waterOn(now),
      cupMl: cupMl,
      edits: [
        for (var h = 0; h < 24; h++)
          history.editAt(DateTime(now.year, now.month, now.day, h)),
      ],
      skipRides: skipRides,
      nudgeAt: nudges ? nudgeTimes(history, now) : null,
      streak: history.currentStreak(now),
      journey: journeyStart == null ? '' : journey?.name ?? '',
      stops: [
        for (final s in journey?.stops ?? const <Stop>[])
          (s.km, s.name, s.height),
      ],
      journeySteps: journeyStart == null
          ? 0
          : history.stepsSince(journeyStart!) - history.day(now).steps,
    );
  }

  Future<void> _schedule() => reminders.schedule(
    walkAt: walkReminder,
    water: waterReminders,
    recap: weeklyRecap,
    now: DateTime.now(),
  );

  /// Counts today's steps that were taken for the shaking of a ride.
  Future<void> countRides() async {
    final today = dayOf(DateTime.now());
    await source.countSkipped(today);
    final changed = history.merge(await source.hourly(today));
    await db.putHours(changed);
    notifyListeners();
    await _reward();
  }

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

  /// Changes the steps of one hour. What the phone counted is kept as well.
  Future<void> adjustSteps(DateTime hour, int by) async {
    // Never store more taken away than was counted: it would swallow new steps.
    final edit = history.editAt(hour) + by;
    await _putEdit(hour, math.max(edit, -history.countedAt(hour)));
  }

  Future<void> undoEdit(DateTime hour) => _putEdit(hour, 0);

  Future<void> _putEdit(DateTime hour, int by) async {
    history.setEdit(hour, by);
    notifyListeners();
    await db.putEdit(hour, by);
    await _configure();
    await _reward();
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
    await _configure();
    await _reward();
    await _share(() => health.write(waterMl: ml));
  }

  Future<void> removeWater(WaterEntry w) async {
    water.remove(w);
    notifyListeners();
    await db.deleteWater(w.id!);
    await _configure();
  }

  Future<void> setWeight(DateTime day, double kg) async {
    await db.putWeight(day, kg);
    weights = await db.weights();
    notifyListeners();
    await _configure();
    await _share(() => health.write(weightKg: kg));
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
    await _reward();
    await _share(() => health.write(workout: w));
  }

  // --- Wellbeing ------------------------------------------------------------

  List<LogEntry> logsOf(LogKind k) => [
    for (final l in logs)
      if (l.kind == k) l,
  ];

  LogEntry? get activeFast {
    for (final l in logs) {
      if (l.kind == LogKind.fast && l.end == null) return l;
    }
    return null;
  }

  Future<void> putLog(LogEntry e) async {
    await db.putLog(e);
    logs = await db.logs();
    notifyListeners();
    await _reward();
  }

  Future<void> removeLog(LogEntry e) async {
    await db.deleteLog(e.id!);
    logs = await db.logs();
    notifyListeners();
  }

  // --- Health Connect -------------------------------------------------------

  /// Other health apps are a bonus: a failure there must not disturb this app.
  Future<void> _share(Future<void> Function() work) async {
    if (!healthLinked) return;
    try {
      await work();
    } on Exception catch (e) {
      debugPrint('Health Connect: $e');
    }
  }

  Future<bool> linkHealth() async {
    if (!await health.connect()) return false;
    await set('health', '1');
    await syncHealth();
    return true;
  }

  /// Fills in the time before this app was counting, then shares its own steps.
  Future<void> syncHealth() => _share(() async {
    final now = _healthAt = DateTime.now();
    final own = access == StepAccess.granted
        ? [for (final h in await source.hourly(DateTime(2000))) h.walked]
        : const <HourStat>[];
    var first = hourOf(now);
    for (final h in own) {
      if (h.hour.isBefore(first)) first = h.hour;
    }
    // Older history is large, so it is fetched once.
    final deep =
        _settings['health_history'] != '1' && await health.hasHistory();
    final data = await health.read(
      from: deep
          ? DateTime(now.year - 5, now.month, now.day)
          : addDays(now, -29),
      stepsBefore: first,
    );
    final changed = history.merge(data.steps);
    if (changed.isNotEmpty) await db.putHours(changed);
    final known = {for (final w in weights) w.day};
    for (final w in data.weights) {
      if (!known.contains(dayOf(w.day))) await db.putWeight(dayOf(w.day), w.kg);
    }
    final nights = logsOf(LogKind.sleep);
    for (final s in data.sleep) {
      final overlaps = nights.any(
        (n) => n.at.isBefore(s.end!) && s.at.isBefore(n.end!),
      );
      if (overlaps) continue;
      nights.add(s);
      await db.putLog(s);
    }
    if (deep) await set('health_history', '1');
    weights = await db.weights();
    logs = await db.logs();
    notifyListeners();
    final since = int.tryParse(_settings['health_sync'] ?? '') ?? 0;
    await health.write(
      steps: [
        for (final h in own)
          if (h.hour.millisecondsSinceEpoch >= since) h,
      ],
    );
    final next = '${hourOf(now).millisecondsSinceEpoch}';
    _settings['health_sync'] = next;
    await db.setSetting('health_sync', next);
  });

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
    quests: questsFinished,
    level: level.number,
  );

  // --- Backup -------------------------------------------------------------

  Future<String> backup() => encodeBackup(db);

  static const _cloudKeys = [
    'cloud_uri', 'cloud_place', 'cloud_at', 'cloud_failed', //
  ];

  String? get cloudPlace => _settings['cloud_place'];
  bool get cloudFailed => _settings['cloud_failed'] == '1';
  DateTime? get cloudAt {
    final ms = int.tryParse(_settings['cloud_at'] ?? '');
    return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
  }

  /// Asks where to keep the backup and makes the first one.
  Future<bool> linkCloud() async {
    try {
      final file = await cloud.choose('steps-backup.json');
      if (file == null) return false;
      await set('cloud_uri', file.uri);
      await set('cloud_place', file.place);
    } on Exception catch (e) {
      debugPrint('Backup: $e');
      await set('cloud_failed', '1');
      return true;
    }
    await backUpToCloud();
    return true;
  }

  Future<void> backUpToCloud() async {
    final uri = _settings['cloud_uri'];
    if (uri == null) return;
    try {
      await cloud.write(uri, await backup());
      await set('cloud_at', '${DateTime.now().millisecondsSinceEpoch}');
      await set('cloud_failed', null);
    } on Exception catch (e) {
      debugPrint('Backup: $e');
      await set('cloud_failed', '1');
    }
  }

  Future<void> unlinkCloud() async {
    final uri = _settings['cloud_uri'];
    for (final k in _cloudKeys) {
      await set(k, null);
    }
    if (uri != null) await cloud.forget(uri);
  }

  /// Adds daily totals from another app. Returns how many steps were new.
  Future<int> importDays(Map<DateTime, int> days) async {
    await sync();
    final before = history.totalSteps;
    final changed = history.merge(hoursToAdd(history, days, DateTime.now()));
    if (changed.isNotEmpty) await db.putHours(changed);
    notifyListeners();
    return history.totalSteps - before;
  }

  Future<void> restore(String text) async {
    // The place for backups belongs to this phone, not to the backup.
    final place = {for (final k in _cloudKeys) k: _settings[k]};
    await db.restore(decodeBackup(text));
    for (final MapEntry(:key, :value) in place.entries) {
      await db.setSetting(key, value);
    }
    await load();
    // Fetch everything again: the backup may be older than the sensor's data.
    _settings.remove('last_sync');
    await resume();
  }

  Future<void> deleteEverything() async {
    await source.reset();
    await db.wipe();
    await load();
    await _configure();
    await reminders.cancelAll();
  }

  @override
  void dispose() {
    _live?.cancel();
    _throttle?.cancel();
    celebration.dispose();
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
