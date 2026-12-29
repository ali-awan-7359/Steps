import 'dart:math' as math;

import 'metrics.dart';

enum Activity {
  sitting('Mostly sitting', 'Desk, car or sofa most of the day', 4.0),
  light('Lightly active', 'Some walking on most days', 5.0),
  active('Active', 'On my feet a lot, or regular exercise', 6.5),
  veryActive('Very active', 'Hard exercise or physical work', 8.0);

  const Activity(this.label, this.detail, this.km);

  final String label;
  final String detail;

  /// A daily distance that is a fair target from this starting point.
  final double km;
}

/// A first goal, with the reasoning to show beside it.
class GoalAdvice {
  const GoalAdvice(this.steps, this.km, this.kcal, this.gentle);

  final int steps;
  final double km;
  final int kcal;

  /// Eased by 10% because of a BMI outside the usual range.
  final bool gentle;
}

/// Height decides how many steps the target distance takes, weight what it
/// burns. This is a sensible starting point, not medical advice; the goal
/// suggestions on the Today screen take over once there is real data.
GoalAdvice recommendGoal(BodyMetrics body, Activity activity) {
  final gentle = body.bmi >= 30 || body.bmi < 18.5;
  final metres = activity.km * 1000 * (gentle ? .9 : 1);
  final steps = ((metres / body.strideM / 500).round() * 500).clamp(
    4000,
    13000,
  );
  return GoalAdvice(
    steps,
    body.distanceM(steps) / 1000,
    body.stepKcal(steps).round(),
    gentle,
  );
}

/// Minutes of walking for [steps], at about 105 steps a minute.
int walkingMinutes(int steps) => math.max(1, (steps / 105).round());
