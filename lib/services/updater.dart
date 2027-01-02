import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'download.dart';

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

/// The server is busy with this internet connection until [until].
class BusyException implements Exception {
  const BusyException(this.until);

  final DateTime? until;
}

/// Asks each of [sources] in turn for the latest release, until one answers.
/// Returns null when there is none that can be installed.
Future<Release?> findRelease(HttpClient http, List<Uri> sources) async {
  Exception? trouble;
  for (final source in sources) {
    try {
      final request = await http.getUrl(source);
      request.headers.set(HttpHeaders.userAgentHeader, 'Steps-app');
      final response = await request.close().timeout(
        const Duration(seconds: 20),
      );
      final body = await utf8.decodeStream(response);
      if (response.statusCode == HttpStatus.notFound) continue;
      if (response.statusCode != HttpStatus.ok) {
        final reset = int.tryParse(
          response.headers.value('x-ratelimit-reset') ?? '',
        );
        final empty = response.headers.value('x-ratelimit-remaining') == '0';
        throw empty || response.statusCode == HttpStatus.tooManyRequests
            ? BusyException(
                reset == null
                    ? null
                    : DateTime.fromMillisecondsSinceEpoch(reset * 1000),
              )
            : HttpException('Status ${response.statusCode}');
      }
      final json = jsonDecode(body);
      if (json is Map<String, dynamic>) {
        if (Release.fromGitHub(json) case final r?) return r;
      }
    } on Exception catch (e) {
      trouble = e;
    }
  }
  if (trouble != null) throw trouble;
  return null;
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

  /// First a small file published with every version. GitHub's own answer comes
  /// second: it allows only 60 questions an hour from one internet connection,
  /// which a whole household or mobile network may share.
  static final _sources = [
    Uri.https(
      'github.com',
      '/ali-awan-7359/Steps/releases/latest/download/update.json',
    ),
    Uri.https('api.github.com', '/repos/ali-awan-7359/Steps/releases/latest'),
  ];

  UpdateStage stage = UpdateStage.idle;
  Release? release;
  String installed = '';
  double progress = 0;
  String? problem;

  /// Samsung's Auto Blocker refuses updates from outside the app stores.
  bool autoBlocker = false;

  bool get supported => Platform.isAndroid;

  DateTime _checkedAt = DateTime(2000);

  /// Checks again if the app has been open for a while. A version that was
  /// already found stays on the screen.
  Future<void> checkAgain() async {
    if (stage != UpdateStage.idle && stage != UpdateStage.current) return;
    if (DateTime.now().difference(_checkedAt).inHours >= 6) await check();
  }

  /// The user has seen that [version] exists, so no notification is needed.
  Future<void> told(String version) =>
      _channel.invokeMethod<void>('told', version);

  Future<void> openSecurity() => _channel.invokeMethod<void>('openSecurity');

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
      final maker = await _channel.invokeMethod<String>('maker') ?? '';
      autoBlocker = maker.toLowerCase() == 'samsung';
      release = await findRelease(http, _sources);
      _checkedAt = DateTime.now();
      _set(
        release != null && isNewer(release!.version, installed)
            ? UpdateStage.available
            : UpdateStage.current,
      );
    } on BusyException catch (e) {
      final wait = e.until?.difference(DateTime.now()).inMinutes ?? 59;
      _set(
        UpdateStage.idle,
        problem:
            'GitHub is limiting this internet connection. Try again in '
            '${wait.clamp(0, 59) + 1} min, or switch between Wi-Fi and '
            'mobile data.',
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
      await download(
        http,
        r.url,
        r.size,
        file,
        onProgress: (v) {
          progress = v;
          notifyListeners();
        },
      );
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
