import 'package:material_ui/material_ui.dart';

import '../theme.dart';

const moodNames = ['Awful', 'Low', 'Okay', 'Good', 'Great'];
const _colors = [
  Hue.sleep,
  Hue.distance,
  Hue.time,
  Hue.fast,
  Color(0xFFFF8F5A),
];

/// A small flat face for a mood from 1 (awful) to 5 (great).
class MoodFace extends StatelessWidget {
  const MoodFace(this.mood, {super.key, this.size = 48, this.faded = false});

  final int mood;
  final double size;

  /// Another face was chosen.
  final bool faded;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final time = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 300);
    return TweenAnimationBuilder(
      tween: ColorTween(
        end: faded
            ? c.surfaceContainerHighest
            : _colors[(mood - 1).clamp(0, 4)],
      ),
      duration: time,
      builder: (_, color, _) => CustomPaint(
        size: Size.square(size),
        painter: _FacePainter(
          (mood - 3) / 2,
          color!,
          faded ? c.onSurfaceVariant : onAccent,
        ),
      ),
    );
  }
}

class _FacePainter extends CustomPainter {
  _FacePainter(this.smile, this.color, this.ink);

  /// From -1 to 1.
  final double smile;
  final Color color, ink;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    canvas.drawCircle(Offset(s / 2, s / 2), s / 2, Paint()..color = color);
    final pen = Paint()
      ..color = ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * .075
      ..strokeCap = StrokeCap.round;
    for (final x in [.33, .67]) {
      if (smile.abs() == 1) {
        // Laughing or tired eyes.
        final up = smile * s * .07;
        canvas.drawPath(
          Path()
            ..moveTo(s * (x - .08), s * .42)
            ..quadraticBezierTo(
              s * x,
              s * .42 - 2 * up,
              s * (x + .08),
              s * .42,
            ),
          pen,
        );
      } else {
        canvas.drawCircle(
          Offset(s * x, s * .41),
          s * .055,
          Paint()..color = ink,
        );
      }
    }
    final y = .66 - .05 * smile, bend = .24 * smile;
    final mouth = Path()
      ..moveTo(s * .31, s * y)
      ..quadraticBezierTo(s / 2, s * (y + bend), s * .69, s * y);
    if (smile == 1) {
      canvas.drawPath(mouth..close(), Paint()..color = ink);
    }
    canvas.drawPath(mouth, pen);
  }

  @override
  bool shouldRepaint(_FacePainter o) =>
      o.smile != smile || o.color != color || o.ink != ink;
}
