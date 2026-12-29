import 'package:material_ui/material_ui.dart';

import '../../app_state.dart';
import '../../data/models.dart';
import '../../logic/coach.dart';
import '../../logic/dates.dart';
import '../../logic/metrics.dart';
import '../widgets/bar_chart.dart';
import '../widgets/common.dart';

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

    return Scaffold(
      appBar: AppBar(title: const Text('Reports')),
      body: PageList(
        children: [
          SegmentedButton<Period>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: Period.day, label: Text('Day')),
              ButtonSegment(value: Period.week, label: Text('Week')),
              ButtonSegment(value: Period.month, label: Text('Month')),
              ButtonSegment(value: Period.year, label: Text('Year')),
            ],
            selected: {_period},
            onSelectionChanged: (s) => setState(() {
              _period = s.first;
              _back = 0;
            }),
          ),
          Row(
            children: [
              IconButton(
                tooltip: 'Earlier',
                icon: const Icon(Icons.chevron_left),
                onPressed: h.firstDay == null || !from.isAfter(h.firstDay!)
                    ? null
                    : () => setState(() => _back++),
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
                onPressed: _back == 0 ? null : () => setState(() => _back--),
              ),
            ],
          ),
          Panel(child: _chart(app, from, days)),
          Panel(
            child: Column(
              children: [
                StatRow([
                  Stat(fmtInt(total), 'steps'),
                  if (_period != Period.day)
                    Stat(
                      fmtInt(
                        recorded.isEmpty
                            ? 0
                            : (total / recorded.length).round(),
                      ),
                      'daily average',
                    ),
                  Stat(
                    app.units
                        .distance(app.body.distanceM(total))
                        .toStringAsFixed(1),
                    app.units.distanceUnit,
                  ),
                ]),
                const SizedBox(height: 16),
                StatRow([
                  Stat(fmtInt(app.body.stepKcal(total).round()), 'kcal'),
                  Stat(fmtDuration(active), 'active'),
                  Stat('$met / ${recorded.length}', 'goals reached'),
                ]),
              ],
            ),
          ),
          if (_period == Period.week || _period == Period.month)
            Panel(title: 'Day by day', child: _table(app, past)),
          Panel(
            title: 'Records',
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
