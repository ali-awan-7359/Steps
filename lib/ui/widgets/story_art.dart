import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:qr/qr.dart';

import '../../logic/story.dart';
import '../theme.dart';
import 'journey_scene.dart';
import 'medal.dart';
import 'step_dial.dart';

/// The designs a story can be told in.
enum StoryDesign {
  place,
  medal,
  tally,
  dial,
  bars,
  poster,
  photo;

  bool fits(Story s) => switch (this) {
    place => s.journey != null,
    medal => s.badge != null,
    tally => s.tally != null,
    dial => s.fraction != null,
    bars => s.bars.any((n) => n > 0),
    poster => s.badge == null && s.journey == null,
    photo => true,
  };

  static List<StoryDesign> of(Story s) => [
    for (final d in values)
      if (d.fits(s)) d,
  ];
}

/// The colours of a story: [pop] stands out from [ink] where the background
/// allows it, and [band] is the foot of the picture.
class Paper {
  const Paper(this.name, this.back, this.ink, this.pop, this.band, this.onBand);

  Paper.bright(Accent a)
    : this(a.name, a.color, onAccent, onAccent, onAccent, Colors.white);

  Paper.night(Accent a)
    : this(
        'Night',
        onAccent,
        const Color(0xFFF7F3EC),
        a.color,
        a.color,
        onAccent,
      );

  Paper.cream(Accent a)
    : this(
        'Paper',
        const Color(0xFFF4F1EA),
        onAccent,
        a.color,
        onAccent,
        const Color(0xFFF4F1EA),
      );

  final String name;
  final Color back, ink, pop, band, onBand;

  /// The user's own colour first.
  static List<Paper> all(Accent own) => [
    Paper.bright(own),
    Paper.night(own),
    Paper.cream(own),
    for (final a in accents)
      if (a != own) Paper.bright(a),
  ];
}

/// A picture for a social media story. It is laid out at 360 x 640, a third of
/// the size stories have, and keeps clear of the top, where apps put the name.
class StoryArt extends StatelessWidget {
  const StoryArt(
    this.story, {
    super.key,
    required this.design,
    required this.paper,
    this.photo,
  });

  static const size = Size(360, 640);
  static const _band = 118.0;

  final Story story;
  final StoryDesign design;
  final Paper paper;
  final ImageProvider? photo;

  TextStyle _text(double size, {Color? color, double height = 1.2}) =>
      TextStyle(
        fontFamily: 'Archivo',
        color: color ?? paper.ink,
        fontSize: size,
        height: height,
        fontWeight: FontWeight.w600,
      );

  TextStyle _wide(double size, {Color? color, double height = 1}) =>
      _text(size, color: color, height: height).copyWith(fontVariations: wide);

  @override
  Widget build(BuildContext context) => MediaQuery.withNoTextScaling(
    child: SizedBox.fromSize(
      size: size,
      child: ClipRect(
        child: Material(
          color: paper.back,
          child: Stack(
            children: [
              Positioned.fill(
                bottom: _band,
                child: switch (design) {
                  StoryDesign.place => _place(),
                  StoryDesign.medal => _medal(),
                  StoryDesign.tally => _tally(),
                  StoryDesign.dial => _dial(),
                  StoryDesign.bars => _bars(),
                  StoryDesign.poster => _poster(),
                  StoryDesign.photo => _photo(),
                },
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: _band,
                child: _foot(),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _foot() => ColoredBox(
    color: paper.band,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 20, 0),
      child: Row(
        children: [
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Steps', style: _wide(32, color: paper.onBand)),
                const SizedBox(height: 7),
                Text(
                  'The free step counter.\nNo ads, no account.',
                  style: _text(13, color: paper.onBand, height: 1.3),
                ),
              ],
            ),
          ),
          Container(
            width: 82,
            height: 82,
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
            ),
            child: const CustomPaint(painter: _QrPainter(storyLink)),
          ),
        ],
      ),
    ),
  );

  /// The line, the large part and the line below, from the left.
  Widget _head({double big = 92}) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(story.over, style: _text(22)),
      const SizedBox(height: 8),
      FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          story.big,
          style: _wide(big, color: paper.pop, height: .95),
        ),
      ),
      if (story.under.isNotEmpty) ...[
        const SizedBox(height: 4),
        Text(story.under, style: _wide(22, height: 1.15)),
      ],
    ],
  );

  Widget _stats() => Row(
    spacing: 14,
    children: [
      for (final (v, l) in story.stats)
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(height: 3, color: paper.ink),
              const SizedBox(height: 9),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(v, style: _wide(23)),
              ),
              const SizedBox(height: 3),
              Text(l, maxLines: 1, style: _text(13)),
            ],
          ),
        ),
    ],
  );

  Widget _dial() => Padding(
    padding: const EdgeInsets.fromLTRB(24, 74, 24, 20),
    child: Column(
      children: [
        Text(story.over, textAlign: TextAlign.center, style: _wide(28)),
        Expanded(
          child: OverflowBox(
            maxWidth: 360,
            maxHeight: 360,
            child: StepDial(
              steps: (story.fraction! * 1000).round(),
              goal: 1000,
              size: 352,
              color: paper.pop,
              track: paper.ink.withValues(alpha: .18),
              child: Column(
                children: [
                  Text(story.big, style: _wide(58)),
                  Text(story.under, style: _text(20)),
                ],
              ),
            ),
          ),
        ),
        _stats(),
      ],
    ),
  );

  /// The number in letters as large as the picture is wide.
  Widget _poster() {
    final parts = story.big.split(',');
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 76, 24, 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(story.over, style: _text(22)),
          Expanded(
            child: SizedBox(
              width: double.infinity,
              child: FittedBox(
                alignment: Alignment.centerLeft,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final (i, p) in parts.indexed)
                      Text(
                        i < parts.length - 1 ? '$p,' : p,
                        style: _wide(150, color: paper.pop, height: .95),
                      ),
                  ],
                ),
              ),
            ),
          ),
          Text(story.under, style: _wide(28, height: 1.15)),
          if (story.stats.isNotEmpty) ...[
            const SizedBox(height: 18),
            _stats(),
          ] else if (story.note.isNotEmpty)
            Text(story.note, style: _text(15)),
        ],
      ),
    );
  }

  /// Columns that stand on the foot of the picture, from edge to edge.
  Widget _bars() {
    final most = story.bars.reduce(math.max);
    final best = story.bars.indexOf(most);
    final few = story.labels.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 76, 24, 18),
          child: _head(),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: few ? 6 : 3,
              children: [
                for (final (i, n) in story.bars.indexed)
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        if (few)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 6),
                            child: Text(story.labels[i], style: _wide(15)),
                          ),
                        Flexible(
                          child: FractionallySizedBox(
                            heightFactor: math.max(.02, n / most),
                            widthFactor: 1,
                            alignment: Alignment.bottomCenter,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: i == best
                                    ? paper.pop
                                    : paper.ink.withValues(alpha: .28),
                                borderRadius: BorderRadius.vertical(
                                  top: Radius.circular(few ? 10 : 4),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _medal() => Padding(
    padding: const EdgeInsets.fromLTRB(24, 76, 24, 24),
    child: Column(
      children: [
        Text(story.over, textAlign: TextAlign.center, style: _text(22)),
        Expanded(
          child: Center(
            child: Emblem(
              story.badge!,
              size: 262,
              text: story.emblem,
              // On a bright picture the badge is dark, for contrast.
              fill: paper.pop == onAccent ? onAccent : null,
              ink: paper.pop == onAccent ? paper.back : onAccent,
            ),
          ),
        ),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(story.big, style: _wide(40)),
        ),
        const SizedBox(height: 8),
        Text(
          story.under,
          textAlign: TextAlign.center,
          style: _text(19, height: 1.3),
        ),
      ],
    ),
  );

  /// Days scratched on a wall, in fives.
  Widget _tally() => Padding(
    padding: const EdgeInsets.fromLTRB(24, 76, 24, 26),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _head(big: 120),
        const SizedBox(height: 22),
        Expanded(
          child: CustomPaint(painter: _TallyPainter(story.tally!, paper.ink)),
        ),
      ],
    ),
  );

  Widget _place() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(24, 76, 24, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(story.over, style: _text(22)),
            const SizedBox(height: 6),
            Text(
              story.big,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: _wide(
                story.big.length > 14 ? 34 : 46,
                color: paper.pop,
                height: 1.04,
              ),
            ),
          ],
        ),
      ),
      Expanded(
        child: LayoutBuilder(
          builder: (_, box) => OverflowBox(
            maxWidth: 400,
            child: JourneyScene(
              journey: story.journey!,
              doneKm: story.doneKm,
              height: box.maxHeight,
              live: false,
              sharp: true,
            ),
          ),
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(24, 4, 24, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(story.under, style: _wide(20, height: 1.2)),
            Text(story.note, style: _text(14)),
            const SizedBox(height: 8),
            // Their licences ask for this wherever the pictures are shown.
            Text(
              story.journey!.onMoon
                  ? 'Moon: NASA Scientific Visualization Studio'
                  : 'Sentinel-2 cloudless by EOX, CC BY 4.0, contains modified '
                        'Copernicus data 2016–17. Path © OpenStreetMap',
              style: _text(
                8.5,
                color: paper.ink.withValues(alpha: .7),
                height: 1.3,
              ),
            ),
          ],
        ),
      ),
    ],
  );

  /// The user's own picture, with the words on strips so that they can be read
  /// on top of anything.
  Widget _photo() {
    Widget strip(String text, TextStyle style, Color color) => Container(
      color: color,
      padding: const EdgeInsets.fromLTRB(14, 7, 14, 7),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(text, maxLines: 1, style: style),
      ),
    );
    return Stack(
      fit: StackFit.expand,
      children: [
        if (photo case final p?)
          Image(image: p, fit: BoxFit.cover, gaplessPlayback: true),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 76, 20, 22),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.end,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              strip(story.over, _text(20, color: paper.onBand), paper.band),
              strip(story.big, _wide(62, color: paper.pop), paper.back),
              if (story.under.isNotEmpty)
                strip(
                  story.under.split('\n').first,
                  _text(20, color: paper.onBand),
                  paper.band,
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _TallyPainter extends CustomPainter {
  const _TallyPainter(this.days, this.color);

  final int days;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final groups = (days / 5).ceil();
    // The number of columns that leaves the marks largest. A group is as wide
    // as it is high.
    var columns = 1, cell = 0.0;
    for (var c = 1; c <= groups; c++) {
      final fit = math.min(size.width / c, size.height / (groups / c).ceil());
      if (fit > cell) (columns, cell) = (c, fit);
    }
    final side = cell * .74;
    final pen = Paint()
      ..color = color
      ..strokeCap = StrokeCap.round
      ..strokeWidth = math.max(1.6, side * .09);
    for (var i = 0; i < days; i++) {
      final g = i ~/ 5, n = i % 5;
      canvas
        ..save()
        ..translate(g % columns * cell + side * .1, g ~/ columns * cell);
      // No two marks are quite alike, as if made by hand.
      final sway = side * .05 * math.sin(i * 2.4);
      if (n < 4) {
        final x = side * (.14 + .24 * n);
        canvas.drawLine(
          Offset(x + sway, side * .06),
          Offset(x - sway, side * .98),
          pen,
        );
      } else {
        canvas.drawLine(
          Offset(-side * .06, side * .8 + sway),
          Offset(side * 1.06, side * .24 - sway),
          pen,
        );
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_TallyPainter o) => o.days != days || o.color != color;
}

class _QrPainter extends CustomPainter {
  const _QrPainter(this.data);

  final String data;

  static final _codes = <String, QrImage>{};

  @override
  void paint(Canvas canvas, Size size) {
    final code = _codes[data] ??= QrImage(
      QrCode(payload: QrPayload.fromString(data)),
    );
    final n = code.moduleCount, unit = size.width / n;
    // One path without smoothed edges, so that no lines show between squares.
    final dark = Path();
    for (var y = 0; y < n; y++) {
      for (var x = 0; x < n; x++) {
        if (code.isDark(y, x)) {
          dark.addRect(Rect.fromLTWH(x * unit, y * unit, unit, unit));
        }
      }
    }
    canvas.drawPath(
      dark,
      Paint()
        ..color = onAccent
        ..isAntiAlias = false,
    );
  }

  @override
  bool shouldRepaint(_QrPainter o) => o.data != data;
}
