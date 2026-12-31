import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../app_state.dart';
import '../../logic/dates.dart';
import '../../logic/metrics.dart';
import '../../services/backup.dart';
import '../../services/reminders.dart';
import '../../services/updater.dart';
import '../../services/workout_tracker.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/restore.dart';
import '../widgets/segments.dart';
import '../widgets/support.dart';
import '../widgets/touch.dart';
import '../widgets/update_card.dart';
import 'import.dart';
import 'onboarding.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({
    super.key,
    required this.tracker,
    required this.updater,
  });

  final WorkoutTracker tracker;
  final Updater updater;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: PageList(
        children: [
          if (updater.supported) UpdateCard(updater),
          _look(context, app),
          _profile(context, app),
          if (updater.supported) const HealthPanel(),
          _reminders(context, app),
          if (app.source.hasCompanions) _counting(context, app),
          if (app.cloud.supported) const _CloudPanel(),
          _data(context, app),
          if (supportUrl.isNotEmpty) const SupportPanel(),
          const Note(
            'Your data stays on this phone, unless you turn on a backup or '
            'Health Connect. The app has no account, no ads and no tracking. It '
            'goes online only to load OpenStreetMap maps when you view a route, '
            'and to ask GitHub for new versions.',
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
      icon: Icons.person,
      child: Column(
        children: [
          _Row('Daily goal', '${fmtInt(goal)} steps', () async {
            final advice = app.goalAdvice.steps;
            final v = await pickValue(
              context,
              title: 'Daily step goal',
              value: goal.toDouble(),
              min: 1000,
              max: 40000,
              step: 250,
              major: 8,
              format: (v) => fmtInt(v.round()),
              markLabel: fmtCompact,
              suggestion: ('Recommended: ${fmtInt(advice)}', advice.toDouble()),
              help: 'Applies from today. Earlier days keep their goal.',
            );
            if (v != null) await app.setGoal(v.round());
          }),
          _Row(
            'Find my goal again',
            'Answer the setup questions once more',
            () => Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (c) =>
                    OnboardingScreen(onDone: () => Navigator.pop(c)),
              ),
            ),
          ),
          _Row(
            'Height',
            units.imperial
                ? HeightRuler.feet(app.heightCm / 2.54)
                : '${app.heightCm.round()} cm',
            () async {
              final v = await pickValue(
                context,
                title: 'Height',
                value: units.imperial ? app.heightCm / 2.54 : app.heightCm,
                min: units.imperial ? 40 : 100,
                max: units.imperial ? 96 : 240,
                step: 1,
                major: units.imperial ? 6 : 10,
                format: units.imperial
                    ? HeightRuler.feet
                    : (v) => '${v.round()} cm',
                markLabel: units.imperial ? HeightRuler.feet : null,
              );
              if (v != null) {
                await app.set('height_cm', '${units.imperial ? v * 2.54 : v}');
              }
            },
          ),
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
            final v = await pickValue(
              context,
              title: 'Water goal',
              value: app.waterGoal.toDouble(),
              min: 500,
              max: 6000,
              step: 50,
              format: (v) => '${fmtInt(v.round())} ml',
            );
            if (v != null) await app.set('water_goal', '${v.round()}');
          }),
          _Row('Cup size', '${fmtInt(app.cupMl)} ml', () async {
            final v = await pickValue(
              context,
              title: 'Cup size',
              value: app.cupMl.toDouble(),
              min: 50,
              max: 1000,
              step: 10,
              format: (v) => '${fmtInt(v.round())} ml',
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
      icon: Icons.notifications,
      color: Hue.fast,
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
          if (app.source.hasCompanions)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Nudges'),
              subtitle: const Text(
                'At most one a day, around the time you usually walk, and never '
                'after you reach your goal',
              ),
              value: app.nudges,
              onChanged: (v) async {
                if (v && !await allowed()) return;
                await app.set('nudges', v ? null : '0');
              },
            ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Weekly recap'),
            subtitle: const Text('Sundays at 18:00'),
            value: app.weeklyRecap,
            onChanged: (v) async {
              if (v && !await allowed()) return;
              await app.set('weekly_recap', v ? null : '0');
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

  Widget _counting(BuildContext context, AppState app) => Panel(
    title: 'Counting and widgets',
    icon: Icons.directions_walk,
    color: Hue.time,
    child: Column(
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Leave out rides'),
          subtitle: const Text(
            'Steps do not count while you are on a motorbike or bicycle, or in '
            'a car, bus or train',
          ),
          value: app.skipRides,
          onChanged: (v) => app.set('skip_rides', v ? null : '0'),
        ),
        for (final (id, name, what) in const [
          ('dial', 'dial widget', 'Your steps and goal'),
          ('hours', 'day widget', 'Steps by hour and a water button'),
          ('journey', 'journey widget', 'How far you have come'),
          ('today', 'today widget', 'Steps, distance and calories'),
        ])
          _Row('Add the $name', what, () async {
            final asked = await app.source.pinWidget(id);
            if (!asked && context.mounted) {
              toast(
                context,
                'Hold an empty spot on your home screen, then choose Widgets.',
              );
            }
          }),
      ],
    ),
  );

  Widget _look(BuildContext context, AppState app) => Panel(
    title: 'Appearance',
    icon: Icons.palette,
    color: Hue.mood,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Segments(
          items: const {
            ThemeMode.system: 'System',
            ThemeMode.light: 'Light',
            ThemeMode.dark: 'Dark',
          },
          value: app.themeMode,
          onChanged: (v) => app.set('theme', v.name),
        ),
        const SizedBox(height: 6),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Pure black dark theme'),
          value: app.pureBlack,
          onChanged: (v) => app.set('pure_black', v ? '1' : null),
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            for (final (i, a) in accents.indexed)
              Semantics(
                label: a.name,
                selected: app.accent == i,
                button: true,
                child: InkResponse(
                  onTap: () => app.set('accent', '$i'),
                  child: Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: a.color,
                    ),
                    child: app.accent == i
                        ? const Icon(Icons.check, color: onAccent)
                        : null,
                  ),
                ),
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
      icon: Icons.folder,
      color: Hue.distance,
      child: Column(
        children: [
          _Row('Back up to a file', '', () async {
            await share(
              await app.backup(),
              'steps-backup-$stamp.json',
              'application/json',
            );
          }),
          _Row('Restore a backup', 'From this phone or Google Drive', () async {
            if (!busy()) await restoreBackup(context, app);
          }),
          _Row(
            'Import from another app',
            'Health Connect, CSV files or by hand',
            () => Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (_) => ImportScreen(healthConnect: updater.supported),
              ),
            ),
          ),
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

/// A backup file in the user's own Google Drive, refreshed every day.
class _CloudPanel extends StatefulWidget {
  const _CloudPanel();

  @override
  State<_CloudPanel> createState() => _CloudPanelState();
}

class _CloudPanelState extends State<_CloudPanel> {
  bool _busy = false;

  Future<void> _run(Future<String?> Function() work) async {
    setState(() => _busy = true);
    final message = await work();
    if (!mounted) return;
    setState(() => _busy = false);
    if (message != null) toast(context, message);
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final at = app.cloudAt;
    final on = app.cloudPlace != null;
    return Panel(
      title: 'Google Drive backup',
      icon: Icons.cloud_upload,
      color: Hue.water,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Text(
            !on
                ? 'Keep a copy in your own Google account, refreshed daily when '
                      'you open the app. In the next screen, open the menu, '
                      'choose Drive, then Save.'
                : [
                    'Backing up to ${app.cloudPlace}.',
                    at == null
                        ? 'No backup has been made yet.'
                        : 'Last backup: ${shortDay(at)}, '
                              '${TimeOfDay.fromDateTime(at).format(context)}.',
                    if (app.cloudFailed)
                      'The latest try failed. If it keeps failing, turn this '
                          'off and choose the place again.',
                  ].join(' '),
          ),
          FilledButton.tonal(
            onPressed: _busy
                ? null
                : () => _run(() async {
                    if (!on && !await app.linkCloud()) return null;
                    if (on) await app.backUpToCloud();
                    return app.cloudFailed
                        ? 'The backup failed. Try again later.'
                        : 'Backup saved.';
                  }),
            child: Text(
              _busy
                  ? 'Working…'
                  : on
                  ? 'Back up now'
                  : 'Set up',
            ),
          ),
          if (on)
            TextButton(
              onPressed: _busy ? null : app.unlinkCloud,
              child: const Text('Turn off'),
            ),
        ],
      ),
    );
  }
}
