import 'dart:convert';

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../app_state.dart';
import '../../logic/dates.dart';
import '../../logic/metrics.dart';
import '../../services/backup.dart';
import '../../services/health_link.dart';
import '../../services/reminders.dart';
import '../../services/updater.dart';
import '../../services/workout_tracker.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/update_card.dart';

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
          if (updater.supported) const _HealthPanel(),
          _reminders(context, app),
          _data(context, app),
          const Note(
            'Your data stays on this phone. The app has no account, no ads and '
            'no tracking. It goes online only to load OpenStreetMap maps when '
            'you view a route, and to ask GitHub for new versions.',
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
    icon: Icons.palette,
    color: Hue.mood,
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
                      gradient: LinearGradient(colors: [a.from, a.to]),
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

/// Samsung Health and others, through Health Connect.
class _HealthPanel extends StatefulWidget {
  const _HealthPanel();

  @override
  State<_HealthPanel> createState() => _HealthPanelState();
}

class _HealthPanelState extends State<_HealthPanel> {
  bool _busy = false;

  Future<void> _connect(AppState app) async {
    setState(() => _busy = true);
    String message;
    try {
      message = switch (await app.health.status()) {
        HealthStatus.ready =>
          await app.linkHealth()
              ? 'Connected. Your history has been filled in.'
              : 'Nothing was allowed, so nothing is shared.',
        HealthStatus.update => 'Update Health Connect in the Play Store first.',
        HealthStatus.missing =>
          'Install Health Connect from the Play Store first.',
      };
    } on Exception {
      message = 'Health Connect did not respond. Try again.';
    }
    if (!mounted) return;
    setState(() => _busy = false);
    toast(context, message);
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return Panel(
      title: 'Samsung Health and others',
      icon: Icons.sync,
      color: Hue.heart,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Text(
            app.healthLinked
                ? 'Connected through Health Connect. In Samsung Health, open '
                      'Settings, Health Connect and allow it to share too.'
                : 'Fill in up to 30 days of steps, weight and sleep from before '
                      'you installed this app, and share what you record here.',
          ),
          FilledButton.tonal(
            onPressed: _busy ? null : () => _connect(app),
            child: Text(app.healthLinked ? 'Sync now' : 'Connect'),
          ),
          if (app.healthLinked)
            TextButton(
              onPressed: () => app.set('health', null),
              child: const Text('Stop syncing'),
            ),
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
