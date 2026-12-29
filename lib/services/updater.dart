import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// A published version of the app.
class Release {
  const Release({
    required this.version,
    required this.notes,
    required this.url,
    required this.size,
    required this.sha256,
  });

  final String version;
  final String notes;
  final Uri url;
  final int size;
  final String sha256;

  /// Reads GitHub's "latest release" answer. Returns null when it holds no APK
  /// that can be checked.
  static Release? fromGitHub(Map<String, dynamic> json) {
    final assets = json['assets'];
    if (assets is! List) return null;
    for (final a in assets) {
      final digest = a['digest'];
      if ('${a['name']}'.endsWith('.apk') &&
          digest is String &&
          digest.startsWith('sha256:')) {
        return Release(
          version: '${json['tag_name']}'.replaceFirst(RegExp('^v'), ''),
          notes: '${json['body'] ?? ''}'.trim(),
          url: Uri.parse('${a['browser_download_url']}'),
          size: a['size'] as int,
          sha256: digest.substring(7),
        );
      }
    }
    return null;
  }
}

/// Whether [a] is a later version than [b], comparing number by number.
bool isNewer(String a, String b) {
  List<int> parts(String v) => [
    for (final p in v.split('+').first.split('.')) int.tryParse(p) ?? 0,
  ];
  final x = parts(a), y = parts(b);
  for (var i = 0; i < 3; i++) {
    final p = x.elementAtOrNull(i) ?? 0, q = y.elementAtOrNull(i) ?? 0;
    if (p != q) return p > q;
  }
  return false;
}

enum UpdateStage { idle, checking, current, available, downloading, installing }

/// Finds new versions on GitHub and installs them. Android itself refuses an
/// update that is not signed with the same key as the installed app.
class Updater extends ChangeNotifier {
  static const _channel = MethodChannel('steps/updater');
  static final _latest = Uri.https(
    'api.github.com',
    '/repos/ali-awan-7359/Steps/releases/latest',
  );

  UpdateStage stage = UpdateStage.idle;
  Release? release;
  String installed = '';
  double progress = 0;
  String? problem;

  bool get supported => Platform.isAndroid;

  void _set(UpdateStage s, {String? problem}) {
    stage = s;
    this.problem = problem;
    notifyListeners();
  }

  Future<void> check() async {
    if (!supported ||
        stage == UpdateStage.checking ||
        stage == UpdateStage.downloading) {
      return;
    }
    _set(UpdateStage.checking);
    final http = HttpClient()..connectionTimeout = const Duration(seconds: 15);
    try {
      installed = await _channel.invokeMethod<String>('version') ?? '';
      final request = await http.getUrl(_latest);
      request.headers
        ..set(HttpHeaders.acceptHeader, 'application/vnd.github+json')
        ..set(HttpHeaders.userAgentHeader, 'Steps-app');
      final response = await request.close();
      final body = await utf8.decodeStream(response);
      if (response.statusCode == 404) return _set(UpdateStage.current);
      if (response.statusCode != 200) {
        return _set(
          UpdateStage.idle,
          problem: 'GitHub did not answer properly. Try again later.',
        );
      }
      release = Release.fromGitHub(jsonDecode(body) as Map<String, dynamic>);
      _set(
        release != null && isNewer(release!.version, installed)
            ? UpdateStage.available
            : UpdateStage.current,
      );
    } on Exception {
      _set(
        UpdateStage.idle,
        problem: 'Could not check for updates. Are you online?',
      );
    } finally {
      http.close(force: true);
    }
  }

  /// Downloads, checks and installs [release].
  Future<void> install() async {
    final r = release;
    if (r == null || stage != UpdateStage.available) return;
    if (await _channel.invokeMethod<bool>('allowed') != true) {
      _set(
        UpdateStage.available,
        problem: 'Allow Steps to install updates, then tap Update again.',
      );
      await _channel.invokeMethod<void>('openPermission');
      return;
    }
    progress = 0;
    _set(UpdateStage.downloading);
    final http = HttpClient()..connectionTimeout = const Duration(seconds: 15);
    try {
      final dir = await _channel.invokeMethod<String>('folder');
      final file = File('$dir/update.apk');
      final response = await (await http.getUrl(r.url)).close();
      if (response.statusCode != 200) throw const HttpException('download');
      final out = file.openWrite();
      var done = 0, shown = 0;
      try {
        await for (final chunk in response.timeout(
          const Duration(seconds: 30),
        )) {
          out.add(chunk);
          done += chunk.length;
          if (done - shown > r.size / 100) {
            shown = done;
            progress = (done / r.size).clamp(0, 1);
            notifyListeners();
          }
        }
      } finally {
        await out.close();
      }
      final hash = await sha256.bind(file.openRead()).first;
      if ('$hash' != r.sha256) {
        await file.delete();
        return _set(
          UpdateStage.available,
          problem: 'The download was damaged. Try again.',
        );
      }
      _set(UpdateStage.installing);
      // On success Android replaces the app, so this only returns on failure.
      final error = await _channel.invokeMethod<String>('install', file.path);
      _set(UpdateStage.available, problem: error);
    } on Exception {
      _set(
        UpdateStage.available,
        problem: 'The update could not be downloaded. Try again.',
      );
    } finally {
      http.close(force: true);
    }
  }
}
