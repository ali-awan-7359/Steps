import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

/// An installed app that takes pictures for a story.
typedef StoryApp = ({String id, String name, Uint8List icon});

/// Hands pictures to other apps.
abstract final class StoryShare {
  static const _channel = MethodChannel('steps/stories');

  static const instagram = 'com.instagram.android';
  static const whatsapp = 'com.whatsapp';

  /// The apps that can be opened directly, and whether the gallery can be
  /// written to. Nothing on the iPhone, where the share sheet does it all.
  static Future<(List<StoryApp>, bool)> options() async {
    try {
      final m = await _channel.invokeMapMethod<String, Object?>('options');
      return (
        [
          for (final a in (m!['apps'] as List).cast<Map>())
            (
              id: a['id'] as String,
              name: a['name'] as String,
              icon: a['icon'] as Uint8List,
            ),
        ],
        m['save'] as bool,
      );
    } on MissingPluginException {
      return (const <StoryApp>[], false);
    }
  }

  /// Opens [app] with the picture, in its story editor where it has one.
  static Future<bool> send(String app, Uint8List png, String? text) async =>
      await _channel.invokeMethod<bool>('send', {
        'app': app,
        'png': png,
        'text': text,
      }) ??
      false;

  static Future<bool> save(Uint8List png, String name) async =>
      await _channel.invokeMethod<bool>('save', {'png': png, 'name': name}) ??
      false;

  /// The system's share sheet.
  static Future<void> more(Uint8List png, String name, String text) =>
      SharePlus.instance.share(
        ShareParams(
          text: text,
          files: [XFile.fromData(png, mimeType: 'image/png')],
          fileNameOverrides: [name],
        ),
      );
}
