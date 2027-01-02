import 'journeys.dart';
import 'rewards.dart';

/// Where the pictures lead: the page people download the app from.
const storyLink = 'https://ali-awan-7359.github.io/Steps';

/// What one shared picture tells. The parts that are set decide which designs
/// can show it.
class Story {
  const Story({
    required this.name,
    required this.over,
    required this.big,
    required this.under,
    required this.words,
    this.note = '',
    this.stats = const [],
    this.fraction,
    this.bars = const [],
    this.labels = const [],
    this.tally,
    this.badge,
    this.emblem,
    this.journey,
    this.doneKm = 0,
  });

  /// Names the picture file.
  final String name;

  /// The headline, in this order: a line, the large part, a line below it.
  final String over, big, under;

  /// Small print, such as the date.
  final String note;

  /// Said along with the picture where an app allows text.
  final String words;

  /// Up to three values with what they mean.
  final List<(String, String)> stats;

  /// How much of the goal is reached.
  final double? fraction;

  /// Steps by hour or by day, with a letter for each or none at all.
  final List<int> bars;
  final List<String> labels;

  /// Days to draw as tally marks.
  final int? tally;

  final BadgeKind? badge;

  /// Shown in the middle of the badge in place of its icon.
  final String? emblem;

  final Journey? journey;
  final double doneKm;

  String get caption => '$words\n$storyLink';
}
