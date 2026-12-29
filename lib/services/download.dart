import 'dart:io';
import 'dart:math' as math;

/// Downloads [url], which holds [size] bytes, into [file]. GitHub limits the
/// speed of each connection, so several fetch a part each. A part that breaks
/// off goes on where it stopped.
Future<void> download(
  HttpClient http,
  Uri url,
  int size,
  File file, {
  int parts = 8,
  Duration pause = const Duration(seconds: 1),
  void Function(double fraction)? onProgress,
}) async {
  final out = await file.open(mode: FileMode.write);
  var done = 0, shown = 0;
  // Set on the first failure, so the other parts stop as well.
  var failed = false;

  void store(int at, List<int> bytes) {
    out
      ..setPositionSync(at)
      ..writeFromSync(bytes);
    done += bytes.length;
    if (done - shown > size / 200 || done == size) {
      shown = done;
      onProgress?.call((done / size).clamp(0, 1));
    }
  }

  Future<void> part(int from, int to) async {
    var at = from;
    for (var tries = 0; at < to && !failed; tries++) {
      try {
        final request = await http.getUrl(url);
        request.headers.set(HttpHeaders.rangeHeader, 'bytes=$at-${to - 1}');
        final response = await request.close().timeout(
          const Duration(seconds: 20),
        );
        // Anything but this range would end up in the wrong place.
        if (response.statusCode != HttpStatus.partialContent) {
          throw HttpException('Status ${response.statusCode}');
        }
        await for (final chunk in response.timeout(
          const Duration(seconds: 20),
        )) {
          if (failed) return;
          if (at + chunk.length > to) throw const HttpException('Too long');
          store(at, chunk);
          at += chunk.length;
          tries = 0;
        }
        if (at < to) throw const HttpException('Broke off');
      } on Exception {
        if (tries >= 3) {
          failed = true;
          rethrow;
        }
        await Future<void>.delayed(pause);
      }
    }
  }

  try {
    final step = math.max(1, (size / parts).ceil());
    await Future.wait([
      for (var from = 0; from < size; from += step)
        part(from, math.min(from + step, size)),
    ]);
  } finally {
    await out.close();
  }
}
