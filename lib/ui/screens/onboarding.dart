import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_state.dart';
import '../../logic/dates.dart';
import '../../logic/metrics.dart';
import '../../logic/recommend.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/progress_ring.dart';
import '../widgets/restore.dart';
import '../widgets/touch.dart';

/// Setup, one question per page, ending in a recommended goal. Also used to
/// repeat the setup later, when [onDone] closes it.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key, this.onDone});

  final VoidCallback? onDone;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  static const _last = 4;
  int _page = 0;
  bool _forward = true;
  bool _busy = false;
  bool _loaded = false;

  double _height = 170;
  double _weight = 70;
  bool _imperial = false;
  Activity _activity = Activity.light;

  /// Null until the user moves away from the recommendation.
  int? _ownGoal;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_loaded) return;
    _loaded = true;
    final app = AppScope.of(context);
    _height = app.heightCm;
    _weight = app.weightKg;
    _imperial = app.units.imperial;
    _activity = app.activity ?? _activity;
  }

  GoalAdvice get _advice => recommendGoal(
    BodyMetrics(heightCm: _height, weightKg: _weight),
    _activity,
  );

  void _go(int to) {
    HapticFeedback.lightImpact();
    setState(() {
      _forward = to > _page;
      _page = to;
    });
  }

  Future<void> _done() async {
    setState(() => _busy = true);
    HapticFeedback.mediumImpact();
    final app = AppScope.of(context);
    await app.set('height_cm', '$_height');
    await app.set('imperial', _imperial ? '1' : null);
    await app.set('activity', _activity.name);
    if (app.weights.isEmpty || (app.weightKg - _weight).abs() > .05) {
      await app.setWeight(dayOf(DateTime.now()), _weight);
    }
    await app.setGoal(_ownGoal ?? _advice.steps);
    await app.source.requestPermission();
    await app.set('onboarded', '1');
    await app.resume();
    widget.onDone?.call();
  }

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    return PopScope(
      canPop: _page == 0,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _go(_page - 1);
      },
      child: Scaffold(
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 8, 24, 0),
                child: Row(
                  children: [
                    SizedBox(
                      width: 48,
                      height: 48,
                      child: _page == 0 && widget.onDone == null
                          ? null
                          : IconButton(
                              tooltip: 'Back',
                              icon: const Icon(Icons.arrow_back),
                              onPressed: () => _page == 0
                                  ? Navigator.pop(context)
                                  : _go(_page - 1),
                            ),
                    ),
                    Expanded(
                      child: TweenAnimationBuilder(
                        tween: Tween<double>(end: (_page + 1) / (_last + 1)),
                        duration: Duration(milliseconds: still ? 0 : 400),
                        curve: Curves.easeOutCubic,
                        builder: (_, v, _) => ProgressBar(v),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: AnimatedSwitcher(
                  duration: Duration(milliseconds: still ? 0 : 350),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  transitionBuilder: (child, a) {
                    final entering = child.key == ValueKey(_page);
                    final side = entering == _forward ? .35 : -.35;
                    return FadeTransition(
                      opacity: a,
                      child: SlideTransition(
                        position: Tween(
                          begin: Offset(side, 0),
                          end: Offset.zero,
                        ).animate(a),
                        child: child,
                      ),
                    );
                  },
                  child: LayoutBuilder(
                    key: ValueKey(_page),
                    builder: (_, box) => SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(minHeight: box.maxHeight),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          spacing: 20,
                          children: switch (_page) {
                            0 => _welcome(),
                            1 => _askHeight(),
                            2 => _askWeight(),
                            3 => _askActivity(),
                            _ => _goal(),
                          },
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
                child: SizedBox(
                  width: double.infinity,
                  child: MainButton(
                    label: switch (_page) {
                      0 => 'Let’s go',
                      _last =>
                        widget.onDone == null ? 'Start counting' : 'Save goal',
                      _ => 'Next',
                    },
                    onPressed: _busy
                        ? null
                        : _page == _last
                        ? _done
                        : () => _go(_page + 1),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _title(String text, String detail) => Column(
    spacing: 8,
    children: [
      Text(
        text,
        textAlign: TextAlign.center,
        style: const TextStyle(
          fontSize: 32,
          height: 1.1,
          fontWeight: FontWeight.w800,
        ),
      ),
      Text(
        detail,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 16,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    ],
  );

  List<Widget> _welcome() => [
    Center(
      child: ProgressRing(
        fraction: .78,
        size: 220,
        child: Icon(
          Icons.directions_walk,
          size: 90,
          color: Look.of(context).accent.color,
        ),
      ),
    ),
    _title(
      'Every step counts',
      'Three quick questions, and you get a goal that fits you. Your answers '
          'stay on this phone.',
    ),
    if (widget.onDone == null)
      TextButton(
        onPressed: () => restoreBackup(context, AppScope.of(context)),
        child: const Text('I have a backup'),
      ),
  ];

  Widget _units(String metric, String imperial) => Center(
    child: SegmentedButton<bool>(
      showSelectedIcon: false,
      segments: [
        ButtonSegment(value: false, label: Text(metric)),
        ButtonSegment(value: true, label: Text(imperial)),
      ],
      selected: {_imperial},
      onSelectionChanged: (s) => setState(() => _imperial = s.first),
    ),
  );

  List<Widget> _askHeight() => [
    _title('How tall are you?', 'Taller people cover more ground per step.'),
    SizedBox(
      height: 170,
      child: Align(
        alignment: Alignment.bottomCenter,
        // The figure grows and shrinks with the number.
        child: Icon(
          Icons.accessibility_new,
          size: 90 + (_height - 120) * .8,
          color: Look.of(context).accent.color,
        ),
      ),
    ),
    _units('cm', 'ft, in'),
    HeightRuler(
      cm: _height,
      imperial: _imperial,
      onChanged: (v) => setState(() => _height = v),
    ),
  ];

  List<Widget> _askWeight() => [
    _title('What do you weigh?', 'Used to work out the calories you burn.'),
    Icon(Icons.monitor_weight, size: 110, color: Look.of(context).accent.color),
    _units('kg', 'lb'),
    WeightRuler(
      kg: _weight,
      imperial: _imperial,
      onChanged: (v) => setState(() => _weight = v),
    ),
  ];

  List<Widget> _askActivity() => [
    _title('How active are you now?', 'Be honest, it makes a better goal.'),
    for (final (i, a) in Activity.values.indexed)
      ChoiceCard(
        icon: const [
          Icons.weekend,
          Icons.directions_walk,
          Icons.directions_run,
          Icons.bolt,
        ][i],
        title: a.label,
        detail: a.detail,
        selected: _activity == a,
        onTap: () => setState(() {
          _activity = a;
          _ownGoal = null;
        }),
      ),
  ];

  List<Widget> _goal() {
    final advice = _advice;
    final goal = _ownGoal ?? advice.steps;
    final body = BodyMetrics(heightCm: _height, weightKg: _weight);
    final units = Units(imperial: _imperial);
    return [
      _title(
        _ownGoal == null ? 'Recommended for you' : 'Your goal',
        advice.gentle
            ? 'A gentle start for your body. You can raise it as you go.'
            : 'Based on your height, weight and how active you are.',
      ),
      Ruler(
        value: goal.toDouble(),
        min: 2000,
        max: 25000,
        step: 250,
        major: 8,
        markLabel: (v) => fmtCompact(v),
        format: (v) => fmtInt(v.round()),
        onChanged: (v) => setState(
          () => _ownGoal = v.round() == advice.steps ? null : v.round(),
        ),
      ),
      if (_ownGoal != null)
        Center(
          child: ActionChip(
            avatar: const Icon(Icons.auto_awesome, color: Hue.fast),
            label: Text('Back to ${fmtInt(advice.steps)}'),
            onPressed: () => setState(() => _ownGoal = null),
          ),
        ),
      TileGrid([
        MetricTile(
          Icons.place,
          Hue.distance,
          units.distance(body.distanceM(goal)).toStringAsFixed(1),
          '${units.distanceUnit} a day',
        ),
        MetricTile(
          Icons.local_fire_department,
          Hue.energy,
          '${body.stepKcal(goal).round()}',
          'kcal a day',
        ),
        MetricTile(
          Icons.timer,
          Hue.time,
          fmtDuration(walkingMinutes(goal) * 60000),
          'of walking',
        ),
      ]),
      Note(
        widget.onDone == null
            ? 'Everyday steps count too. Next, your phone asks to share your '
                  'physical activity; without it, steps cannot be counted. This '
                  'goal is a starting point, not medical advice.'
            : 'Everyday steps count too. This goal is a starting point, not '
                  'medical advice.',
      ),
    ];
  }
}

class HeightRuler extends StatelessWidget {
  const HeightRuler({
    super.key,
    required this.cm,
    required this.imperial,
    required this.onChanged,
  });

  final double cm;
  final bool imperial;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) => imperial
      ? Ruler(
          value: cm / 2.54,
          min: 40,
          max: 96,
          step: 1,
          major: 12 ~/ 2,
          format: feet,
          markLabel: feet,
          onChanged: (v) => onChanged(v * 2.54),
        )
      : Ruler(
          value: cm,
          min: 100,
          max: 240,
          step: 1,
          format: (v) => '${v.round()} cm',
          onChanged: onChanged,
        );

  static String feet(double inches) =>
      '${inches.round() ~/ 12}′ ${inches.round() % 12}″';
}

class WeightRuler extends StatelessWidget {
  const WeightRuler({
    super.key,
    required this.kg,
    required this.imperial,
    required this.onChanged,
  });

  final double kg;
  final bool imperial;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) => imperial
      ? Ruler(
          value: kg / Units.kgPerLb,
          min: 50,
          max: 600,
          step: 1,
          format: (v) => '${v.round()} lb',
          onChanged: (v) => onChanged(v * Units.kgPerLb),
        )
      : Ruler(
          value: kg,
          min: 25,
          max: 275,
          step: .5,
          format: (v) => '${v.toStringAsFixed(1)} kg',
          onChanged: onChanged,
        );
}

/// A large option that lights up when it is chosen.
class ChoiceCard extends StatelessWidget {
  const ChoiceCard({
    super.key,
    required this.icon,
    required this.title,
    required this.detail,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String detail;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    final c = Theme.of(context).colorScheme;
    final ink = selected ? onAccent : c.onSurface;
    return Semantics(
      button: true,
      selected: selected,
      child: Bouncy(
        child: GestureDetector(
          onTap: () {
            HapticFeedback.selectionClick();
            onTap();
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              border: Border.all(
                color: selected ? Colors.transparent : look.line,
              ),
              color: selected ? look.accent.color : c.surfaceContainerLow,
            ),
            child: Row(
              spacing: 16,
              children: [
                Icon(icon, size: 32, color: ink),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: ink,
                        ),
                      ),
                      Text(
                        detail,
                        style: TextStyle(
                          color: selected ? onAccent : c.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                if (selected) const Icon(Icons.check_circle, color: onAccent),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
