import 'dart:convert';

import '../data/database.dart';
import '../logic/dates.dart';
import '../logic/history.dart';
import '../logic/metrics.dart';

const _format = 'steps-backup';
const _version = 4;

Future<String> encodeBackup(AppDatabase db) async => jsonEncode({
  'format': _format,
  'version': _version,
  'data': await db.dump(),
});

/// Checks the whole file before anything is written, and keeps only known
/// columns. Throws [FormatException] with a message fit for the user.
Map<String, List<Map<String, Object?>>> decodeBackup(String text) {
  final Object? root;
  try {
    root = jsonDecode(text);
  } on FormatException {
    throw const FormatException('This file is not a Steps backup.');
  }
  if (root is! Map || root['format'] != _format || root['data'] is! Map) {
    throw const FormatException('This file is not a Steps backup.');
  }
  if (root['version'] is! int || (root['version'] as int) > _version) {
    throw const FormatException(
      'This backup comes from a newer version of the app.',
    );
  }
  final data = root['data'] as Map;
  final out = <String, List<Map<String, Object?>>>{};
  for (final MapEntry(key: table, value: columns)
      in AppDatabase.tables.entries) {
    final rows = data[table] ?? const <Object?>[];
    if (rows is! List) throw const FormatException('The backup is damaged.');
    out[table] = [
      for (final r in rows)
        // Backups up to version 3 know nothing of rides.
        if (r is Map && table == 'hourly' && !r.containsKey('skipped'))
          ..._row({...r, 'skipped': 0}, columns)
        else
          ..._row(r, columns),
    ];
  }
  return out;
}

List<Map<String, Object?>> _row(Object? r, List<String> columns) {
  if (r is Map && columns.every((c) => r[c] is num || r[c] is String)) {
    return [
      {for (final c in columns) c: r[c] as Object?},
    ];
  }
  throw const FormatException('The backup is damaged.');
}

String dailyCsv(StepHistory h, BodyMetrics body, DateTime now) {
  final b = StringBuffer('date,steps,goal,distance_km,kcal,active_minutes\n');
  final first = h.firstDay;
  if (first == null) return b.toString();
  for (final d in h.range(first, addDays(now, 1))) {
    b.writeln(
      '${dayKey(d.day)},${d.steps},${h.goalOn(d.day)},'
      '${(body.distanceM(d.steps) / 1000).toStringAsFixed(3)},'
      '${body.stepKcal(d.steps).round()},${d.activeMs ~/ 60000}',
    );
  }
  return b.toString();
}
