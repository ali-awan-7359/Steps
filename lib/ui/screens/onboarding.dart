import 'package:material_ui/material_ui.dart';

import '../../app_state.dart';
import '../../logic/dates.dart';
import '../../logic/metrics.dart';
import '../theme.dart';
import '../widgets/common.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  double _height = 170;
  double _weight = 70;
  double _goal = 8000;
  bool _imperial = false;
  bool _busy = false;

  Future<void> _done() async {
    setState(() => _busy = true);
    final app = AppScope.of(context);
    await app.set('height_cm', '$_height');
    await app.set('imperial', _imperial ? '1' : null);
    await app.setWeight(dayOf(DateTime.now()), _weight);
    await app.setGoal(_goal.round());
    await app.source.requestPermission();
    await app.set('onboarded', '1');
    await app.resume();
  }

  @override
  Widget build(BuildContext context) {
    final units = Units(imperial: _imperial);
    final inches = (_height / 2.54).round();
    return Scaffold(
      body: SafeArea(
        child: PageList(
          children: [
            Container(
              padding: const EdgeInsets.all(26),
              decoration: BoxDecoration(
                gradient: Look.of(context).gradient,
                borderRadius: BorderRadius.circular(28),
              ),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.directions_walk, size: 52, color: onAccent),
                  SizedBox(height: 12),
                  Text(
                    'Every step counts',
                    style: TextStyle(
                      color: onAccent,
                      fontSize: 32,
                      height: 1.1,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
            const Note(
              'Your height and weight are used to work out distance and '
              'calories. They stay on this phone.',
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Use miles and pounds'),
              value: _imperial,
              onChanged: (v) => setState(() => _imperial = v),
            ),
            _slider(
              'Height',
              _imperial
                  ? '${inches ~/ 12} ft ${inches % 12} in'
                  : '${_height.round()} cm',
              _height,
              120,
              220,
              100,
              (v) => _height = v,
            ),
            _slider(
              'Weight',
              units.weightText(_weight),
              _weight,
              30,
              200,
              340,
              (v) => _weight = v,
            ),
            _slider(
              'Daily goal',
              '${fmtInt(_goal.round())} steps',
              _goal,
              2000,
              25000,
              46,
              (v) => _goal = v,
            ),
            const Note(
              'Next, your phone will ask to share your physical activity. '
              'Without it, steps cannot be counted.',
            ),
            GradientButton(
              onPressed: _busy ? null : _done,
              label: 'Start counting',
            ),
          ],
        ),
      ),
    );
  }

  Widget _slider(
    String label,
    String value,
    double v,
    double min,
    double max,
    int divisions,
    void Function(double) set,
  ) => Panel(
    title: label,
    trailing: Text(
      value,
      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
    ),
    child: Slider(
      value: v,
      min: min,
      max: max,
      divisions: divisions,
      label: value,
      semanticFormatterCallback: (_) => value,
      onChanged: (x) => setState(() => set(x)),
    ),
  );
}
