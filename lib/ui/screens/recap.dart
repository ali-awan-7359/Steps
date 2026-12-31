import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_state.dart';
import '../../logic/dates.dart';
import '../../logic/metrics.dart';
import '../../logic/recap.dart';
import '../theme.dart';
import 'share_card.dart';

void openRecap(BuildContext context, DateTime start) => Navigator.push(
  context,
  MaterialPageRoute<void>(
    fullscreenDialog: true,
    builder: (_) => RecapScreen(start),
  ),
);

/// A week told in full-screen cards. Tap or swipe to go on; every card can be
/// shared as a picture.
class RecapScreen extends StatefulWidget {
  const RecapScreen(this.start, {super.key});

  /// The Monday it begins with.
  final DateTime start;

  @override
  State<RecapScreen> createState() => _RecapScreenState();
}

class _RecapScreenState extends State<RecapScreen> {
  final _pages = PageController();
  final _keys = List.generate(5, (_) => GlobalKey());
  int _at = 0;
  bool _seen = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_seen) return;
    _seen = true;
    final app = AppScope.of(context);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (app.newRecap == widget.start) app.recapSeen(widget.start);
    });
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _go(int by) {
    final to = _at + by;
    if (to < 0) return;
    if (to >= _keys.length) return Navigator.pop(context);
    HapticFeedback.selectionClick();
    if (MediaQuery.disableAnimationsOf(context)) return _pages.jumpToPage(to);
    _pages.animateToPage(
      to,
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final now = DateTime.now();
    final r = Recap(app.history, widget.start, now);
    final km = app.body.distanceM(r.total) / 1000;
    final streak = app.history.streak(now);
    final running = daysBetween(widget.start, now) < 14;
    final end = addDays(widget.start, 6);
    final title =
        '${widget.start.day} ${monthNames[widget.start.month - 1].substring(0, 3)}'
        ' – ${end.day} ${monthNames[end.month - 1].substring(0, 3)}';
    final change = r.change;
    final j = app.journey, js = app.journeyStart;
    final journeyKm = j == null || js == null
        ? 0.0
        : app.body.distanceM(
                r.days
                    .where((d) => !d.day.isBefore(js))
                    .fold(0, (a, d) => a + d.steps),
              ) /
              1000;
    final cards = [
      _Card(
        color: Look.of(context).accent.color,
        week: title,
        over: 'You walked',
        big: fmtInt(r.total),
        under: 'steps',
        detail: change == null
            ? null
            : change == 0
            ? 'The same as the week before'
            : '${change.abs()}% ${change > 0 ? 'more' : 'less'} than the week '
                  'before',
      ),
      _Card(
        color: Hue.fast,
        week: title,
        over: 'Your best day was',
        big: weekdayNames[r.best.day.weekday - 1],
        under: '${fmtInt(r.best.steps)} steps',
        child: _Bars(r),
      ),
      _Card(
        color: Hue.distance,
        week: title,
        over: 'That adds up to',
        big: app.units.distance(km * 1000).toStringAsFixed(1),
        under: app.units.imperial ? 'miles' : 'kilometres',
        detail: [
          asFarAs(km),
          if (journeyKm > 0)
            '${app.units.distanceText(journeyKm * 1000, digits: 1)} further on '
                '${j!.name}',
        ].join('\n'),
      ),
      _Card(
        color: Hue.time,
        week: title,
        over: 'Goal reached on',
        big: '${r.goalDays}',
        under: r.goalDays == 1 ? 'day out of 7' : 'days out of 7',
        detail: [
          if (running && streak.days > 1)
            'You are on a ${streak.days}-day streak',
          if (r.rested.contains(true)) 'A rest day kept it going',
        ].join('\n'),
        child: _Dots(r),
      ),
      _Card(
        color: Look.of(context).accent.color,
        week: title,
        over: 'My week in steps',
        big: fmtInt(r.total),
        under: 'steps',
        child: Column(
          spacing: 26,
          children: [
            _Bars(r),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final (v, l) in [
                  (
                    app.units.distance(km * 1000).toStringAsFixed(1),
                    app.units.distanceUnit,
                  ),
                  (fmtDuration(r.activeMs), 'active'),
                  ('${r.goalDays} / 7', 'goals'),
                ])
                  Expanded(
                    child: Column(
                      children: [
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            v,
                            style: const TextStyle(
                              color: onAccent,
                              fontSize: 24,
                              fontVariations: wide,
                            ),
                          ),
                        ),
                        Text(l, style: const TextStyle(color: onAccent)),
                      ],
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    ];
    return Scaffold(
      backgroundColor: cards[_at].color,
      body: AnnotatedRegion(
        value: SystemUiOverlayStyle.dark,
        child: Stack(
          children: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapUp: (d) => _go(
                d.globalPosition.dx < MediaQuery.sizeOf(context).width / 3
                    ? -1
                    : 1,
              ),
              child: PageView(
                controller: _pages,
                onPageChanged: (i) => setState(() => _at = i),
                children: [
                  for (final (i, c) in cards.indexed)
                    RepaintBoundary(key: _keys[i], child: c),
                ],
              ),
            ),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 8, 16),
                child: Column(
                  children: [
                    Semantics(
                      label: 'Card ${_at + 1} of ${cards.length}',
                      child: Row(
                        spacing: 6,
                        children: [
                          for (var i = 0; i < cards.length; i++)
                            Expanded(
                              child: Container(
                                height: 4,
                                decoration: BoxDecoration(
                                  color: onAccent.withValues(
                                    alpha: i <= _at ? 1 : .25,
                                  ),
                                  borderRadius: BorderRadius.circular(2),
                                ),
                              ),
                            ),
                          IconButton(
                            tooltip: 'Close',
                            color: onAccent,
                            icon: const Icon(Icons.close),
                            onPressed: () => Navigator.pop(context),
                          ),
                        ],
                      ),
                    ),
                    const Spacer(),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: onAccent,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(160, 52),
                      ),
                      onPressed: () => sharePicture(
                        _keys[_at],
                        'steps-week-${dayKey(widget.start)}.png',
                      ),
                      icon: const Icon(Icons.ios_share),
                      label: const Text('Share this card'),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({
    required this.color,
    required this.week,
    required this.over,
    required this.big,
    required this.under,
    this.detail,
    this.child,
  });

  final Color color;
  final String week, over, big, under;
  final String? detail;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    TextStyle ink(double size, [FontWeight w = FontWeight.w600]) =>
        TextStyle(color: onAccent, fontSize: size, height: 1.3, fontWeight: w);
    return ColoredBox(
      color: color,
      child: SafeArea(
        child: Padding(
          // Room for the controls that lie on top.
          padding: const EdgeInsets.fromLTRB(28, 70, 28, 92),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(week, textAlign: TextAlign.center, style: ink(15)),
              Expanded(
                child: Center(
                  child: SingleChildScrollView(
                    child: Column(
                      children: [
                        Text(over, textAlign: TextAlign.center, style: ink(20)),
                        const SizedBox(height: 6),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            big,
                            style: const TextStyle(
                              color: onAccent,
                              fontSize: 88,
                              height: 1.1,
                              fontVariations: wide,
                            ),
                          ),
                        ),
                        Text(
                          under,
                          textAlign: TextAlign.center,
                          style: ink(24, FontWeight.w700),
                        ),
                        if (child != null) ...[
                          const SizedBox(height: 36),
                          child!,
                        ],
                        if (detail case final d? when d.isNotEmpty) ...[
                          const SizedBox(height: 28),
                          Text(d, textAlign: TextAlign.center, style: ink(18)),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
              Text(
                'Steps',
                textAlign: TextAlign.center,
                style: ink(16).copyWith(fontVariations: wide),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The seven days as bars, with the best one at full strength.
class _Bars extends StatelessWidget {
  const _Bars(this.r);

  final Recap r;

  @override
  Widget build(BuildContext context) => Semantics(
    label: [
      for (final d in r.days) '${weekdayNames[d.day.weekday - 1]}, ${d.steps}',
    ].join('; '),
    excludeSemantics: true,
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      spacing: 10,
      children: [
        for (final d in r.days)
          Expanded(
            child: Column(
              spacing: 8,
              children: [
                Container(
                  height: 8 + 132 * d.steps / (r.best.steps + 1),
                  decoration: BoxDecoration(
                    color: onAccent.withValues(
                      alpha: d.day == r.best.day ? 1 : .35,
                    ),
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                Text(
                  weekdayNames[d.day.weekday - 1].substring(0, 1),
                  style: const TextStyle(
                    color: onAccent,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
      ],
    ),
  );
}

/// The seven days as circles: reached, rested or missed.
class _Dots extends StatelessWidget {
  const _Dots(this.r);

  final Recap r;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Row(
      spacing: 8,
      children: [
        for (var i = 0; i < 7; i++)
          Expanded(
            child: AspectRatio(
              aspectRatio: 1,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: r.met[i] ? onAccent : onAccent.withValues(alpha: .18),
                ),
                child: Icon(
                  r.met[i]
                      ? Icons.check
                      : r.rested[i]
                      ? Icons.bedtime
                      : null,
                  size: 20,
                  color: r.met[i] ? Colors.white : onAccent,
                ),
              ),
            ),
          ),
      ],
    ),
  );
}
