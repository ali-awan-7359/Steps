import '../data/models.dart';

/// Converts steps into distance and energy for one person.
class BodyMetrics {
  const BodyMetrics({
    required this.heightCm,
    required this.weightKg,
    this.strideCm,
  });

  final double heightCm;
  final double weightKg;

  /// Measured step length; when null it is estimated from height.
  final double? strideCm;

  double get strideM => (strideCm ?? heightCm * 0.414) / 100;

  double distanceM(int steps) => steps * strideM;

  double stepKcal(int steps) => kcal(WorkoutType.walk, distanceM(steps));

  double kcal(WorkoutType type, double metres) =>
      type.kcalPerKgKm * weightKg * metres / 1000;

  double get bmi => weightKg / ((heightCm / 100) * (heightCm / 100));
}

String bmiLabel(double bmi) => switch (bmi) {
  < 18.5 => 'Underweight',
  < 25 => 'Healthy',
  < 30 => 'Overweight',
  _ => 'Obese',
};

/// Formats values in metric or imperial units.
class Units {
  const Units({required this.imperial});

  final bool imperial;

  static const kmPerMile = 1.609344;
  static const kgPerLb = 0.45359237;

  String get distanceUnit => imperial ? 'mi' : 'km';
  String get weightUnit => imperial ? 'lb' : 'kg';

  double distance(double metres) => metres / 1000 / (imperial ? kmPerMile : 1);

  String distanceText(double metres, {int digits = 2}) =>
      '${distance(metres).toStringAsFixed(digits)} $distanceUnit';

  double weight(double kg) => imperial ? kg / kgPerLb : kg;
  double toKg(double v) => imperial ? v * kgPerLb : v;
  String weightText(double kg) =>
      '${weight(kg).toStringAsFixed(1)} $weightUnit';

  String elevationText(double m) =>
      imperial ? '${(m / 0.3048).round()} ft' : '${m.round()} m';

  /// Minutes per km or mile, or a dash when there is not enough distance yet.
  String paceText(int movingMs, double metres) {
    if (metres < 20 || movingMs <= 0) return '–';
    final s = (movingMs / 1000 / distance(metres)).round();
    if (s > 5999) return '–';
    return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')} /$distanceUnit';
  }

  String speedText(int movingMs, double metres) {
    if (movingMs <= 0) return '–';
    final v = distance(metres) / (movingMs / 3600000);
    return '${v.toStringAsFixed(1)} ${imperial ? 'mph' : 'km/h'}';
  }
}

String fmtInt(int n) {
  final s = n.abs().toString();
  final b = StringBuffer(n < 0 ? '-' : '');
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return b.toString();
}

String fmtCompact(num n) {
  if (n < 1000) return n.round().toString();
  if (n < 1000000) {
    final k = n / 1000;
    return '${k.toStringAsFixed(k < 10 && k != k.roundToDouble() ? 1 : 0)}k';
  }
  return '${(n / 1000000).toStringAsFixed(1)}M';
}

String fmtDuration(int ms) {
  final m = ms ~/ 60000;
  return m >= 60 ? '${m ~/ 60}h ${m % 60}m' : '${m}m';
}

String fmtStopwatch(int ms) {
  final s = ms ~/ 1000;
  String p(int v) => v.toString().padLeft(2, '0');
  return s >= 3600
      ? '${s ~/ 3600}:${p(s ~/ 60 % 60)}:${p(s % 60)}'
      : '${p(s ~/ 60)}:${p(s % 60)}';
}
