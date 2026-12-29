import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import 'common.dart';

/// Sinks a little while pressed. It only watches the touch, so the button or
/// card inside keeps working as usual.
class Bouncy extends StatefulWidget {
  const Bouncy({super.key, required this.child, this.scale = .96});

  final Widget child;
  final double scale;

  @override
  State<Bouncy> createState() => _BouncyState();
}

class _BouncyState extends State<Bouncy> {
  bool _down = false;

  void _set(bool v) {
    if (_down != v) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (_) => _set(true),
    onPointerUp: (_) => _set(false),
    onPointerCancel: (_) => _set(false),
    child: AnimatedScale(
      scale: _down && !MediaQuery.disableAnimationsOf(context)
          ? widget.scale
          : 1,
      duration: Duration(milliseconds: _down ? 90 : 320),
      curve: _down ? Curves.easeOut : Curves.elasticOut,
      child: widget.child,
    ),
  );
}

/// Slides and fades in once; later [order]s start a little later. In a list it
/// is kept when scrolled away, so nothing inside starts over on its return.
class Entrance extends StatefulWidget {
  const Entrance({
    super.key,
    this.order = 0,
    this.play = true,
    required this.child,
  });

  final int order;

  /// Whether to move at all; only looked at when first shown.
  final bool play;
  final Widget child;

  @override
  State<Entrance> createState() => _EntranceState();
}

class _EntranceState extends State<Entrance>
    with SingleTickerProviderStateMixin, AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  late final _run = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  );
  late final _curve = CurvedAnimation(parent: _run, curve: Curves.easeOutCubic);
  Timer? _wait;

  @override
  void initState() {
    super.initState();
    if (!widget.play) {
      _run.value = 1;
      return;
    }
    _wait = Timer(
      Duration(milliseconds: 45 * widget.order.clamp(0, 8)),
      _run.forward,
    );
  }

  @override
  void dispose() {
    _wait?.cancel();
    _curve.dispose();
    _run.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return MediaQuery.disableAnimationsOf(context)
        ? widget.child
        : FadeTransition(
            opacity: _curve,
            child: AnimatedBuilder(
              animation: _curve,
              builder: (_, child) => Transform.translate(
                offset: Offset(0, 28 * (1 - _curve.value)),
                child: child,
              ),
              child: widget.child,
            ),
          );
  }
}

/// Has to be held until it fills up, so it cannot be pressed by accident. With a
/// screen reader an ordinary double tap is enough.
class HoldButton extends StatefulWidget {
  const HoldButton({super.key, required this.label, required this.onDone});

  final String label;
  final VoidCallback onDone;

  @override
  State<HoldButton> createState() => _HoldButtonState();
}

class _HoldButtonState extends State<HoldButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _fill =
      AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 900),
        reverseDuration: const Duration(milliseconds: 250),
      )..addStatusListener((s) {
        if (s != AnimationStatus.completed) return;
        HapticFeedback.heavyImpact();
        _fill.reset();
        widget.onDone();
      });

  @override
  void dispose() {
    _fill.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    final c = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      label: widget.label,
      onTap: widget.onDone,
      excludeSemantics: true,
      child: Listener(
        onPointerDown: (_) {
          HapticFeedback.selectionClick();
          _fill.forward();
        },
        onPointerUp: (_) => _fill.reverse(),
        onPointerCancel: (_) => _fill.reverse(),
        child: AnimatedBuilder(
          animation: _fill,
          builder: (_, _) => ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: Container(
              height: 54,
              color: c.surfaceContainerHighest,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  FractionallySizedBox(
                    alignment: Alignment.centerLeft,
                    widthFactor: _fill.value,
                    child: DecoratedBox(
                      decoration: BoxDecoration(color: look.accent.color),
                    ),
                  ),
                  Center(
                    child: Text(
                      _fill.value > 0 ? 'Keep holding' : 'Hold to finish',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: _fill.value > .5 ? onAccent : c.onSurface,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Counts 3, 2, 1 over the whole screen. False when the user backs out.
Future<bool> countdown(BuildContext context) async =>
    await Navigator.push<bool>(
      context,
      PageRouteBuilder(
        opaque: false,
        transitionDuration: const Duration(milliseconds: 200),
        pageBuilder: (_, _, _) => const _Countdown(),
        transitionsBuilder: (_, a, _, child) =>
            FadeTransition(opacity: a, child: child),
      ),
    ) ??
    false;

class _Countdown extends StatefulWidget {
  const _Countdown();

  @override
  State<_Countdown> createState() => _CountdownState();
}

class _CountdownState extends State<_Countdown> {
  int _left = 3;
  late final Timer _tick;

  @override
  void initState() {
    super.initState();
    HapticFeedback.mediumImpact();
    _tick = Timer.periodic(const Duration(milliseconds: 800), (_) {
      if (_left == 1) {
        HapticFeedback.heavyImpact();
        _tick.cancel();
        Navigator.pop(context, true);
        return;
      }
      HapticFeedback.mediumImpact();
      setState(() => _left--);
    });
  }

  @override
  void dispose() {
    _tick.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Container(
      decoration: BoxDecoration(color: Look.of(context).accent.color),
      alignment: Alignment.center,
      child: SafeArea(
        child: Column(
          children: [
            const Spacer(),
            TweenAnimationBuilder(
              key: ValueKey(_left),
              tween: Tween<double>(begin: 1.6, end: 1),
              duration: const Duration(milliseconds: 450),
              curve: Curves.easeOutBack,
              builder: (_, v, child) => Transform.scale(scale: v, child: child),
              child: Text(
                '$_left',
                style: const TextStyle(
                  color: onAccent,
                  fontSize: 200,
                  height: 1,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const Text(
              'Get ready',
              style: TextStyle(
                color: onAccent,
                fontSize: 24,
                fontWeight: FontWeight.w600,
              ),
            ),
            const Spacer(),
            TextButton(
              style: TextButton.styleFrom(foregroundColor: onAccent),
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel', style: TextStyle(fontSize: 18)),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    ),
  );
}

/// The bottom bar: a solid pill that slides to the chosen tab.
class GlideBar extends StatelessWidget {
  const GlideBar({
    super.key,
    required this.items,
    required this.index,
    required this.onTap,
  });

  final List<(IconData, String)> items;
  final int index;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    final c = Theme.of(context).colorScheme;
    final time = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 380);
    return SafeArea(
      top: false,
      child: Container(
        height: 70,
        margin: const EdgeInsets.fromLTRB(14, 6, 14, 10),
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: c.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(28),
          border: Border.all(color: look.line),
        ),
        child: Stack(
          children: [
            AnimatedAlign(
              duration: time,
              curve: Curves.easeOutBack,
              alignment: Alignment(-1 + 2 * index / (items.length - 1), 0),
              child: FractionallySizedBox(
                widthFactor: 1 / items.length,
                heightFactor: 1,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: look.accent.color,
                    borderRadius: BorderRadius.circular(22),
                  ),
                ),
              ),
            ),
            Row(
              children: [
                for (final (i, (icon, label)) in items.indexed)
                  Expanded(
                    child: Semantics(
                      button: true,
                      selected: i == index,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          if (i != index) HapticFeedback.selectionClick();
                          onTap(i);
                        },
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            AnimatedScale(
                              duration: time,
                              curve: Curves.easeOutBack,
                              scale: i == index ? 1.12 : 1,
                              child: Icon(
                                icon,
                                size: 24,
                                color: i == index
                                    ? onAccent
                                    : c.onSurfaceVariant,
                              ),
                            ),
                            FittedBox(
                              child: Text(
                                label,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: i == index
                                      ? onAccent
                                      : c.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// A scrolling scale: drag it under the pointer, and it clicks at every mark.
class Ruler extends StatefulWidget {
  const Ruler({
    super.key,
    required this.value,
    required this.min,
    required this.max,
    required this.step,
    required this.format,
    required this.onChanged,
    this.major = 10,
    this.markLabel,
  });

  final double value, min, max, step;

  /// The big text above the scale.
  final String Function(double) format;
  final ValueChanged<double> onChanged;

  /// A long, labelled mark every this many steps.
  final int major;
  final String Function(double)? markLabel;

  @override
  State<Ruler> createState() => _RulerState();
}

class _RulerState extends State<Ruler> {
  static const _gap = 13.0;
  late int _index = _indexOf(widget.value);
  late final _scroll = ScrollController(initialScrollOffset: _index * _gap);

  int get _count => ((widget.max - widget.min) / widget.step).round();
  int _indexOf(double v) =>
      ((v - widget.min) / widget.step).round().clamp(0, _count);
  double _valueOf(int i) => widget.min + i * widget.step;

  @override
  void didUpdateWidget(Ruler old) {
    super.didUpdateWidget(old);
    final i = _indexOf(widget.value);
    // The value was changed from outside, or the units were switched.
    if (i != _index || old.min != widget.min || old.step != widget.step) {
      _index = i;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) _scroll.jumpTo(i * _gap);
      });
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  bool _onScroll(ScrollNotification n) {
    if (n is! ScrollUpdateNotification) return false;
    final i = (n.metrics.pixels / _gap).round().clamp(0, _count);
    if (i != _index) {
      setState(() => _index = i);
      HapticFeedback.selectionClick();
      widget.onChanged(_valueOf(i));
    }
    return false;
  }

  void _nudge(int by) => _scroll.animateTo(
    (_index + by).clamp(0, _count) * _gap,
    duration: const Duration(milliseconds: 160),
    curve: Curves.easeOut,
  );

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final look = Look.of(context);
    Widget button(IconData icon, String tip, int by) => Bouncy(
      scale: .85,
      child: IconButton.filledTonal(
        tooltip: tip,
        iconSize: 28,
        onPressed: () => _nudge(by),
        icon: Icon(icon),
      ),
    );
    return Semantics(
      value: widget.format(_valueOf(_index)),
      increasedValue: widget.format(_valueOf((_index + 1).clamp(0, _count))),
      decreasedValue: widget.format(_valueOf((_index - 1).clamp(0, _count))),
      onIncrease: () => _nudge(1),
      onDecrease: () => _nudge(-1),
      excludeSemantics: true,
      child: Column(
        children: [
          Row(
            children: [
              button(Icons.remove, 'Less', -1),
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    widget.format(_valueOf(_index)),
                    style: const TextStyle(
                      fontSize: 48,
                      fontWeight: FontWeight.w800,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ),
              button(Icons.add, 'More', 1),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 92,
            child: LayoutBuilder(
              builder: (_, box) => ShaderMask(
                shaderCallback: (r) => const LinearGradient(
                  colors: [
                    Color(0x00FFFFFF),
                    Colors.white,
                    Colors.white,
                    Color(0x00FFFFFF),
                  ],
                  stops: [0, .22, .78, 1],
                ).createShader(r),
                child: Stack(
                  alignment: Alignment.topCenter,
                  children: [
                    NotificationListener<ScrollNotification>(
                      onNotification: _onScroll,
                      child: ListView.builder(
                        controller: _scroll,
                        scrollDirection: Axis.horizontal,
                        physics: const _SnapPhysics(_gap),
                        itemExtent: _gap,
                        itemCount: _count + 1,
                        padding: EdgeInsets.symmetric(
                          horizontal: (box.maxWidth - _gap) / 2,
                        ),
                        itemBuilder: (_, i) => _Mark(
                          long: i % widget.major == 0,
                          label: i % widget.major == 0
                              ? (widget.markLabel ??
                                    (v) => v.round().toString())(_valueOf(i))
                              : null,
                          color: c.onSurfaceVariant,
                        ),
                      ),
                    ),
                    IgnorePointer(
                      child: Container(
                        width: 6,
                        height: 58,
                        decoration: BoxDecoration(
                          color: look.accent.color,
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Mark extends StatelessWidget {
  const _Mark({required this.long, required this.label, required this.color});

  final bool long;
  final String? label;
  final Color color;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Container(
        width: 2.5,
        height: long ? 44 : 24,
        decoration: BoxDecoration(
          color: color.withValues(alpha: long ? .9 : .4),
          borderRadius: BorderRadius.circular(2),
        ),
      ),
      if (label != null) ...[
        const SizedBox(height: 18),
        SizedBox(
          height: 24,
          child: OverflowBox(
            maxWidth: 90,
            child: Text(
              label!,
              maxLines: 1,
              textScaler: TextScaler.noScaling,
              style: TextStyle(color: color, fontSize: 14),
            ),
          ),
        ),
      ],
    ],
  );
}

/// Lets go of the scale exactly on a mark.
class _SnapPhysics extends ScrollPhysics {
  const _SnapPhysics(this.gap, {super.parent});

  final double gap;

  @override
  _SnapPhysics applyTo(ScrollPhysics? ancestor) =>
      _SnapPhysics(gap, parent: buildParent(ancestor));

  @override
  Simulation? createBallisticSimulation(
    ScrollMetrics position,
    double velocity,
  ) {
    if (position.outOfRange) {
      return super.createBallisticSimulation(position, velocity);
    }
    final free = super.createBallisticSimulation(position, velocity);
    final end = free?.x(double.infinity) ?? position.pixels;
    final target = ((end.isFinite ? end : position.pixels) / gap).round() * gap;
    final to = target.clamp(position.minScrollExtent, position.maxScrollExtent);
    final tolerance = toleranceFor(position);
    if ((to - position.pixels).abs() < tolerance.distance) return null;
    return ScrollSpringSimulation(
      spring,
      position.pixels,
      to,
      velocity,
      tolerance: tolerance,
    );
  }

  @override
  bool get allowImplicitScrolling => false;
}

/// Asks for a value with a [Ruler] in a sheet; null when dismissed.
Future<double?> pickValue(
  BuildContext context, {
  required String title,
  required double value,
  required double min,
  required double max,
  required double step,
  required String Function(double) format,
  int major = 10,
  String Function(double)? markLabel,
  String? help,
  (String, double)? suggestion,
}) => showModalBottomSheet<double>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (_) => _PickerSheet(
    title: title,
    value: value.clamp(min, max),
    help: help,
    suggestion: suggestion,
    ruler: (v, change) => Ruler(
      value: v,
      min: min,
      max: max,
      step: step,
      format: format,
      major: major,
      markLabel: markLabel,
      onChanged: change,
    ),
  ),
);

class _PickerSheet extends StatefulWidget {
  const _PickerSheet({
    required this.title,
    required this.value,
    required this.help,
    required this.suggestion,
    required this.ruler,
  });

  final String title;
  final double value;
  final String? help;
  final (String, double)? suggestion;
  final Widget Function(double, ValueChanged<double>) ruler;

  @override
  State<_PickerSheet> createState() => _PickerSheetState();
}

class _PickerSheetState extends State<_PickerSheet> {
  late double _value = widget.value;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 16,
        children: [
          Text(
            widget.title,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
          ),
          widget.ruler(_value, (v) => setState(() => _value = v)),
          if (widget.suggestion case (final label, final v))
            Center(
              child: ActionChip(
                avatar: const Icon(Icons.auto_awesome, color: Hue.fast),
                label: Text(label),
                onPressed: () => setState(() => _value = v),
              ),
            ),
          if (widget.help != null) Note(widget.help!),
          MainButton(
            label: 'Save',
            onPressed: () => Navigator.pop(context, _value),
          ),
        ],
      ),
    ),
  );
}
