import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'app_state.dart';
import 'logic/recap.dart';
import 'data/database.dart';
import 'services/health_link.dart';
import 'services/reminders.dart';
import 'services/step_source.dart';
import 'services/updater.dart';
import 'services/workout_tracker.dart';
import 'ui/screens/wellbeing.dart';
import 'ui/screens/onboarding.dart';
import 'ui/screens/recap.dart';
import 'ui/screens/reports.dart';
import 'ui/screens/share_card.dart';
import 'ui/screens/today.dart';
import 'ui/screens/workouts.dart';
import 'ui/screens/you.dart';
import 'ui/theme.dart';
import 'ui/widgets/celebrate.dart';
import 'ui/widgets/common.dart';
import 'ui/widgets/touch.dart';
import 'ui/widgets/update_card.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final reminders = Reminders();
  await reminders.init();
  final app = AppState(
    await AppDatabase.open(),
    StepSource(),
    reminders,
    HealthLink(),
  );
  await app.load();
  runApp(StepsApp(app: app, tracker: WorkoutTracker(app), updater: Updater()));
}

class StepsApp extends StatelessWidget {
  const StepsApp({
    super.key,
    required this.app,
    required this.tracker,
    required this.updater,
  });

  final AppState app;
  final WorkoutTracker tracker;
  final Updater updater;

  @override
  Widget build(BuildContext context) => AppScope(
    state: app,
    child: Builder(
      builder: (context) {
        final app = AppScope.of(context);
        return MaterialApp(
          title: 'Steps',
          debugShowCheckedModeBanner: false,
          scrollBehavior: const FirmScroll(),
          theme: buildTheme(app.accent, Brightness.light),
          darkTheme: buildTheme(
            app.accent,
            Brightness.dark,
            black: app.pureBlack,
          ),
          themeMode: app.themeMode,
          home: app.onboarded
              ? HomeShell(tracker: tracker, updater: updater)
              : const OnboardingScreen(),
        );
      },
    ),
  );
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key, required this.tracker, required this.updater});

  final WorkoutTracker tracker;
  final Updater updater;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tab = 0;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    final app = widget.tracker.app;
    _lifecycle = AppLifecycleListener(
      onResume: () {
        unawaited(app.resume());
        unawaited(widget.updater.checkAgain());
        _announceUpdate();
      },
    );
    widget.updater.addListener(_announceUpdate);
    unawaited(_begin(app));
    app.reminders.opened.addListener(_fromNotification);
    WidgetsBinding.instance.addPostFrameCallback((_) => _fromNotification());
  }

  void _fromNotification() {
    final app = widget.tracker.app;
    if (!mounted || app.reminders.opened.value != Reminders.recap) return;
    app.reminders.opened.value = null;
    final start = Recap.due(app.history, DateTime.now());
    if (start != null) openRecap(context, start);
  }

  /// Shows a new version once. After that its card waits on the Today screen.
  void _announceUpdate() {
    final updater = widget.updater, app = widget.tracker.app;
    final version = updater.release?.version;
    if (updater.stage != UpdateStage.available ||
        version == null ||
        version == app.announcedUpdate ||
        // Not on top of something else, nor in the middle of a workout.
        !mounted ||
        ModalRoute.of(context)?.isCurrent != true ||
        app.celebration.value != null ||
        widget.tracker.status != TrackerStatus.idle) {
      return;
    }
    unawaited(app.set('announced_update', version));
    unawaited(updater.told(version));
    unawaited(showUpdate(context, updater));
  }

  void _open(int tab) => setState(() {
    _tab = tab;
    // The page that was left may not have said that it stopped.
    widget.tracker.app.scrolling = false;
  });

  Future<void> _begin(AppState app) async {
    unawaited(widget.updater.check());
    await app.resume();
    if (await widget.tracker.recoverDraft() && mounted) {
      toast(context, 'Your unfinished workout was saved.');
    }
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    widget.updater.removeListener(_announceUpdate);
    widget.tracker.app.reminders.opened.removeListener(_fromNotification);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Celebrate(
    win: widget.tracker.app.celebration,
    onShare: () => Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => const ShareScreen()),
    ),
    child: Scaffold(
      // Pages scroll on under the floating bar.
      extendBody: true,
      body: NotificationListener<ScrollNotification>(
        onNotification: (n) {
          if (n is ScrollStartNotification) widget.tracker.app.scrolling = true;
          if (n is ScrollEndNotification) widget.tracker.app.scrolling = false;
          return false;
        },
        child: switch (_tab) {
          0 => TodayScreen(updater: widget.updater, onTrain: () => _open(2)),
          1 => const ReportsScreen(),
          2 => WorkoutsScreen(tracker: widget.tracker),
          3 => const WellbeingScreen(),
          _ => YouScreen(tracker: widget.tracker, updater: widget.updater),
        },
      ),
      bottomNavigationBar: GlideBar(
        index: _tab,
        onTap: (i) {
          if (i != _tab) return _open(i);
          // Tapping the open tab again returns to its top.
          final list = PrimaryScrollController.maybeOf(context);
          if (list != null && list.hasClients) {
            list.animateTo(
              0,
              duration: const Duration(milliseconds: 450),
              curve: Curves.easeOutCubic,
            );
          }
        },
        items: const [
          (Icons.directions_walk, 'Today'),
          (Icons.bar_chart, 'Reports'),
          (Icons.fitness_center, 'Train'),
          (Icons.favorite, 'Wellbeing'),
          (Icons.person, 'You'),
        ],
      ),
    ),
  );
}
