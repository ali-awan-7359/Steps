import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_state.dart';
import 'common.dart';

/// Lets the user pick a backup, from Google Drive too, and restores it.
Future<void> restoreBackup(BuildContext context, AppState app) async {
  final file = await openFile();
  if (file == null || !context.mounted) return;
  if (app.onboarded &&
      !await confirm(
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
}
