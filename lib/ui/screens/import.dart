import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_state.dart';
import '../../logic/dates.dart';
import '../../logic/import_steps.dart';
import '../../logic/metrics.dart';
import '../../services/health_link.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/touch.dart';

/// Brings in steps from before this app was installed.
class ImportScreen extends StatefulWidget {
  const ImportScreen({super.key, required this.healthConnect});

  final bool healthConnect;

  @override
  State<ImportScreen> createState() => _ImportScreenState();
}

class _ImportScreenState extends State<ImportScreen> {
  bool _reading = false;

  Future<void> _file(AppState app) async {
    final file = await openFile();
    if (file == null || !mounted) return;
    setState(() => _reading = true);
    Map<DateTime, int>? days;
    var problem = 'This file could not be read. Nothing was changed.';
    try {
      final bytes = await file.readAsBytes();
      days = await compute(readStepsFile, bytes);
    } on FormatException catch (e) {
      problem = e.message;
    } on Object catch (e) {
      debugPrint('Import: $e');
    }
    if (!mounted) return;
    setState(() => _reading = false);
    if (days == null) return toast(context, problem);
    final all = days.keys.toList()..sort();
    final total = days.values.fold(0, (a, b) => a + b);
    if (!await confirm(
      context,
      title: 'Add these steps?',
      body:
          '${fmtInt(total)} steps on ${fmtInt(all.length)} days, from '
          '${dayKey(all.first)} to ${dayKey(all.last)}.\n\n'
          'Days that already have more steps here stay as they are.',
      action: 'Add',
    )) {
      return;
    }
    final added = await app.importDays(days);
    if (!mounted) return;
    toast(
      context,
      added == 0
          ? 'You already had all of these steps.'
          : '${fmtInt(added)} steps added.',
    );
  }

  Future<void> _byHand(AppState app) async {
    final yesterday = addDays(DateTime.now(), -1);
    final day = await showDatePicker(
      context: context,
      initialDate: yesterday,
      firstDate: DateTime(2010),
      lastDate: yesterday,
    );
    if (day == null || !mounted) return;
    final had = app.history.day(day).steps;
    final v = await pickValue(
      context,
      title: 'Steps on ${shortDay(day)}',
      value: had == 0 ? 6000 : had.toDouble(),
      min: 0,
      max: 60000,
      step: 100,
      format: (v) => fmtInt(v.round()),
      markLabel: fmtCompact,
      help: had == 0
          ? null
          : 'This day has ${fmtInt(had)} steps. You can raise it, not lower it.',
    );
    if (v == null) return;
    final added = await app.importDays({dayOf(day): v.round()});
    if (mounted) {
      toast(
        context,
        added == 0 ? 'Nothing to add.' : '${fmtInt(added)} steps added.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Bring your history')),
      body: PageList(
        children: [
          const Note(
            'Moving from another step counter? Your old steps count towards '
            'your level, records and streaks.',
          ),
          if (widget.healthConnect) const HealthPanel(),
          Panel(
            title: 'From a file',
            icon: Icons.upload_file,
            color: Hue.distance,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: [
                const Text(
                  'Use a CSV or zip file with a date and a steps column.\n\n'
                  'Samsung Health: Settings, Download personal data, then zip '
                  'the folder or pick the file with “step_daily_trend” in its '
                  'name.\n\n'
                  'Google Fit: takeout.google.com, choose Fit, and pick the zip.'
                  '\n\n'
                  'Other apps: look for Export or CSV in their settings.',
                ),
                FilledButton.tonal(
                  onPressed: _reading ? null : () => _file(app),
                  child: Text(_reading ? 'Reading…' : 'Choose a file'),
                ),
              ],
            ),
          ),
          Panel(
            title: 'By hand',
            icon: Icons.edit_calendar,
            color: Hue.fast,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: [
                const Text('Pick a day and set how many steps you walked.'),
                FilledButton.tonal(
                  onPressed: () => _byHand(app),
                  child: const Text('Choose a day'),
                ),
              ],
            ),
          ),
          const Note(
            'Only daily totals are imported, so they are spread evenly over '
            'the day.',
          ),
        ],
      ),
    );
  }
}

/// Samsung Health and others, through Health Connect.
class HealthPanel extends StatefulWidget {
  const HealthPanel({super.key});

  @override
  State<HealthPanel> createState() => _HealthPanelState();
}

class _HealthPanelState extends State<HealthPanel> {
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
                : 'Fill in steps, weight and sleep from before you installed this '
                      'app, and share what you record here. Works with every app '
                      'that shares its steps with Health Connect. Allow “past '
                      'data” to go back further than 30 days.',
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
