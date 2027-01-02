import 'rewards.dart';

/// Something worth celebrating.
class Win {
  const Win(
    this.title, {
    this.detail,
    this.number,
    this.big = false,
    this.badge,
    this.arrival = false,
  });

  final String title;
  final String? detail;

  /// Counted up in large digits.
  final int? number;

  /// Fills the screen; others show in a small capsule at the top.
  final bool big;

  /// The badge that was earned.
  final Achievement? badge;

  /// Whether a stop on the journey was reached.
  final bool arrival;
}
