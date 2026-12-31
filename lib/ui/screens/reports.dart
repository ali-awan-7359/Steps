import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_state.dart';
import '../../data/models.dart';
import '../../logic/coach.dart';
import '../../logic/dates.dart';
import '../../logic/metrics.dart';
import '../../logic/recap.dart';
import '../theme.dart';
import '../widgets/bar_chart.dart';
import '../widgets/common.dart';
import '../widgets/heatmap.dart';
import '../widgets/rolling_number.dart';
import '../widgets/segments.dart';
import 'recap.dart';

enum Period { day, week, month, year }

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  Period _period = Period.week;

  /// How many periods back from the current one.
  int _back = 0;

  /// The user turned to another period, so the chart may move.
  bool _turned = false;

  (DateTime, DateTime) _range(DateTime now) {
    switch (_period) {
      case Period.day:
        final d = addDays(now, -_back);
        return (d, addDays(d, 1));
      case Period.week:
        final d = addDays(weekStart(now), -7 * _back);
        return (d, addDays(d, 7));
      case Period.month:
        final d = addMonths(now, -_back);
        return (d, addMonths(d, 1));
      case Period.year:
        final y = now.year - _back;
        return (DateTime(y), DateTime(y + 1));
    }
  }

  String _title(DateTime from, DateTime to) => switch (_period) {
    Period.day => shortDay(from),
    Period.week => '${shortDay(from)} – ${shortDay(addDays(to, -1))}',
    Period.month => '${monthNames[from.month - 1]} ${from.year}',
    Period.year => '${from.year}',
  };

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final h = app.history;
    final now = DateTime.now();
    final (from, to) = _range(now);
    final days = h.range(from, to);
    final past = [
      for (final d in days)
        if (!d.day.isAfter(now)) d,
    ];
    final recorded = past.where((d) => d.steps > 0).toList();
    final total = past.fold(0, (a, d) => a + d.steps);
    final active = past.fold(0, (a, d) => a + d.activeMs);
    final met = recorded.where((d) => h.metGoal(d.day)).length;
    final notes = insights(h, now);

    void Function()? turn(bool can, int by) => can
        ? () {
            HapticFeedback.selectionClick();
            setState(() {
              _back += by;
              _turned = true;
            });
          }
        : null;
    final earlier = turn(h.firstDay != null && from.isAfter(h.firstDay!), 1);
    final later = turn(_back > 0, -1);

    return Scaffold(
      appBar: AppBar(title: const Text('Reports')),
      body: PageList(
        children: [
          Segments(
            items: const {
              Period.day: 'Day',
              Period.week: 'Week',
              Period.month: 'Month',
              Period.year: 'Year',
            },
            value: _period,
            onChanged: (v) => setState(() {
              _period = v;
              _turned = true;
              _back = 0;
            }),
          ),
          Row(
            children: [
              IconButton(
                tooltip: 'Earlier',
                icon: const Icon(Icons.chevron_left),
                onPressed: earlier,
              ),
              Expanded(
                child: Text(
                  _title(from, to),
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              IconButton(
                tooltip: 'Later',
                icon: const Icon(Icons.chevron_right),
                onPressed: later,
              ),
            ],
          ),
          _Swipe(
            onEarlier: earlier,
            onLater: later,
            child: Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    spacing: 8,
                    children: [
                      Flexible(
                        child: FittedBox(
                          child: RollingNumber(
                            fmtInt(total),
                            style: const TextStyle(
                              fontSize: 42,
                              fontVariations: wide,
                            ),
                          ),
                        ),
                      ),
                      const Text('steps'),
                    ],
                  ),
                  _comparison(app, total, from, to),
                  const SizedBox(height: 14),
                  KeyedSubtree(
                    key: ValueKey((_period, _back)),
                    child: _chart(app, from, days),
                  ),
                ],
              ),
            ),
          ),
          TileGrid([
            if (_period != Period.day)
              MetricTile(
                Icons.trending_up,
                Look.of(context).accent.color,
                fmtInt(
                  recorded.isEmpty ? 0 : (total / recorded.length).round(),
                ),
                'daily average',
              ),
            MetricTile(
              Icons.flag,
              Hue.fast,
              '$met / ${recorded.length}',
              'goals reached',
            ),
            MetricTile(
              Icons.place,
              Hue.distance,
              app.units.distance(app.body.distanceM(total)).toStringAsFixed(1),
              app.units.distanceUnit,
            ),
            MetricTile(
              Icons.local_fire_department,
              Hue.energy,
              fmtInt(app.body.stepKcal(total).round()),
              'kcal',
            ),
            MetricTile(Icons.timer, Hue.time, fmtDuration(active), 'active'),
          ], columns: 2),
          Panel(
            title: 'Activity calendar',
            icon: Icons.calendar_month,
            child: Heatmap(h),
          ),
          if (_period == Period.week && Recap.has(h, from))
            FilledButton.tonalIcon(
              onPressed: () => openRecap(context, from),
              icon: const Icon(Icons.auto_awesome),
              label: const Text('See the recap of this week'),
            ),
          if (_period == Period.week || _period == Period.month)
            Panel(title: 'Day by day', child: _table(app, past)),
          Panel(
            title: 'Records',
            icon: Icons.emoji_events,
            color: Hue.fast,
            child: StatRow([
              Stat(
                fmtInt(h.bestDay?.steps ?? 0),
                h.bestDay == null
                    ? 'best day'
                    : 'best, ${shortDay(h.bestDay!.day)}',
              ),
              Stat('${h.longestStreak(now)}', 'longest streak'),
              Stat(fmtCompact(h.totalSteps), 'all-time steps'),
            ]),
          ),
          Panel(
            title: 'Insights',
            icon: Icons.lightbulb,
            color: Hue.sleep,
            child: notes.isEmpty
                ? const Note('Insights appear after a few days of walking.')
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 8,
                    children: [for (final n in notes) Text(n)],
                  ),
          ),
        ],
      ),
    );
  }

  /// How this period compares with the same stretch of the one before.
  Widget _comparison(AppState app, int total, DateTime from, DateTime to) {
    final now = DateTime.now();
    final before = switch (_period) {
      Period.day => addDays(from, -1),
      Period.week => addDays(from, -7),
      Period.month => addMonths(from, -1),
      Period.year => DateTime(from.year - 1),
    };
    // An unfinished period is compared with equally many finished days.
    final end = to.isAfter(now)
        ? addDays(before, daysBetween(from, now))
        : from;
    final running = to.isAfter(now);
    final mine = running ? total - app.history.day(now).steps : total;
    final theirs = app.history
        .range(before, end.isAfter(from) ? from : end)
        .fold(0, (a, d) => a + d.steps);
    if (theirs == 0 || mine == 0) return const SizedBox.shrink();
    final pct = ((mine - theirs) / theirs * 100).round();
    return Row(
      spacing: 6,
      children: [
        Icon(
          pct >= 0 ? Icons.arrow_upward : Icons.arrow_downward,
          size: 18,
          color: pct >= 0 ? Hue.time : Hue.energy,
        ),
        Flexible(
          child: Note(
            '${pct.abs()}% ${pct >= 0 ? 'more' : 'less'} than the previous '
            '${_period.name}${running ? ' by this point' : ''}',
          ),
        ),
      ],
    );
  }

  Widget _chart(AppState app, DateTime from, List<DayStat> days) {
    final h = app.history;
    final now = DateTime.now();
    final List<int> values;
    final String? Function(int) label;
    final String Function(int) name;
    int? highlight;
    int? goal;
    switch (_period) {
      case Period.day:
        values = h.hoursOf(from);
        label = (i) => i % 6 == 0 ? '${i.toString().padLeft(2, '0')}:00' : null;
        name = (i) => '${i.toString().padLeft(2, '0')}:00';
      case Period.week || Period.month:
        values = [for (final d in days) d.steps];
        label = _period == Period.week
            ? (i) => weekdayNames[i].substring(0, 3)
            : (i) => i % 7 == 0 ? '${i + 1}' : null;
        name = (i) => shortDay(days[i].day);
        if (_back == 0) highlight = daysBetween(from, now);
        goal = h.goalOn(_back == 0 ? now : days.last.day);
      case Period.year:
        values = List.filled(12, 0);
        for (final d in days) {
          values[d.day.month - 1] += d.steps;
        }
        label = (i) => monthNames[i].substring(0, 1);
        name = (i) => monthNames[i];
        if (_back == 0) highlight = now.month - 1;
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        BarChart(
          key: ValueKey((_period, _back)),
          values: values,
          axisLabel: label,
          describe: (i) => '${name(i)}   ${fmtInt(values[i])} steps',
          highlight: highlight,
          grow: _turned,
          goal: goal,
          summary:
              'Steps. ${[for (var i = 0; i < values.length; i++)
                if (values[i] > 0) '${name(i)}, ${values[i]}'].join('; ')}',
        ),
        if (goal != null) Note('Dashed line: goal of ${fmtInt(goal)} steps'),
      ],
    );
  }

  Widget _table(AppState app, List<DayStat> days) => Column(
    children: [
      for (final d in days.reversed)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            children: [
              Expanded(child: Text(shortDay(d.day))),
              if (app.history.metGoal(d.day))
                const Icon(
                  Icons.check,
                  size: 18,
                  semanticLabel: 'Goal reached',
                ),
              const SizedBox(width: 8),
              Text(fmtInt(d.steps)),
            ],
          ),
        ),
    ],
  );
}

/// Swiping turns to the period before or after, as the arrows do.
class _Swipe extends StatelessWidget {
  const _Swipe({
    required this.onEarlier,
    required this.onLater,
    required this.child,
  });

  final VoidCallback? onEarlier, onLater;
  final Widget child;

  @override
  Widget build(BuildContext context) => GestureDetector(
    onHorizontalDragEnd: (d) {
      final v = d.primaryVelocity ?? 0;
      if (v > 250) onEarlier?.call();
      if (v < -250) onLater?.call();
    },
    child: child,
  );
}
