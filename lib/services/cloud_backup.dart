import 'dart:io';

import 'package:flutter/services.dart';

/// Keeps a backup file up to date where the user chose to put it, such as their
/// Google Drive. Android's file picker does the signing in.
class CloudBackup {
  static const _channel = MethodChannel('steps/backup');

  bool get supported => Platform.isAndroid;

  /// Asks where to keep the file; null when the user backs out.
  Future<({String uri, String place})?> choose(String name) async {
    final m = await _channel.invokeMapMethod<String, String>('choose', name);
    return m == null ? null : (uri: m['uri']!, place: m['place']!);
  }

  Future<void> write(String uri, String text) =>
      _channel.invokeMethod('write', {'uri': uri, 'text': text});

  Future<void> forget(String uri) => _channel.invokeMethod('forget', uri);
}
