import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app_state.dart';
import '../theme.dart';
import 'common.dart';

/// Where people can send a tip, such as https://buymeacoffee.com/name. While it
/// is empty, the app does not mention tips at all.
const supportUrl = '';

/// Opens the tip page in the browser. The app itself never handles money.
Future<void> openSupport(BuildContext context, String url) async {
  var opened = false;
  try {
    opened = await launchUrl(
      Uri.parse(url),
      mode: LaunchMode.externalApplication,
    );
  } on Exception catch (e) {
    debugPrint('Support: $e');
  }
  if (!opened && context.mounted) toast(context, 'No browser could open $url');
}

/// Shown once on the Today screen, after a week of use; see
/// [AppState.askSupport]. Afterwards it lives in the settings only.
class SupportCard extends StatelessWidget {
  const SupportCard({super.key, this.url = supportUrl});

  final String url;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return Panel(
      title: 'Enjoying Steps?',
      icon: Icons.coffee,
      color: Hue.fast,
      trailing: IconButton(
        tooltip: 'Do not show again',
        icon: const Icon(Icons.close),
        onPressed: app.supportAsked,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          const Text(
            'It is free, without ads, and stays that way. If you like, you can '
            'buy its maker a coffee.',
          ),
          FilledButton.tonal(
            onPressed: () async {
              await openSupport(context, url);
              await app.supportAsked();
            },
            child: const Text('Buy me a coffee'),
          ),
        ],
      ),
    );
  }
}

/// The lasting place for tips, in the settings.
class SupportPanel extends StatelessWidget {
  const SupportPanel({super.key, this.url = supportUrl});

  final String url;

  @override
  Widget build(BuildContext context) => Panel(
    title: 'Support Steps',
    icon: Icons.coffee,
    color: Hue.fast,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        const Text(
          'A tip is a thank-you and unlocks nothing: everything is already '
          'yours. It opens in your browser.',
        ),
        FilledButton.tonal(
          onPressed: () => openSupport(context, url),
          child: const Text('Buy me a coffee'),
        ),
      ],
    ),
  );
}
