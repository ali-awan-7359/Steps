import 'dart:convert';

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../app_state.dart';
import '../../logic/dates.dart';
import '../../logic/metrics.dart';
import '../../logic/rewards.dart';
import '../../services/backup.dart';
import '../../services/reminders.dart';
import '../../services/workout_tracker.dart';
import '../theme.dart';
import '../widgets/common.dart';

class YouScreen extends StatelessWidget {
  const YouScreen({super.key, required this.tracker});

  final WorkoutTracker tracker;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final awards = app.awards;
    void open(Widget page) =>
        Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page));
    return Scaffold(
      appBar: AppBar(title: const Text('You')),
      body: PageList(
        children: [
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.emoji_events_outlined),
                  title: const Text('Achievements'),
                  subtitle: Text(
                    '${awards.where((a) => a.done).length} of ${awards.length} earned',
                  ),
                  onTap: () => open(const AchievementsScreen()),
                ),
                ListTile(
                  leading: const Icon(Icons.explore_outlined),
                  title: const Text('Virtual journeys'),
                  subtitle: Text(
                    app.journey?.name ?? 'Walk a famous route with your steps',
                  ),
                  onTap: () => open(const JourneysScreen()),
                ),
              ],
            ),
          ),
          _profile(context, app),
          _reminders(context, app),
          _look(context, app),
          _data(context, app),
          const Note(
            'Your data stays on this phone. The app has no account, no ads and '
            'no tracking. Maps are loaded from OpenStreetMap when you view a '
            'route.',
          ),
        ],
      ),
    );
  }

  Widget _profile(BuildContext context, AppState app) {
    final units = app.units;
    final goal = app.history.goalOn(DateTime.now());
    return Panel(
      title: 'Profile and goals',
      child: Column(
        children: [
          _Row('Daily goal', '${fmtInt(goal)} steps', () async {
            final v = await askNumber(
              context,
              title: 'Daily step goal',
              min: 500,
              max: 100000,
              initial: goal + .0,
              help: 'Applies from today. Earlier days keep their goal.',
            );
            if (v != null) await app.setGoal(v.round());
          }),
          _Row('Height', '${app.heightCm.round()} cm', () async {
            final v = await askNumber(
              context,
              title: 'Height',
              min: 80,
              max: 250,
              initial: app.heightCm,
              unit: 'cm',
            );
            if (v != null) await app.set('height_cm', '$v');
          }),
          _Row(
            'Step length',
            app.strideCm == null
                ? '${(app.body.strideM * 100).round()} cm, from height'
                : '${app.strideCm!.round()} cm',
            () async {
              final v = await askNumber(
                context,
                title: 'Step length',
                min: 0,
                max: 200,
                initial: app.strideCm,
                unit: 'cm',
                help:
                    'Walk 10 steps, measure the distance and divide by 10. '
                    'Enter 0 to estimate it from your height.',
              );
              if (v != null) {
                await app.set('stride_cm', v < 20 ? null : '$v');
              }
            },
          ),
          _Row('Water goal', '${fmtInt(app.waterGoal)} ml', () async {
            final v = await askNumber(
              context,
              title: 'Daily water goal',
              min: 250,
              max: 10000,
              initial: app.waterGoal + .0,
              unit: 'ml',
            );
            if (v != null) await app.set('water_goal', '${v.round()}');
          }),
          _Row('Cup size', '${app.cupMl} ml', () async {
            final v = await askNumber(
              context,
              title: 'Cup size',
              min: 10,
              max: 2000,
              initial: app.cupMl + .0,
              unit: 'ml',
            );
            if (v != null) await app.set('cup_ml', '${v.round()}');
          }),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Miles and pounds'),
            value: units.imperial,
            onChanged: (v) => app.set('imperial', v ? '1' : null),
          ),
        ],
      ),
    );
  }

  Widget _reminders(BuildContext context, AppState app) {
    final walk = app.walkReminder;
    Future<bool> allowed() async {
      if (await app.reminders.requestPermission()) return true;
      if (context.mounted) {
        toast(context, 'Allow notifications in the phone settings first.');
      }
      return false;
    }

    return Panel(
      title: 'Reminders',
      child: Column(
        children: [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Daily walk'),
            subtitle: Text(
              walk == null
                  ? 'Off'
                  : 'Every day at ${clock(DateTime(2000, 1, 1, 0, walk))}',
            ),
            value: walk != null,
            onChanged: (v) async {
              if (!v) return app.set('walk_reminder', null);
              if (!await allowed() || !context.mounted) return;
              final t = await showTimePicker(
                context: context,
                initialTime: const TimeOfDay(hour: 18, minute: 0),
              );
              if (t != null) {
                await app.set('walk_reminder', '${t.hour * 60 + t.minute}');
              }
            },
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Drink water'),
            subtitle: Text(
              'Every 2 hours, ${Reminders.waterHours.first}:00 to '
              '${Reminders.waterHours.last}:00',
            ),
            value: app.waterReminders,
            onChanged: (v) async {
              if (v && !await allowed()) return;
              await app.set('water_reminders', v ? '1' : null);
            },
          ),
        ],
      ),
    );
  }

  Widget _look(BuildContext context, AppState app) => Panel(
    title: 'Appearance',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SegmentedButton<ThemeMode>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: ThemeMode.system, label: Text('System')),
            ButtonSegment(value: ThemeMode.light, label: Text('Light')),
            ButtonSegment(value: ThemeMode.dark, label: Text('Dark')),
          ],
          selected: {app.themeMode},
          onSelectionChanged: (s) => app.set('theme', s.first.name),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Pure black dark theme'),
          value: app.pureBlack,
          onChanged: (v) => app.set('pure_black', v ? '1' : null),
        ),
        Wrap(
          spacing: 8,
          children: [
            for (final (i, a) in accents.indexed)
              ChoiceChip(
                avatar: CircleAvatar(backgroundColor: a.$2),
                showCheckmark: false,
                label: Text(a.$1),
                selected: app.accent == i,
                onSelected: (_) => app.set('accent', '$i'),
              ),
          ],
        ),
      ],
    ),
  );

  Widget _data(BuildContext context, AppState app) {
    Future<void> share(String text, String name, String mime) =>
        SharePlus.instance.share(
          ShareParams(
            files: [XFile.fromData(utf8.encode(text), mimeType: mime)],
            fileNameOverrides: [name],
          ),
        );
    final stamp = dayKey(DateTime.now());

    // Replacing the data underneath a running workout would corrupt it.
    bool busy() {
      if (tracker.status == TrackerStatus.idle) return false;
      toast(context, 'Finish your workout first.');
      return true;
    }

    return Panel(
      title: 'Your data',
      child: Column(
        children: [
          _Row('Back up to a file', '', () async {
            await share(
              await app.backup(),
              'steps-backup-$stamp.json',
              'application/json',
            );
          }),
          _Row('Restore a backup', '', () async {
            if (busy()) return;
            final file = await openFile();
            if (file == null || !context.mounted) return;
            if (!await confirm(
              context,
              title: 'Replace all data?',
              body:
                  'Everything in the app is replaced by the backup. Steps your '
                  'phone still remembers are added back.',
              action: 'Replace',
            )) {
              return;
            }
            String message;
            try {
              await app.restore(await file.readAsString());
              message = 'Backup restored.';
            } on FormatException catch (e) {
              message = e.message;
            } on Object {
              message = 'The backup could not be read. Nothing was changed.';
            }
            if (context.mounted) toast(context, message);
          }),
          _Row('Export days as CSV', '', () async {
            await share(
              dailyCsv(app.history, app.body, DateTime.now()),
              'steps-$stamp.csv',
              'text/csv',
            );
          }),
          _Row('Delete all data', '', () async {
            if (busy()) return;
            if (await confirm(
              context,
              title: 'Delete all data?',
              body:
                  'This removes your history, workouts, water, weight and '
                  'settings from this phone. It cannot be undone.',
              action: 'Delete',
            )) {
              await app.deleteEverything();
            }
          }),
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row(this.title, this.value, this.onTap);

  final String title;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    title: Text(title),
    subtitle: value.isEmpty ? null : Text(value),
    trailing: const Icon(Icons.chevron_right),
    onTap: onTap,
  );
}

class AchievementsScreen extends StatelessWidget {
  const AchievementsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final awards = AppScope.of(context).awards;
    final c = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Achievements')),
      body: PageList(
        children: [
          for (final a in awards)
            Card(
              child: ListTile(
                leading: Icon(
                  a.done ? Icons.emoji_events : Icons.lock_outline,
                  color: a.done ? c.primary : c.onSurfaceVariant,
                  semanticLabel: a.done ? 'Earned' : 'Not earned yet',
                ),
                title: Text(a.title),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(a.detail),
                    if (!a.done) ...[
                      const SizedBox(height: 6),
                      LinearProgressIndicator(value: a.fraction),
                    ],
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class JourneysScreen extends StatelessWidget {
  const JourneysScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Virtual journeys')),
      body: PageList(
        children: [
          const Note(
            'Pick a route and every step from today moves you along it. '
            'Distances are approximate.',
          ),
          for (final j in Journey.all)
            Panel(
              title: j.name,
              trailing: app.journey == j
                  ? TextButton(
                      onPressed: () => app.set('journey', null),
                      child: const Text('Stop'),
                    )
                  : FilledButton.tonal(
                      onPressed: () async {
                        if (app.journey != null &&
                            !await confirm(
                              context,
                              title: 'Switch journey?',
                              body:
                                  'Your progress on ${app.journey!.name} will '
                                  'be lost.',
                              action: 'Switch',
                            )) {
                          return;
                        }
                        await app.set('journey_start', dayKey(DateTime.now()));
                        await app.set('journey', j.id);
                      },
                      child: const Text('Start'),
                    ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 8,
                children: [
                  Text(
                    '${j.detail}  ·  '
                    '${app.units.distanceText(j.km * 1000, digits: 0)}',
                  ),
                  if (app.journey == j)
                    LinearProgressIndicator(
                      value: (app.journeyKm / j.km).clamp(0, 1),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
