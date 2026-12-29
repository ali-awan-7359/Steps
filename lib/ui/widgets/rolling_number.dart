import 'package:material_ui/material_ui.dart';

/// A number whose digits roll to a new value, like an odometer. It starts out
/// still.
class RollingNumber extends StatelessWidget {
  const RollingNumber(this.text, {super.key, required this.style});

  /// The number as shown, such as "8,432". Other characters stay still.
  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    final full = DefaultTextStyle.of(context).style
        .merge(style)
        .copyWith(fontFeatures: const [FontFeature.tabularFigures()]);
    final cell = TextPainter(
      text: TextSpan(text: '0', style: full),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final size = cell.size;
    cell.dispose();
    return Semantics(
      label: text,
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Counted from the right, so the ones stay the ones as it grows.
          for (var i = 0; i < text.length; i++)
            if (int.tryParse(text[i]) case final d?)
              _Digit(
                d,
                key: ValueKey(text.length - i),
                style: full,
                size: size,
                still: still,
              )
            else
              Text(text[i], key: ValueKey(text.length - i), style: full),
        ],
      ),
    );
  }
}

class _Digit extends StatefulWidget {
  const _Digit(
    this.digit, {
    super.key,
    required this.style,
    required this.size,
    required this.still,
  });

  final int digit;
  final TextStyle style;
  final Size size;
  final bool still;

  @override
  State<_Digit> createState() => _DigitState();
}

class _DigitState extends State<_Digit> {
  /// Keeps growing or shrinking, so 9 to 0 rolls on instead of all the way back.
  late int _turn = widget.digit;

  @override
  void didUpdateWidget(_Digit old) {
    super.didUpdateWidget(old);
    _turn += (widget.digit - _turn + 5) % 10 - 5;
  }

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder(
    tween: Tween<double>(end: _turn.toDouble()),
    duration: Duration(milliseconds: widget.still ? 0 : 900),
    curve: Curves.easeOutCubic,
    builder: (_, v, _) {
      final low = v.floor();
      return ClipRect(
        child: SizedBox.fromSize(
          size: widget.size,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              for (final n in [low, if (v > low) low + 1])
                Positioned(
                  top: (n - v) * widget.size.height,
                  width: widget.size.width,
                  child: Text(
                    '${n % 10}',
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    style: widget.style,
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );
}
