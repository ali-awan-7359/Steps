import 'package:material_ui/material_ui.dart';

import '../../services/updater.dart';
import '../theme.dart';
import 'common.dart';

/// Tells the user about a new version, with a button to install it.
Future<void> showUpdate(BuildContext context, Updater updater) =>
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: UpdateCard(updater, onLater: () => Navigator.pop(context)),
        ),
      ),
    );

/// Everything about updates in one card: check, what is new, install, progress.
class UpdateCard extends StatelessWidget {
  const UpdateCard(this.updater, {super.key, this.onLater});

  final Updater updater;

  /// When set, the card is a reminder that can be put away.
  final VoidCallback? onLater;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: updater,
    builder: (context, _) {
      final r = updater.release;
      final percent = (updater.progress * 100).round();
      final (title, body) = switch (updater.stage) {
        UpdateStage.idle => ('App updates', 'Get new versions from GitHub.'),
        UpdateStage.checking => ('App updates', 'Checking…'),
        UpdateStage.current => (
          'You are up to date',
          'Version ${updater.installed} is the latest.',
        ),
        UpdateStage.available => (
          'Version ${r!.version} is ready',
          r.notes.isEmpty ? 'You have ${updater.installed}.' : r.notes,
        ),
        UpdateStage.downloading => (
          'Downloading ${r!.version}',
          '$percent% of ${(r.size / 1048576).toStringAsFixed(0)} MB',
        ),
        UpdateStage.installing => (
          'Installing ${r!.version}',
          'The app closes while it is replaced. Open it again in a moment.',
        ),
      };
      return Panel(
        title: title,
        icon: Icons.system_update,
        color: Look.of(context).accent.color,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            Text(body),
            if (updater.problem != null)
              Text(
                updater.problem!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            if (updater.stage == UpdateStage.downloading)
              ProgressBar(updater.progress),
            if (updater.stage == UpdateStage.idle ||
                updater.stage == UpdateStage.current)
              FilledButton.tonal(
                onPressed: updater.check,
                child: const Text('Check for updates'),
              ),
            if (updater.stage == UpdateStage.available &&
                updater.autoBlocker) ...[
              const Text(
                'On Samsung, turn off Auto Blocker first, or the phone refuses '
                'the update. You find it in the settings under Security and '
                'privacy, and can turn it on again afterwards.',
              ),
              OutlinedButton(
                onPressed: updater.openSecurity,
                child: const Text('Open security settings'),
              ),
            ],
            if (updater.stage == UpdateStage.available)
              Row(
                spacing: 10,
                children: [
                  if (onLater != null)
                    TextButton(onPressed: onLater, child: const Text('Later')),
                  Expanded(
                    child: MainButton(
                      label: 'Update now',
                      onPressed: updater.install,
                    ),
                  ),
                ],
              ),
          ],
        ),
      );
    },
  );
}
